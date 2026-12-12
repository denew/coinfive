#!/usr/bin/env bash
# Lean release build script for CoinFive (Solana dApp Store / Google Play / Dev).
#
# Usage:
#   API_BASE_URL="https://us-central1-<your-project>.cloudfunctions.net" ./build.sh solana
#   API_BASE_URL="https://us-central1-<your-project>.cloudfunctions.net" ./build.sh play
#   ./build.sh dev
#
# Optional env vars:
#   API_BASE_URL   Production Firebase Functions base URL (required for release targets)
#   SKIP_TESTS=1   Skip `flutter analyze` and `flutter test` for a quick rebuild

set -euo pipefail

TARGET="${1:-}"
if [[ -z "$TARGET" || ! "$TARGET" =~ ^(solana|play|dev)$ ]]; then
  echo "Usage: ./build.sh <solana|play|dev>"
  exit 1
fi

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$ROOT_DIR"

# Read version from pubspec.yaml (e.g. 1.0.0+1 -> 1.0.0)
APP_VERSION="$(awk '/^version:/ {print $2}' pubspec.yaml | cut -d'+' -f1)"
API_URL="${API_BASE_URL:-}"
OUT_DIR="$ROOT_DIR/dist"
mkdir -p "$OUT_DIR"

echo "==> Target: $TARGET | Version: $APP_VERSION"

# 1. Pre-flight checks
if [[ "${SKIP_TESTS:-0}" != "1" ]]; then
  echo "==> Running flutter analyze..."
  flutter analyze
  echo "==> Running flutter test..."
  flutter test
fi

# 2. Verify production API URL for release builds
DART_DEFINES=("--dart-define=STORE_TARGET=$TARGET")
if [[ "$TARGET" == "solana" || "$TARGET" == "play" ]]; then
  if [[ -z "$API_URL" ]]; then
    echo "WARNING: API_BASE_URL is not set. Build will default to local emulator (10.0.2.2) / Preview Mode."
    echo "         Set API_BASE_URL=https://us-central1-<project>.cloudfunctions.net before final submission."
  else
    if [[ "$API_URL" == *"10.0.2.2"* || "$API_URL" == *"localhost"* ]]; then
      echo "ERROR: Refusing release build pointing at localhost/emulator ($API_URL)."
      exit 1
    fi
    DART_DEFINES+=("--dart-define=API_BASE_URL=$API_URL")
  fi

  if [[ ! -f "android/key.properties" ]]; then
    echo "NOTE: android/key.properties not found — Flutter will sign with the debug key."
    echo "      Configure a release keystore before uploading to Solana dApp Store or Google Play."
  fi
elif [[ -n "$API_URL" ]]; then
  DART_DEFINES+=("--dart-define=API_BASE_URL=$API_URL")
fi

# 3. Build & copy artifact to dist/
case "$TARGET" in
  solana)
    echo "==> Building release APK for Solana dApp Store..."
    flutter build apk --release "${DART_DEFINES[@]}"
    DEST="$OUT_DIR/coinfive-solana-v${APP_VERSION}.apk"
    cp build/app/outputs/flutter-apk/app-release.apk "$DEST"
    echo "==> Done: $DEST"
    ;;
  play)
    echo "==> Building release App Bundle (AAB) for Google Play..."
    flutter build appbundle --release "${DART_DEFINES[@]}"
    DEST="$OUT_DIR/coinfive-play-v${APP_VERSION}.aab"
    cp build/app/outputs/bundle/release/app-release.aab "$DEST"
    echo "==> Done: $DEST"
    ;;
  dev)
    echo "==> Building debug APK for local Seeker sideload..."
    flutter build apk --debug "${DART_DEFINES[@]}"
    DEST="$OUT_DIR/coinfive-dev-v${APP_VERSION}.apk"
    cp build/app/outputs/flutter-apk/app-debug.apk "$DEST"
    echo "==> Done: $DEST"
    ;;
esac
