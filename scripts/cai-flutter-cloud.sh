#!/usr/bin/env bash
# Cài sẵn Flutter (và thư viện của app, của firebase/) cho máy cloud.
#
# Dùng làm "setup script" của môi trường Claude Code trên web, hoặc chạy tay:
#   bash scripts/cai-flutter-cloud.sh
# Chạy lại nhiều lần không sao: đã có đúng bản thì bỏ qua bước tải.
#
# Giữ FLUTTER_VERSION cùng bản với .github/workflows/deploy-web.yml và ci.yml.
set -euo pipefail

FLUTTER_VERSION="${FLUTTER_VERSION:-3.50.1}"
FLUTTER_HOME="${FLUTTER_HOME:-$HOME/flutter}"
REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
ARCHIVE_URL="https://storage.googleapis.com/flutter_infra_release/releases/stable/linux/flutter_linux_${FLUTTER_VERSION}-stable.tar.xz"

installed_version() {
  [ -f "$FLUTTER_HOME/version" ] && cat "$FLUTTER_HOME/version" || true
}

if [ "$(installed_version)" != "$FLUTTER_VERSION" ]; then
  echo "Tải Flutter $FLUTTER_VERSION về $FLUTTER_HOME ..."
  rm -rf "$FLUTTER_HOME"
  mkdir -p "$(dirname "$FLUTTER_HOME")"
  curl -fsSL "$ARCHIVE_URL" | tar -xJ -C "$(dirname "$FLUTTER_HOME")"
  # Bản tải về nằm trong thư mục tên "flutter"; đổi tên nếu FLUTTER_HOME khác.
  extracted="$(dirname "$FLUTTER_HOME")/flutter"
  [ "$extracted" = "$FLUTTER_HOME" ] || mv "$extracted" "$FLUTTER_HOME"
else
  echo "Đã có Flutter $FLUTTER_VERSION, bỏ qua bước tải."
fi

export PATH="$FLUTTER_HOME/bin:$PATH"
# Thư mục Flutter do người khác giải nén có thể bị git coi là "không an toàn".
git config --global --add safe.directory "$FLUTTER_HOME" || true

PATH_LINE="export PATH=\"$FLUTTER_HOME/bin:\$PATH\""
if ! grep -qsF "$PATH_LINE" "$HOME/.bashrc"; then
  echo "$PATH_LINE" >> "$HOME/.bashrc"
fi

flutter config --no-analytics >/dev/null
flutter --disable-analytics >/dev/null 2>&1 || true
flutter --version

echo "Lấy thư viện cho app (mobile/) ..."
(cd "$REPO_DIR/mobile" && flutter pub get)

echo "Lấy thư viện cho luật Firestore và Cloud Functions (firebase/) ..."
(cd "$REPO_DIR/firebase" && npm ci --no-audit --no-fund)
(cd "$REPO_DIR/firebase/functions" && npm ci --no-audit --no-fund)

echo "Xong. Mở terminal mới (hoặc chạy: source ~/.bashrc) để dùng lệnh flutter."
