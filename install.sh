#!/bin/sh
# Install the clot prebuilt binary with signature (SLH-DSA + Ed25519) and SHA-256 verification.
# Usage: curl -fsSL https://raw.githubusercontent.com/henriquemeireles7/clot/main/install.sh | sh
# Options: sh -s -- --prefix /path/to/dir --version v0.1.0
# CLOT_INSTALL_BASE_URL (or the older BLOODGATE_INSTALL_BASE_URL) overrides where assets come from (a mirror, or file:// in tests).
set -eu

REPO="henriquemeireles7/clot"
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
  Linux:x86_64)               PLAT="linux-x86_64" ;;
  Linux:aarch64|Linux:arm64)  PLAT="linux-arm64" ;;
  Darwin:arm64)               PLAT="macos-arm64" ;;
  *)
    echo "clot install: no prebuilt binary for $OS/$ARCH (build from source with Blood 0.0.23)" >&2
    exit 1
    ;;
esac

BASE_OVERRIDE="${CLOT_INSTALL_BASE_URL:-${BLOODGATE_INSTALL_BASE_URL:-}}"
REQUIRE_SIG="${CLOT_REQUIRE_SIG:-${BLOODGATE_REQUIRE_SIG:-}}"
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
# A release with no signatures is refused, so whoever can tamper with a download cannot just delete them; the
# releases made before signing (v0.1.0 to v0.5.0) are let through only when their SHA256SUMS matches the hash
# pinned below. CLOT_REQUIRE_SIG=1 also stops when nothing here can check the signatures; CLOT_REQUIRE_SIG=0
# lets an unsigned mirror through with a warning. CLOT_INSTALL_KEYS_DIR is for tests.
# The older BLOODGATE_REQUIRE_SIG / BLOODGATE_INSTALL_KEYS_DIR names still work.
PRE_SIGNING_SUMS="
e3953c8880df65b1662556339450f177a68dafde7c56fb4ddb9f547acca61629 v0.1.0
07a29e3a164643d167111dc7f2131e080fc5153724b237c37bbd6e4a0b0d5c0e v0.1.1
75af653a63daa0bd921de05f2feb74dde669ab4115ad0c96dd11988ce0dc62e2 v0.2.0
797c52a00bd2f61b6d7a09a821621006a8e2ffeb0556c5e0d7919ac441153ea1 v0.3.0
39f28d90d84efc0838827f3fe72d97dea5d3fd794cc9ccc3fd967b0287bed901 v0.4.0
fc292b5e5c6947ca3282d318c1d12bba9591403e83d4e7ae19e47bec0d2b7d4b v0.5.0
"

sha256_of() {
  if command -v sha256sum >/dev/null 2>&1; then sha256sum "$1" | awk '{ print tolower($1) }'
  else shasum -a 256 "$1" | awk '{ print tolower($1) }'; fi
}

unsigned_release() {
  pinned=$(printf '%s\n' "$PRE_SIGNING_SUMS" | awk -v h="$(sha256_of "$TMP/SHA256SUMS")" '$1 == h { print $2; exit }')
  if [ -n "$pinned" ] && [ "$REQUIRE_SIG" != 1 ]; then
    echo "Verified: SHA256SUMS is the pinned one of $pinned, released before signing began"; return 0
  fi
  [ "$REQUIRE_SIG" = 0 ] || sig_fail "this release has no signatures; refusing to install (CLOT_REQUIRE_SIG=0 allows an unsigned mirror)"
  echo "warning: this release is not signed; checked with SHA-256 over HTTPS only" >&2
}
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
    unsigned_release; return 0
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
    echo "clot install: release signatures were not verified. The archive checksum will still be checked." >&2
    echo "For signature verification, install OpenSSL 3.5+ with SLH-DSA or use a trusted installation of clot. Rerun with CLOT_REQUIRE_SIG=1 to require verification." >&2
  fi
}

TMP=$(mktemp -d "${TMPDIR:-/tmp}/clot.XXXXXX")
trap 'rm -rf "$TMP"' EXIT
trap 'rm -rf "$TMP"; exit 130' INT
trap 'rm -rf "$TMP"; exit 143' TERM

sum_of() { awk -v f="$1" '$2 == f || $2 == "./" f { print tolower($1); exit }' "$TMP/SHA256SUMS"; }

curl -fsSL "$BASE_URL/SHA256SUMS" -o "$TMP/SHA256SUMS"
# Releases made before the rename ship bloodgate-*.tar.gz holding bloodgate + bloodgate-scan.
NAME=clot
EXPECTED=$(sum_of "clot-$PLAT.tar.gz")
if [ -z "$EXPECTED" ]; then NAME=bloodgate; EXPECTED=$(sum_of "bloodgate-$PLAT.tar.gz"); fi
ASSET="$NAME-$PLAT.tar.gz"
[ -n "$EXPECTED" ] || { echo "clot install: no clot-$PLAT.tar.gz in SHA256SUMS" >&2; exit 1; }
echo "Downloading $ASSET from $REPO ($VERSION)..."
curl -fsSL "$BASE_URL/$ASSET" -o "$TMP/$ASSET"
verify_signatures

ACTUAL=$(sha256_of "$TMP/$ASSET")

[ "$EXPECTED" = "$ACTUAL" ] || {
  echo "clot install: SHA-256 mismatch for $ASSET (expected $EXPECTED, got $ACTUAL)" >&2
  exit 1
}

mkdir -p "$PREFIX/bin"
tar -xzf "$TMP/$ASSET" -C "$TMP"
chmod 755 "$TMP/$NAME"
mv -f "$TMP/$NAME" "$PREFIX/bin/clot"
if [ -f "$TMP/$NAME-scan" ]; then
  chmod 755 "$TMP/$NAME-scan"
  mv -f "$TMP/$NAME-scan" "$PREFIX/bin/clot-scan"
  ln -sf clot-scan "$PREFIX/bin/bloodgate-scan"
fi
# The issue tracker ships as its own binary so `clot` stays small; `clot issue` runs it.
if [ -f "$TMP/clot-issue" ]; then
  chmod 755 "$TMP/clot-issue"
  mv -f "$TMP/clot-issue" "$PREFIX/bin/clot-issue"
fi
# The old command name keeps working for scripts, hooks and CI written before the rename.
ln -sf clot "$PREFIX/bin/bloodgate"

echo "Installed $("$PREFIX/bin/clot" version) -> $PREFIX/bin/clot"
case ":$PATH:" in
  *":$PREFIX/bin:"*) ;;
  *) echo "Add to PATH: export PATH=\"$PREFIX/bin:\$PATH\"" ;;
esac
