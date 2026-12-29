#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)"
CRATE_DIR="$ROOT_DIR/Vendor/tinyasr"
MANIFEST="$CRATE_DIR/Cargo.toml"
BUILD_DIR="$CRATE_DIR/build"
OUTPUT_LIB="$BUILD_DIR/libtinyasr.a"

export MACOSX_DEPLOYMENT_TARGET="${MACOSX_DEPLOYMENT_TARGET:-14.0}"

MODE="universal"

usage() {
  cat <<'EOF'
Usage: scripts/build-tinyasr.sh [--universal | --arch host | --arch arm64 | --arch x86_64 | --arch universal]

Builds the vendored Telegram TinyASR static library (libtinyasr.a) with the C API enabled.
  --universal          Build universal macOS static library (aarch64-apple-darwin + x86_64-apple-darwin) [default]
  --arch host          Build only for the current host architecture (fast local/CI builds)
  --arch arm64         Build only for aarch64-apple-darwin
  --arch x86_64        Build only for x86_64-apple-darwin
  --arch universal     Same as --universal
  -h, --help           Show this help message
EOF
}

while [ "$#" -gt 0 ]; do
  case "$1" in
    --universal)
      MODE="universal"
      shift
      ;;
    --host)
      MODE="host"
      shift
      ;;
    --arch)
      if [ "$#" -lt 2 ]; then
        echo "Error: --arch requires a value (host, arm64, x86_64, universal)" >&2
        exit 1
      fi
      MODE="$2"
      shift 2
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      echo "Error: unknown argument '$1'" >&2
      usage >&2
      exit 1
      ;;
  esac
done

if [ ! -f "$MANIFEST" ]; then
  echo "Error: TinyASR Cargo.toml not found at $MANIFEST" >&2
  exit 1
fi

if ! command -v cargo >/dev/null 2>&1; then
  echo "Error: cargo is not installed. Install Rust via https://rustup.rs/." >&2
  exit 1
fi

ensure_rust_target() {
  local target="$1"
  if command -v rustup >/dev/null 2>&1; then
    if ! rustup target list --installed | grep -qx "$target"; then
      echo "Installing Rust target $target..."
      rustup target add "$target"
    fi
  fi
}

build_target() {
  local target="$1"
  ensure_rust_target "$target"
  echo "Building tinyasr for $target (MACOSX_DEPLOYMENT_TARGET=$MACOSX_DEPLOYMENT_TARGET)..."
  cargo build --release --features c-api --target "$target" --manifest-path "$MANIFEST"
}

mkdir -p "$BUILD_DIR"

UNAME_S="$(uname -s)"
UNAME_M="$(uname -m)"

case "$MODE" in
  universal)
    if [ "$UNAME_S" != "Darwin" ]; then
      echo "Error: --universal requires macOS (Darwin) with lipo and Apple SDKs." >&2
      exit 1
    fi
    build_target "aarch64-apple-darwin"
    build_target "x86_64-apple-darwin"

    ARM64_LIB="$CRATE_DIR/target/aarch64-apple-darwin/release/libtinyasr.a"
    X86_64_LIB="$CRATE_DIR/target/x86_64-apple-darwin/release/libtinyasr.a"

    if [ ! -f "$ARM64_LIB" ] || [ ! -f "$X86_64_LIB" ]; then
      echo "Error: expected per-architecture static libraries were not produced." >&2
      exit 1
    fi

    echo "Combining universal static library into $OUTPUT_LIB..."
    lipo -create "$ARM64_LIB" "$X86_64_LIB" -output "$OUTPUT_LIB"
    ;;

  arm64|aarch64)
    build_target "aarch64-apple-darwin"
    cp "$CRATE_DIR/target/aarch64-apple-darwin/release/libtinyasr.a" "$OUTPUT_LIB"
    ;;

  x86_64)
    build_target "x86_64-apple-darwin"
    cp "$CRATE_DIR/target/x86_64-apple-darwin/release/libtinyasr.a" "$OUTPUT_LIB"
    ;;

  host)
    if [ "$UNAME_S" = "Darwin" ]; then
      case "$UNAME_M" in
        arm64|aarch64) HOST_TARGET="aarch64-apple-darwin" ;;
        x86_64)        HOST_TARGET="x86_64-apple-darwin" ;;
        *)
          echo "Error: unsupported macOS host architecture '$UNAME_M'" >&2
          exit 1
          ;;
      esac
      build_target "$HOST_TARGET"
      cp "$CRATE_DIR/target/$HOST_TARGET/release/libtinyasr.a" "$OUTPUT_LIB"
    else
      echo "Building tinyasr for host ($UNAME_S/$UNAME_M)..."
      cargo build --release --features c-api --manifest-path "$MANIFEST"
      cp "$CRATE_DIR/target/release/libtinyasr.a" "$OUTPUT_LIB"
    fi
    ;;

  *)
    echo "Error: unsupported --arch value '$MODE' (expected host, arm64, x86_64, or universal)" >&2
    exit 1
    ;;
esac

if [ ! -f "$OUTPUT_LIB" ]; then
  echo "Error: failed to produce $OUTPUT_LIB" >&2
  exit 1
fi

if command -v lipo >/dev/null 2>&1; then
  echo "Verified $(lipo -info "$OUTPUT_LIB")"
else
  ls -lh "$OUTPUT_LIB"
fi
