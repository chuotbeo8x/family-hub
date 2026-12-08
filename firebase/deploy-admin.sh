#!/usr/bin/env bash
# Build va deploy trang quan tri he thong len https://gia-ky-admin.web.app
set -euo pipefail

FIREBASE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
MOBILE_DIR="$(cd "$FIREBASE_DIR/.." && pwd)/mobile"
SOURCE_DIR="$MOBILE_DIR/build/web_admin"
TARGET_DIR="$FIREBASE_DIR/admin-build"

echo "[1/3] Dang build trang quan tri (lib/main_admin.dart)..."
(cd "$MOBILE_DIR" && flutter build web --release -t lib/main_admin.dart -o build/web_admin)
test -f "$SOURCE_DIR/index.html" || { echo "Loi: thieu $SOURCE_DIR/index.html" >&2; exit 1; }
sed -i.bak 's#<title>[^<]*</title>#<title>Gia Ký - Quản trị hệ thống</title>#' "$SOURCE_DIR/index.html" && rm -f "$SOURCE_DIR/index.html.bak"
rm -f "$SOURCE_DIR/chinh-sach.html" "$SOURCE_DIR/xoa-tai-khoan.html"

echo "[2/3] Dang sao chep sang firebase/admin-build..."
rm -rf "$TARGET_DIR" && mkdir -p "$TARGET_DIR" && cp -R "$SOURCE_DIR"/. "$TARGET_DIR"/

echo "[3/3] Dang deploy site gia-ky-admin..."
(cd "$FIREBASE_DIR" && npx firebase deploy --only hosting:gia-ky-admin --project gia-ky)

echo "Xong: https://gia-ky-admin.web.app"
