#!/usr/bin/env bash
# Checks an archive made by build.sh the way Sukong gets it: unpacked into an
# empty folder, with none of the build's tools on the PATH. Needs `objdump` on
# Windows, and runs only on the system the archive is for.
#
#   bash ffmpeg/check.sh TARGET ARCHIVE
set -euo pipefail

here=$(cd "$(dirname "$0")" && pwd)
target=${1:?which target?}
archive=${2:?which archive?}
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
mkdir "$tmp/tool"
tar -xzf "$archive" -C "$tmp/tool"

die() {
  echo "$target: $*" >&2
  exit 1
}

case $target in
  windows-*) exe=.exe bare=/c/Windows/System32:/c/Windows ;;
  macos-*) exe='' bare=/usr/bin:/bin ;;
  *) die "unknown target" ;;
esac

tool() {
  local program=$1
  shift
  PATH=$bare "$tmp/tool/$program$exe" "$@" | tr -d '\r'
}

echo "== files"
for file in SOURCE.txt licenses/FFmpeg.txt licenses/FFmpeg-parts.md licenses/dav1d.txt; do
  [ -s "$tmp/tool/$file" ] || die "no $file"
done
for program in ffmpeg ffprobe; do
  case $target in
    windows-*)
      linked=$(objdump -p "$tmp/tool/$program$exe" | sed -n 's/.*DLL Name: //p' | tr 'A-Z' 'a-z')
      system='(advapi32|avicap32|bcrypt|crypt32|gdi32|kernel32|ncrypt|ole32|oleaut32|secur32|shell32|shlwapi|user32|ws2_32|api-ms-win-crt-[a-z]+-l1-1-0)\.dll'
      ;;
    macos-*)
      codesign --verify "$tmp/tool/$program"
      linked=$(otool -L "$tmp/tool/$program" | sed -n 's/^[[:space:]]*\([^ ]*\) (.*/\1/p')
      system='(/System/Library|/usr/lib)/.*'
      ;;
  esac
  [ -n "$linked" ] || die "cannot tell what $program is linked to"
  echo "$program: $(echo $linked)"
  other=$(grep -Evx "$system" <<<"$linked" || true)
  [ -z "$other" ] || die "$program needs a library that is not the system's: $(echo $other)"
  tool $program -hide_banner -version >/dev/null
done

echo "== licence"
if tool ffmpeg -hide_banner -buildconf | grep -E -- '--enable-(gpl|nonfree|version3)'; then
  die "the build is not plain LGPL"
fi
tool ffmpeg -hide_banner -L | grep 'version 2.1 of the License' || die "the build is not under LGPL 2.1"

echo "== what Sukong names"
# LIST NAME...: every NAME is in what `ffmpeg -LIST` prints.
has() {
  local list=$1 names name
  shift
  names=$(tool ffmpeg -hide_banner "-$list" | awk 'NF == 1 { print $1 } NF > 1 { print $2 }' | tr , '\n')
  for name in "$@"; do
    grep -qx -- "$name" <<<"$names" || die "no $name in -$list"
  done
}
has decoders libdav1d h264 hevc vp8 vp9 mpeg2video mpeg4 prores dnxhd mjpeg png webp gif \
  aac ac3 alac flac mp3 opus vorbis pcm_s16le
has encoders aac mjpeg pcm_s16le png prores_ks rawvideo
has demuxers avi concat matroska mov mpegts rawvideo wav
has muxers image2pipe matroska mov mp4 null rawvideo wav
has protocols file http https pipe
has filters adelay afade aformat alimiter amix anullsrc aresample asetpts atempo atrim color \
  colorspace concat crop format fps freezedetect loudnorm overlay pad scale setparams setpts \
  setsar silencedetect sine split tile tpad trim volume xfade
case $target in
  windows-*)
    has encoders libopenh264 h264_nvenc hevc_nvenc hevc_amf hevc_qsv
    h264='libopenh264'
    ;;
  macos-*)
    has encoders h264_videotoolbox hevc_videotoolbox
    h264='h264_videotoolbox -allow_sw 1'
    ;;
esac

# The md5 of the frames of $1 in the pixel format $2.
frames() {
  tool ffmpeg -v error -xerror -i "$1" -map 0:v -pix_fmt "$2" -f md5 -
}

echo "== AV1"
# A decoder of AV1 has one right answer: libaom's and NVIDIA's gave these too.
[ "$(frames "$here/test/av1-8bit.mp4" yuv420p)" = MD5=5a12790fc3afefd2cad2cd20a241b4c3 ] ||
  die "the 8-bit AV1 clip has other pictures"
[ "$(frames "$here/test/av1-10bit.webm" yuv420p10le)" = MD5=fe07b03dfa1afc133c829873593adcfc ] ||
  die "the 10-bit AV1 clip has other pictures"

echo "== PNG video"
moving='testsrc2=size=320x180:rate=24:duration=1'
tool ffmpeg -v error -f lavfi -i "$moving,format=rgb24" -c:v png "$tmp/png.mov"
[ "$(frames "$tmp/png.mov" rgb24)" = "$(tool ffmpeg -v error -f lavfi -i "$moving,format=rgb24" -f md5 -)" ] ||
  die "a PNG video has other pictures than went in"

echo "== encoders"
# CODEC FILE: the video of FILE has that codec and all 24 frames.
whole() {
  local got
  got=$(tool ffprobe -v error -count_frames -select_streams v:0 \
    -show_entries stream=codec_name,nb_read_frames -of csv=p=0 "$tmp/$2")
  [ "$got" = "$1,24" ] || die "$2 holds '$got', expected '$1,24'"
}
# shellcheck disable=SC2086 # the encoder and its options are words of their own
tool ffmpeg -v error -f lavfi -i "$moving,format=yuv420p" -f lavfi -i sine=duration=1 \
  -c:v $h264 -b:v 1M -c:a aac "$tmp/h264.mp4"
whole h264 h264.mp4
tool ffmpeg -v error -i "$tmp/h264.mp4" -c:v prores_ks -profile:v 2 -pix_fmt yuv422p10le \
  -c:a pcm_s16le "$tmp/prores.mov"
whole prores prores.mov

if [ -n "${CHECK_URL:-}" ]; then
  echo "== https"
  [ "$(tool ffprobe -v error -show_entries stream=codec_name -of csv=p=0 "$CHECK_URL")" = av1 ] ||
    die "cannot read $CHECK_URL"
fi

echo "$target: all right"
