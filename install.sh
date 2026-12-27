#!/bin/sh
# Install bloodgate prebuilt binary with SHA-256 verification.
# Usage: curl -fsSL https://raw.githubusercontent.com/henriquemeireles7/bloodgate/main/install.sh | sh
# Options: sh -s -- --prefix /path/to/dir --version v0.1.0
# BLOODGATE_INSTALL_BASE_URL overrides where assets come from (a mirror, or file:// in tests).
set -eu

REPO="henriquemeireles7/bloodgate"
PREFIX="${PREFIX:-$HOME/.local}"
VERSION="latest"

while [ $# -gt 0 ]; do
  case "$1" in
    --prefix) PREFIX="$2"; shift 2 ;;
    --version) VERSION="$2"; shift 2 ;;
    -h|--help)
      echo "usage: install.sh [--prefix DIR] [--version TAG]"
      exit 0
      ;;
    *) echo "bloodgate install: unknown option $1" >&2; exit 2 ;;
  esac
done

OS=$(uname -s)
ARCH=$(uname -m)
case "$OS:$ARCH" in
  Linux:x86_64)   ASSET="bloodgate-linux-x86_64.tar.gz" ;;
  Darwin:arm64)   ASSET="bloodgate-macos-arm64.tar.gz" ;;
  *)
    echo "bloodgate install: no prebuilt binary for $OS/$ARCH (build from source with Blood 0.0.23)" >&2
    exit 1
    ;;
esac

if [ -n "${BLOODGATE_INSTALL_BASE_URL:-}" ]; then
  BASE_URL="$BLOODGATE_INSTALL_BASE_URL"
elif [ "$VERSION" = "latest" ]; then
  BASE_URL="https://github.com/$REPO/releases/latest/download"
else
  BASE_URL="https://github.com/$REPO/releases/download/$VERSION"
fi

TMP=$(mktemp -d "${TMPDIR:-/tmp}/bloodgate.XXXXXX")
trap 'rm -rf "$TMP"' EXIT

echo "Downloading $ASSET from $REPO ($VERSION)..."
curl -fsSL "$BASE_URL/$ASSET" -o "$TMP/$ASSET"
curl -fsSL "$BASE_URL/SHA256SUMS" -o "$TMP/SHA256SUMS"

EXPECTED=$(awk -v f="$ASSET" '$2 == f || $2 == "./" f { print tolower($1); exit }' "$TMP/SHA256SUMS")
[ -n "$EXPECTED" ] || { echo "bloodgate install: $ASSET missing from SHA256SUMS" >&2; exit 1; }

if command -v sha256sum >/dev/null 2>&1; then
  ACTUAL=$(sha256sum "$TMP/$ASSET" | awk '{ print tolower($1) }')
else
  ACTUAL=$(shasum -a 256 "$TMP/$ASSET" | awk '{ print tolower($1) }')
fi

[ "$EXPECTED" = "$ACTUAL" ] || {
  echo "bloodgate install: SHA-256 mismatch for $ASSET (expected $EXPECTED, got $ACTUAL)" >&2
  exit 1
}

mkdir -p "$PREFIX/bin"
tar -xzf "$TMP/$ASSET" -C "$TMP"
chmod 755 "$TMP/bloodgate"
mv -f "$TMP/bloodgate" "$PREFIX/bin/bloodgate"
if [ -f "$TMP/bloodgate-scan" ]; then
  chmod 755 "$TMP/bloodgate-scan"
  mv -f "$TMP/bloodgate-scan" "$PREFIX/bin/bloodgate-scan"
fi

echo "Installed $("$PREFIX/bin/bloodgate" version) -> $PREFIX/bin/bloodgate"
case ":$PATH:" in
  *":$PREFIX/bin:"*) ;;
  *) echo "Add to PATH: export PATH=\"$PREFIX/bin:\$PATH\"" ;;
esac
