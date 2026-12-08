#!/usr/bin/env bash
# Build bản web Gia Ký trên máy build của Vercel (không có sẵn Flutter).
# Vercel gọi script này qua vercel.json; kết quả nằm ở mobile/build/web.
set -euo pipefail

FLUTTER_VERSION="${FLUTTER_VERSION:-3.50.1}"
REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
FLUTTER_HOME="${FLUTTER_HOME:-$HOME/flutter-$FLUTTER_VERSION}"

# Flutter cần git, curl, unzip, xz, which; ảnh build của Vercel (Amazon Linux)
# có thể thiếu vài thứ.
missing=()
for tool in git curl unzip xz which; do
  command -v "$tool" >/dev/null 2>&1 || missing+=("$tool")
done
if [ ${#missing[@]} -gt 0 ]; then
  echo "[0/3] Cài thêm: ${missing[*]}"
  pkgs=()
  for tool in "${missing[@]}"; do
    case "$tool" in
      which) pkgs+=(which) ;;
      *) pkgs+=("$tool") ;;
    esac
  done
  if command -v dnf >/dev/null 2>&1; then
    dnf install -y "${pkgs[@]}"
  elif command -v apt-get >/dev/null 2>&1; then
    apt-get update -y && apt-get install -y "${pkgs[@]}"
  else
    echo "Lỗi: thiếu ${missing[*]} và không có trình cài gói." >&2
    exit 1
  fi
fi

if [ ! -x "$FLUTTER_HOME/bin/flutter" ]; then
  echo "[1/3] Tải Flutter $FLUTTER_VERSION..."
  git clone --depth 1 --branch "$FLUTTER_VERSION" \
    https://github.com/flutter/flutter.git "$FLUTTER_HOME"
fi
export PATH="$FLUTTER_HOME/bin:$PATH"
export CI=true
flutter config --no-analytics >/dev/null 2>&1 || true
flutter --version

echo "[2/3] Build bản web..."
cd "$REPO_ROOT/mobile"
flutter pub get
defines=()
# Khoá VAPID cho thông báo đẩy trên web (khoá công khai, đặt trong
# Vercel > Settings > Environment Variables nếu muốn bật).
if [ -n "${FIREBASE_WEB_VAPID_KEY:-}" ]; then
  defines+=("--dart-define=FIREBASE_WEB_VAPID_KEY=$FIREBASE_WEB_VAPID_KEY")
fi
flutter build web --release "${defines[@]}"

if [ ! -f build/web/index.html ]; then
  echo "Lỗi: không thấy mobile/build/web/index.html sau khi build." >&2
  exit 1
fi
echo "[3/3] Xong: mobile/build/web"
