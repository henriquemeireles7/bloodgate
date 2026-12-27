#!/bin/sh
# Install the clot prebuilt binary with signature (SLH-DSA + Ed25519) and SHA-256 verification.
# Usage: curl -fsSL https://raw.githubusercontent.com/henriquemeireles7/bloodgate/main/install.sh | sh
# Options: sh -s -- --prefix /path/to/dir --version v0.1.0
# CLOT_INSTALL_BASE_URL (or the older BLOODGATE_INSTALL_BASE_URL) overrides where assets come from (a mirror, or file:// in tests).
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
    *) echo "clot install: unknown option $1" >&2; exit 2 ;;
  esac
done

OS=$(uname -s)
ARCH=$(uname -m)
case "$OS:$ARCH" in
  Linux:x86_64)   ASSET="clot-linux-x86_64.tar.gz" ;;
  Darwin:arm64)   ASSET="clot-macos-arm64.tar.gz" ;;
  *)
    echo "clot install: no prebuilt binary for $OS/$ARCH (build from source with Blood 0.0.23)" >&2
    exit 1
    ;;
esac

BASE_OVERRIDE="${CLOT_INSTALL_BASE_URL:-${BLOODGATE_INSTALL_BASE_URL:-}}"
REQUIRE_SIG="${CLOT_REQUIRE_SIG:-${BLOODGATE_REQUIRE_SIG:-0}}"
KEYS_OVERRIDE="${CLOT_INSTALL_KEYS_DIR:-${BLOODGATE_INSTALL_KEYS_DIR:-}}"
if [ -n "$BASE_OVERRIDE" ]; then
  BASE_URL="$BASE_OVERRIDE"
elif [ "$VERSION" = "latest" ]; then
  BASE_URL="https://github.com/$REPO/releases/latest/download"
else
  BASE_URL="https://github.com/$REPO/releases/download/$VERSION"
fi

# Release signatures: SHA256SUMS is signed twice on the maintainer's own machine, with SLH-DSA-SHAKE-128s
# (FIPS 205, hash-only, post-quantum) and Ed25519. Both must verify. Checked with OpenSSL 3.5+ when one is
# installed, else with a clot (or bloodgate) already on this machine; a bad signature always stops the install.
# CLOT_REQUIRE_SIG=1 also stops when nothing here can check them. CLOT_INSTALL_KEYS_DIR is for tests.
# The older BLOODGATE_REQUIRE_SIG / BLOODGATE_INSTALL_KEYS_DIR names still work.
write_release_keys() {
  cat > "$1/release-slh-dsa-shake-128s.pub.pem" <<'PEM'
-----BEGIN PUBLIC KEY-----
MDAwCwYJYIZIAWUDBAMaAyEAxKaEjPo9Fh9ejzqddTdYmDxVvF5n7PaxTdySXeYc
l9M=
-----END PUBLIC KEY-----
PEM
  cat > "$1/release-ed25519.pub.pem" <<'PEM'
-----BEGIN PUBLIC KEY-----
MCowBQYDK2VwAyEAfdFShemNzHFG+asF7dCmE+0g4Mo6GicQfxCk0Lz0Rt8=
-----END PUBLIC KEY-----
PEM
}

pq_openssl() {
  for o in openssl /opt/homebrew/bin/openssl /opt/homebrew/opt/openssl@3/bin/openssl /usr/local/opt/openssl@3/bin/openssl; do
    if command -v "$o" >/dev/null 2>&1 && "$o" list -signature-algorithms 2>/dev/null | grep -qi 'slh-dsa-shake-128s'; then
      echo "$o"; return 0
    fi
  done
  return 1
}

sig_fail() { echo "clot install: $1" >&2; exit 1; }

