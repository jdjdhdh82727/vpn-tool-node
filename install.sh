#!/usr/bin/env sh
set -eu

# Reference URLs from release v1.0.0:
#   ${BASE_URL}/vpn-tool-darwin-amd64-${VERSION}.tar.gz
#   ${BASE_URL}/vpn-tool-darwin-arm64-${VERSION}.tar.gz
#   ${BASE_URL}/vpn-tool-linux-amd64-${VERSION}.tar.gz
#   ${BASE_URL}/vpn-tool-linux-arm64-${VERSION}.tar.gz
#   ${BASE_URL}/vpn-tool-windows-amd64-v${VERSION}.zip
#   ${BASE_URL}/SHA256SUMS.txt

REPO="jdjdhdh82727/vpn-tool-node"
VERSION="${VPN_TOOL_VERSION:-1.0.0}"
TAG="v${VERSION}"
BASE_URL="${VPN_TOOL_BASE_URL:-https://github.com/${REPO}/releases/download/${TAG}}"
BIN_NAME="vpn-tool"

detect_os() {
  uname_s="$(uname -s)"
  case "$uname_s" in
    Linux*)
      if [ -n "${PREFIX:-}" ] && [ -d "${PREFIX:-}" ] && case "$PREFIX" in */com.termux*) true;; *) false;; esac; then
        echo "termux"
      else
        echo "linux"
      fi
      ;;
    Darwin*) echo "darwin" ;;
    *)
      echo "Unsupported OS: $uname_s" >&2
      exit 1
      ;;
  esac
}

detect_arch() {
  uname_m="$(uname -m)"
  case "$uname_m" in
    x86_64|amd64) echo "amd64" ;;
    aarch64|arm64) echo "arm64" ;;
    *)
      echo "Unsupported architecture: $uname_m" >&2
      exit 1
      ;;
  esac
}

download_file() {
  url="$1"
  dest="$2"
  if command -v wget >/dev/null 2>&1; then
    wget -qO "$dest" "$url"
  elif command -v curl >/dev/null 2>&1; then
    curl -fsSL "$url" -o "$dest"
  else
    echo "Error: neither wget nor curl is installed." >&2
    exit 1
  fi
}

verify_sha256() {
  archive_name="$1"
  sums_file="$2"
  target_file="$3"

  expected="$(awk -v name="$archive_name" '$2 == name || $2 == ("./" name) { print $1; exit }' "$sums_file")"
  if [ -z "$expected" ]; then
    echo "Warning: no SHA256 entry for ${archive_name} in SHA256SUMS.txt; skipping checksum check." >&2
    return 0
  fi

  if command -v sha256sum >/dev/null 2>&1; then
    actual="$(sha256sum "$target_file" | awk '{print $1}')"
  elif command -v shasum >/dev/null 2>&1; then
    actual="$(shasum -a 256 "$target_file" | awk '{print $1}')"
  else
    echo "Warning: sha256sum/shasum not found; skipping checksum check." >&2
    return 0
  fi

  if [ "$actual" != "$expected" ]; then
    echo "Checksum mismatch for ${archive_name}: expected ${expected}, got ${actual}" >&2
    exit 1
  fi
  echo "Verified SHA256 for ${archive_name}"
}

OS="$(detect_os)"
ARCH="$(detect_arch)"

case "$OS" in
  termux)
    ARCHIVE="vpn-tool-linux-${ARCH}-${VERSION}.tar.gz"
    BIN_ASSET="vpn-tool-linux-${ARCH}"
    INSTALL_DIR="${PREFIX}/bin"
    USE_SUDO=0
    ;;
  linux)
    ARCHIVE="vpn-tool-linux-${ARCH}-${VERSION}.tar.gz"
    BIN_ASSET="vpn-tool-linux-${ARCH}"
    INSTALL_DIR="${VPN_TOOL_INSTALL_DIR:-/usr/local/bin}"
    USE_SUDO=1
    ;;
  darwin)
    ARCHIVE="vpn-tool-darwin-${ARCH}-${VERSION}.tar.gz"
    BIN_ASSET="vpn-tool-darwin-${ARCH}"
    INSTALL_DIR="${VPN_TOOL_INSTALL_DIR:-/usr/local/bin}"
    USE_SUDO=1
    ;;
esac

TMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TMP_DIR"' EXIT INT TERM

ARCHIVE_URL="${BASE_URL}/${ARCHIVE}"
SUMS_URL="${BASE_URL}/SHA256SUMS.txt"
ARCHIVE_PATH="${TMP_DIR}/${ARCHIVE}"
SUMS_PATH="${TMP_DIR}/SHA256SUMS.txt"

echo "Downloading ${ARCHIVE_URL}..."
download_file "$ARCHIVE_URL" "$ARCHIVE_PATH"

echo "Downloading ${SUMS_URL}..."
download_file "$SUMS_URL" "$SUMS_PATH"

verify_sha256 "$ARCHIVE" "$SUMS_PATH" "$ARCHIVE_PATH"

tar -xzf "$ARCHIVE_PATH" -C "$TMP_DIR"

FOUND_BIN=""
if [ -f "${TMP_DIR}/${BIN_ASSET}" ]; then
  FOUND_BIN="${TMP_DIR}/${BIN_ASSET}"
elif [ -f "${TMP_DIR}/${BIN_NAME}" ]; then
  FOUND_BIN="${TMP_DIR}/${BIN_NAME}"
else
  FOUND_BIN="$(find "$TMP_DIR" -maxdepth 2 -type f -name 'vpn-tool*' ! -name '*.tar.gz' ! -name 'SHA256SUMS.txt' | head -n 1 || true)"
fi

if [ -z "$FOUND_BIN" ] || [ ! -f "$FOUND_BIN" ]; then
  echo "Error: extracted binary not found in ${ARCHIVE}" >&2
  exit 1
fi

chmod +x "$FOUND_BIN"

if [ "$USE_SUDO" -eq 1 ] && [ ! -w "$INSTALL_DIR" ]; then
  if command -v sudo >/dev/null 2>&1; then
    sudo mkdir -p "$INSTALL_DIR"
    sudo mv "$FOUND_BIN" "${INSTALL_DIR}/${BIN_NAME}"
  else
    mkdir -p "$INSTALL_DIR"
    mv "$FOUND_BIN" "${INSTALL_DIR}/${BIN_NAME}"
  fi
else
  mkdir -p "$INSTALL_DIR"
  mv "$FOUND_BIN" "${INSTALL_DIR}/${BIN_NAME}"
fi

echo "Installed ${BIN_NAME} ${TAG} to ${INSTALL_DIR}/${BIN_NAME}"
