#!/usr/bin/env bash
# Builds the ffmpeg and ffprobe that Sukong downloads as its component
# `ffmpeg-lgpl`, for the machine this runs on.
#
#   bash ffmpeg/build.sh TARGET [FOLDER]
#
#   windows-x86_64   in an MSYS2 UCRT64 shell (packages: ffmpeg.yml)
#   macos-aarch64    on a Mac with Apple silicon
#   macos-x86_64     on a Mac with an Intel processor
#
# Everything is built in FOLDER (`build` by default), which ends up holding
# ffmpeg-VERSION-BUILD-TARGET.tar.gz. `check.sh` tests that archive.
#
# LGPL only: no GPL part, no non-free part, nothing that asks for version 3.
# Every library is linked into the two programs but the system's own, so they
# need no file beside them. The choice of options comes from
# https://github.com/serversideup/ffmpeg-lgpl-builds, whose builds Sukong used
# before; dav1d and zlib (for PNG video) are what this one adds.
set -euo pipefail

here=$(cd "$(dirname "$0")" && pwd)
target=${1:?which target? windows-x86_64, macos-aarch64 or macos-x86_64}
mkdir -p "${2:-build}"
work=$(cd "${2:-build}" && pwd)
# shellcheck source=versions.sh
. "$here/versions.sh"
name=ffmpeg-$FFMPEG-$BUILD-$target
deps=$work/deps
stage=$work/$name
rm -rf "$deps" "$stage"
mkdir -p "$deps" "$stage/licenses"

die() {
  echo "$target: $*" >&2
  exit 1
}

# Downloads URL and unpacks it here, once its sha256 is the one expected.
source_of() {
  local url=$1 sha256=$2 file=${1##*/} got
  curl -fsSL --retry 3 -o "$work/$file" "$url"
  got=$({ sha256sum "$work/$file" 2>/dev/null || shasum -a 256 "$work/$file"; } | cut -d' ' -f1)
  [ "$got" = "$sha256" ] || die "$url has the sha256 $got, expected $sha256"
  rm -rf "${work:?}/${file%.tar.xz}"
  tar -xf "$work/$file" -C "$work"
}

case $target in
  windows-x86_64)
    [ "${MSYSTEM:-}" = UCRT64 ] || die "run this in an MSYS2 UCRT64 shell"
    exe=.exe
    jobs=$(nproc)
    # libvpl is C++, which its pkg-config file does not say.
    options=(
      --target-os=mingw32 --arch=x86_64 --extra-ldflags=-static --extra-libs=-lstdc++
      --enable-ffnvcodec --enable-nvenc --enable-amf --enable-libvpl
      --enable-libopenh264 --enable-schannel
    )
    ;;
  macos-aarch64 | macos-x86_64)
    [ "$(uname -s)-$(uname -m)" = "Darwin-$(sed 's/^macos-//; s/aarch64/arm64/' <<<"$target")" ] ||
      die "this Mac has another processor"
    exe=
    jobs=$(sysctl -n hw.ncpu)
    # The oldest macOS it runs on; clang and meson read it.
    export MACOSX_DEPLOYMENT_TARGET=12.0
    options=(--enable-videotoolbox --enable-audiotoolbox --enable-securetransport)
    ;;
  *) die "unknown target" ;;
esac
export PKG_CONFIG_PATH=$deps/lib/pkgconfig

echo "== dav1d $DAV1D"
source_of "$DAV1D_URL" "$DAV1D_SHA256"
(
  cd "$work/dav1d-$DAV1D"
  meson setup out --prefix="$deps" --libdir=lib --buildtype=release \
    --default-library=static -Denable_tools=false -Denable_tests=false
  meson install -C out
)

if [ "$target" = windows-x86_64 ]; then
  echo "== NVENC headers $NVENC"
  rm -rf "$work/nv-codec-headers"
  git init -q "$work/nv-codec-headers"
  (
    cd "$work/nv-codec-headers"
    git fetch -q --depth 1 "$NVENC_URL" "$NVENC_COMMIT"
    git checkout -q FETCH_HEAD
    make PREFIX="$deps" install
  )
fi

echo "== ffmpeg $FFMPEG"
source_of "$FFMPEG_URL" "$FFMPEG_SHA256"
cd "$work/ffmpeg-$FFMPEG"
./configure \
  --disable-gpl --disable-nonfree --disable-version3 --disable-autodetect \
  --disable-doc --disable-debug --disable-programs --enable-ffmpeg --enable-ffprobe \
  --pkg-config-flags=--static --enable-libdav1d --enable-zlib "${options[@]}" ||
  { tail -n 30 ffbuild/config.log; die "configure failed"; }
make -j"$jobs"

echo "== $name"
cp "ffmpeg$exe" "ffprobe$exe" "$stage"
# Apple's linker signs only what is built for Apple silicon.
[[ $target != macos-* ]] || codesign --force --sign - "$stage/ffmpeg" "$stage/ffprobe"
cp COPYING.LGPLv2.1 "$stage/licenses/FFmpeg.txt"
cp LICENSE.md "$stage/licenses/FFmpeg-parts.md"
cp "$work/dav1d-$DAV1D/COPYING" "$stage/licenses/dav1d.txt"
linked="dav1d $DAV1D (BSD-2-Clause)
  $DAV1D_URL
  sha256 $DAV1D_SHA256"
if [ "$target" = windows-x86_64 ]; then
  sed -n '1,/\*\//p' "$deps/include/ffnvcodec/nvEncodeAPI.h" >"$stage/licenses/nv-codec-headers.txt"
  linked="$linked
nv-codec-headers $NVENC (MIT)
  $NVENC_URL
  commit $NVENC_COMMIT"
  # These come built from MSYS2, which keeps the source of each package.
  # GCC's own runtime is linked in too, which its licence allows any program.
  for package in openh264 libvpl zlib amf-headers winpthreads crt; do
    cat "$MINGW_PREFIX/share/licenses/$package"/* >"$stage/licenses/$package.txt"
    version=$(pacman -Q "$MINGW_PACKAGE_PREFIX-$package" | cut -d' ' -f2)
    linked="$linked
$package $version
  https://packages.msys2.org/packages/$MINGW_PACKAGE_PREFIX-$package"
  done
fi
cat >"$stage/SOURCE.txt" <<TEXT
ffmpeg and ffprobe $FFMPEG for Sukong, build $BUILD, $target

FFmpeg is free software under the LGPL, version 2.1 or later
(licenses/FFmpeg.txt). This build has no GPL and no non-free part.
licenses/FFmpeg-parts.md names its files under other terms. This software is
based in part on the work of the Independent JPEG Group.

Source: $FFMPEG_URL
  sha256 $FFMPEG_SHA256
The same file, and the scripts that made this build, are at
https://github.com/Perentra/Sukong-releases/releases/tag/ffmpeg-$FFMPEG-$BUILD

Linked in, each under the licence in licenses/:
$linked

Compiler: $(sed -n 's/^#define CC_IDENT "\(.*\)"$/\1/p' config.h)
Configuration: $(sed -n 's/^#define FFMPEG_CONFIGURATION "\(.*\)"$/\1/p' config.h)
TEXT
cat "$stage/SOURCE.txt"
# No Mac metadata beside the files, and no date in the gzip header.
(cd "$stage" && COPYFILE_DISABLE=1 tar -cf - "ffmpeg$exe" "ffprobe$exe" SOURCE.txt licenses) |
  gzip -9 -n >"$work/$name.tar.gz"
ls -l "$stage" "$work/$name.tar.gz"
