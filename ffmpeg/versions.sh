# What goes into the ffmpeg that Sukong downloads.
#
# A published build never changes, because Sukong knows each archive by its
# sha256. So raise BUILD with every change to this folder that should reach
# people, and start again at 1 with a new FFMPEG. Then publish it and change
# Sukong's catalog: docs/guides/releasing.md in the source repo.
FFMPEG=8.1.4
BUILD=1
FFMPEG_URL=https://ffmpeg.org/releases/ffmpeg-$FFMPEG.tar.xz
FFMPEG_SHA256=8155bdaf6640bfcec206d543a152832d1737a225eb64edf7d9e4f912f0f04bac

# The AV1 decoder: ffmpeg's own needs a graphics card.
DAV1D=1.5.5
DAV1D_URL=https://downloads.videolan.org/pub/videolan/dav1d/$DAV1D/dav1d-$DAV1D.tar.xz
DAV1D_SHA256=ca96b1d0ba3f01f55de7231d775892b64994ba061aaeeaaa4f662a390b3abf9e

# Windows only. Its version sets the oldest NVIDIA driver that NVENC works
# with: 471.41 for this one, 570 for the newest (13.0).
NVENC=11.1.5.3
NVENC_URL=https://github.com/FFmpeg/nv-codec-headers.git
NVENC_COMMIT=43d91706e097565f57b311e567f0219838bcc2f6