verify_signatures() {
  if ! curl -fsSL "$BASE_URL/SHA256SUMS.slh.sig" -o "$TMP/SHA256SUMS.slh.sig" 2>/dev/null \
    || ! curl -fsSL "$BASE_URL/SHA256SUMS.ed25519.sig" -o "$TMP/SHA256SUMS.ed25519.sig" 2>/dev/null; then
    [ "$REQUIRE_SIG" = 1 ] && sig_fail "this release has no signatures and CLOT_REQUIRE_SIG=1"
    echo "warning: this release is not signed; checked with SHA-256 over HTTPS only" >&2
    return 0
  fi
  KEYS="$KEYS_OVERRIDE"
  if [ -z "$KEYS" ]; then KEYS="$TMP/keys"; mkdir -p "$KEYS"; write_release_keys "$KEYS"; fi
  if O=$(pq_openssl); then
    "$O" pkeyutl -verify -pubin -inkey "$KEYS/release-slh-dsa-shake-128s.pub.pem" -rawin -in "$TMP/SHA256SUMS" -sigfile "$TMP/SHA256SUMS.slh.sig" >/dev/null 2>&1 \
      || sig_fail "SLH-DSA signature on SHA256SUMS does not verify; refusing to install"
    "$O" pkeyutl -verify -pubin -inkey "$KEYS/release-ed25519.pub.pem" -rawin -in "$TMP/SHA256SUMS" -sigfile "$TMP/SHA256SUMS.ed25519.sig" >/dev/null 2>&1 \
      || sig_fail "Ed25519 signature on SHA256SUMS does not verify; refusing to install"
    echo "Signatures verified: SLH-DSA-SHAKE-128s + Ed25519 ($O)"
  else
    rc=9
    OLD=$(command -v clot 2>/dev/null || command -v bloodgate 2>/dev/null || true)
    if [ -z "$KEYS_OVERRIDE" ] && [ -n "$OLD" ]; then
      rc=0; "$OLD" verify-release "$TMP" >/dev/null 2>&1 || rc=$?
    fi
    case "$rc" in
      0) echo "Signatures verified: SLH-DSA-SHAKE-128s + Ed25519 (by the clot already installed)"; return 0 ;;
      1) sig_fail "release signatures do not verify (checked by $OLD); refusing to install" ;;
    esac
    [ "$REQUIRE_SIG" = 1 ] && sig_fail "no OpenSSL 3.5+ or earlier clot here to check signatures, and CLOT_REQUIRE_SIG=1"
    echo "warning: signatures not checked (needs OpenSSL 3.5+, e.g. brew install openssl). After install, run: clot verify-release <dir with SHA256SUMS and .sig files>" >&2
  fi
}

TMP=$(mktemp -d "${TMPDIR:-/tmp}/clot.XXXXXX")
trap 'rm -rf "$TMP"' EXIT

echo "Downloading $ASSET from $REPO ($VERSION)..."
curl -fsSL "$BASE_URL/$ASSET" -o "$TMP/$ASSET"
curl -fsSL "$BASE_URL/SHA256SUMS" -o "$TMP/SHA256SUMS"
verify_signatures

EXPECTED=$(awk -v f="$ASSET" '$2 == f || $2 == "./" f { print tolower($1); exit }' "$TMP/SHA256SUMS")
[ -n "$EXPECTED" ] || { echo "clot install: $ASSET missing from SHA256SUMS" >&2; exit 1; }

if command -v sha256sum >/dev/null 2>&1; then
  ACTUAL=$(sha256sum "$TMP/$ASSET" | awk '{ print tolower($1) }')
else
  ACTUAL=$(shasum -a 256 "$TMP/$ASSET" | awk '{ print tolower($1) }')
fi

[ "$EXPECTED" = "$ACTUAL" ] || {
  echo "clot install: SHA-256 mismatch for $ASSET (expected $EXPECTED, got $ACTUAL)" >&2
  exit 1
}

mkdir -p "$PREFIX/bin"
tar -xzf "$TMP/$ASSET" -C "$TMP"
chmod 755 "$TMP/clot"
mv -f "$TMP/clot" "$PREFIX/bin/clot"
if [ -f "$TMP/clot-scan" ]; then
  chmod 755 "$TMP/clot-scan"
  mv -f "$TMP/clot-scan" "$PREFIX/bin/clot-scan"
  ln -sf clot-scan "$PREFIX/bin/bloodgate-scan"
fi
# The old command name keeps working for scripts, hooks and CI written before the rename.
ln -sf clot "$PREFIX/bin/bloodgate"

echo "Installed $("$PREFIX/bin/clot" version) -> $PREFIX/bin/clot (bloodgate -> clot)"
case ":$PATH:" in
  *":$PREFIX/bin:"*) ;;
  *) echo "Add to PATH: export PATH=\"$PREFIX/bin:\$PATH\"" ;;
esac
