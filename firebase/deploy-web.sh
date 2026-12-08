#!/usr/bin/env bash
set -euo pipefail

FIREBASE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$FIREBASE_DIR/.." && pwd)"
MOBILE_DIR="$REPO_ROOT/mobile"
SOURCE_DIR="$MOBILE_DIR/build/web"
TARGET_DIR="$FIREBASE_DIR/web-build"

echo "[1/3] Dang build ban Web (flutter build web --release)..."
(cd "$MOBILE_DIR" && flutter build web --release)

if [ ! -f "$SOURCE_DIR/index.html" ]; then
  echo "Loi: Khong tim thay tep $SOURCE_DIR/index.html sau khi build." >&2
  exit 1
fi

echo "[2/3] Dang sao chep ban build sang firebase/web-build..."
rm -rf "$TARGET_DIR" && mkdir -p "$TARGET_DIR" && cp -R "$SOURCE_DIR"/. "$TARGET_DIR"/

echo "[3/3] Dang deploy Firebase Hosting len du an gia-ky..."
(cd "$FIREBASE_DIR" && npx firebase deploy --only hosting:gia-ky --project gia-ky)

echo "Hoan tat deploy ban Web len Firebase Hosting (du an gia-ky)."
