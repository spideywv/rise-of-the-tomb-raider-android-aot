#!/bin/sh
# Build the iOS native runtime/Xcode project.
# Apple host and Xcode are required. Run on macOS.
set -e

ROOT=$(cd "$(dirname "$0")/.." && pwd)
cd "$ROOT"

SDL_VERSION=3.2.12
SDL_SOURCE="$ROOT/third_party/SDL3-$SDL_VERSION"

if [ "$(uname -s)" != "Darwin" ]; then
  echo "iOS builds require macOS with Xcode" >&2
  exit 2
fi
if ! command -v xcrun >/dev/null 2>&1; then
  echo "xcrun not found; install Xcode and command-line tools" >&2
  exit 2
fi
if ! command -v cmake >/dev/null 2>&1; then
  echo "cmake not found" >&2
  exit 2
fi
if [ ! -f "$SDL_SOURCE/CMakeLists.txt" ]; then
  mkdir -p "$ROOT/third_party" "$ROOT/build"
  archive="$ROOT/build/SDL3-$SDL_VERSION.tar.gz"
  curl -fL "https://github.com/libsdl-org/SDL/releases/download/release-$SDL_VERSION/SDL3-$SDL_VERSION.tar.gz" -o "$archive"
  tar -xzf "$archive" -C "$ROOT/third_party"
fi
if ! rustup target list --installed 2>/dev/null | grep -qx 'aarch64-apple-ios'; then
  rustup target add aarch64-apple-ios
fi

mkdir -p build/ios
cargo build --manifest-path jit/Cargo.toml --release --target aarch64-apple-ios

cmake -S ios -B build/ios -G Xcode \
  -DCMAKE_SYSTEM_NAME=iOS \
  -DCMAKE_OSX_SYSROOT="$(xcrun --sdk iphoneos --show-sdk-path)" \
  -DCMAKE_OSX_ARCHITECTURES=arm64 \
  -DCMAKE_OSX_DEPLOYMENT_TARGET=15.0 \
  -DROTTR_JIT_LIB="$ROOT/jit/target/aarch64-apple-ios/release/librottrjit.a"

cmake --build build/ios --config Release --target RiseOfTheTombRaider -- \
  -sdk iphoneos CODE_SIGNING_ALLOWED=NO

echo "Built unsigned iOS app under build/ios (signing and device boot are separate)"
