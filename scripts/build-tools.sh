#!/bin/bash
# Puts the three programs Lucy includes into build/tools: yt-dlp, deno and a small ffmpeg.
# Every download is checked against a fixed checksum. Delete build/tools to start again.
set -euo pipefail
cd "$(dirname "$0")/.."
ROOT="$PWD"
TOOLS="$ROOT/build/tools"
SAVED="$ROOT/build/downloads"
mkdir -p "$TOOLS" "$SAVED"
export MACOSX_DEPLOYMENT_TARGET=14.0

WORK=""
trap '[ -z "$WORK" ] || rm -rf "$WORK"' EXIT

fetch() { # address, file name, SHA-256
  local file="$SAVED/$2"
  [ -f "$file" ] || { curl -fL --progress-bar -o "$file.part" "$1" && mv "$file.part" "$file"; }
  echo "$3  $file" | shasum -a 256 -c --quiet - || { echo "Checksum doesn't match: $2" >&2; exit 1; }
}

if [ ! -x "$TOOLS/yt-dlp" ]; then
  fetch https://github.com/yt-dlp/yt-dlp/releases/download/2026.12.12/yt-dlp_macos yt-dlp_macos \
    1f5896e8d8f6a29c97ce1b9831923284cbe852d086a52b9d7286065e5bbed619
  install -m 755 "$SAVED/yt-dlp_macos" "$TOOLS/yt-dlp"
  printf 2026.12.12 > "$TOOLS/yt-dlp.version"
fi

if [ ! -x "$TOOLS/deno" ]; then
  fetch https://github.com/denoland/deno/releases/download/v2.9.10/deno-aarch64-apple-darwin.zip deno.zip \
    ca251cc3a3e5372d6e3e45fe897f618b85b810996d23397d5c07c2581e7d0b85
  ditto -x -k "$SAVED/deno.zip" "$TOOLS"
fi

if [ ! -x "$TOOLS/ffmpeg" ]; then
  fetch https://downloads.sourceforge.net/project/lame/lame/3.100/lame-3.100.tar.gz lame-3.100.tar.gz \
    ddfe36cab873794038ae2c1210557ad34857a4b6bdc515785d1da9e175b1da1e
  fetch https://ffmpeg.org/releases/ffmpeg-8.0.tar.xz ffmpeg-8.0.tar.xz \
    b2751fccb6cc4c77708113cd78b561059b6fa904b24162fa0be2d60273d27b8e
  # The build scripts of both can't cope with spaces in folder names.
  WORK="$(mktemp -d /tmp/lucy-tools.XXXXXX)"
  tar -xf "$SAVED/lame-3.100.tar.gz" -C "$WORK"
  tar -xf "$SAVED/ffmpeg-8.0.tar.xz" -C "$WORK"
  JOBS="$(sysctl -n hw.ncpu)"

  cd "$WORK/lame-3.100"
  sed -i '' '/lame_init_old/d' include/libmp3lame.sym
  ./configure --prefix="$WORK/out" --disable-shared --enable-static --disable-frontend
  make -j"$JOBS" && make install

  cd "$WORK/ffmpeg-8.0"
  ./configure --prefix="$WORK/out" --extra-cflags="-I$WORK/out/include" --extra-ldflags="-L$WORK/out/lib" \
    --disable-everything --disable-autodetect --disable-doc --disable-network --disable-ffplay --disable-ffprobe \
    --enable-libmp3lame --enable-protocol=file,pipe --enable-demuxer=matroska,mov,mp3,aac,ogg,image2,mjpeg \
    --enable-decoder=opus,vorbis,aac,mp3,mjpeg --enable-parser=opus,vorbis,aac,mpegaudio,mjpeg \
    --enable-encoder=libmp3lame --enable-muxer=mp3 --enable-filter=aresample,aformat,anull
  make -j"$JOBS"
  install -m 755 ffmpeg "$TOOLS/ffmpeg"
  cd "$ROOT"
fi

"$TOOLS/yt-dlp" --version
"$TOOLS/deno" --version | head -1
"$TOOLS/ffmpeg" -version | head -1
