#!/bin/sh
# Sign a release's SHA256SUMS on the maintainer's own machine. The private keys never leave it.
#
#   scripts/sign-release.sh path/to/SHA256SUMS      writes SHA256SUMS.slh.sig and SHA256SUMS.ed25519.sig
#   scripts/sign-release.sh --init                  makes the two key pairs once (refuses to overwrite)
#
# Keys live in CLOT_RELEASE_KEYS (or BLOODGATE_RELEASE_KEYS; default ~/.bloodgate-release, mode 0700): slh.pem and ed25519.pem
# (private, 0600) plus slh.pub.pem and ed25519.pub.pem. Needs OpenSSL 3.5+ (macOS: brew install openssl).
set -eu
keys=${CLOT_RELEASE_KEYS:-${BLOODGATE_RELEASE_KEYS:-$HOME/.bloodgate-release}}
O=
for o in ${OPENSSL:-} /opt/homebrew/bin/openssl /opt/homebrew/opt/openssl@3/bin/openssl openssl; do
  if command -v "$o" >/dev/null 2>&1 && "$o" list -signature-algorithms 2>/dev/null | grep -qi 'slh-dsa-shake-128s'; then O=$o; break; fi
done
[ -n "$O" ] || { echo "sign-release: needs OpenSSL 3.5+ with SLH-DSA (brew install openssl)" >&2; exit 1; }

if [ "${1:-}" = --init ]; then
  [ ! -e "$keys/slh.pem" ] && [ ! -e "$keys/ed25519.pem" ] || { echo "sign-release: keys already exist in $keys" >&2; exit 1; }
  (umask 077; mkdir -p "$keys"
    "$O" genpkey -algorithm SLH-DSA-SHAKE-128s -out "$keys/slh.pem"
    "$O" genpkey -algorithm ED25519 -out "$keys/ed25519.pem")
  "$O" pkey -in "$keys/slh.pem" -pubout -out "$keys/slh.pub.pem"
  "$O" pkey -in "$keys/ed25519.pem" -pubout -out "$keys/ed25519.pub.pem"
  echo "sign-release: keys made in $keys. Public keys to compile in (keys/ and src/release_sig.blood):"
  cat "$keys/slh.pub.pem" "$keys/ed25519.pub.pem"
  exit 0
fi

sums=${1:?usage: scripts/sign-release.sh path/to/SHA256SUMS | --init}
[ -s "$sums" ] || { echo "sign-release: no file $sums, or it is empty" >&2; exit 1; }
grep -Eqv '^[0-9a-f]{64}  [A-Za-z0-9._-]+$' "$sums" && { echo "sign-release: $sums has lines that are not '<sha256>  <name>'" >&2; exit 1; }
for k in slh ed25519; do
  [ -f "$keys/$k.pem" ] || { echo "sign-release: missing $keys/$k.pem (run --init once)" >&2; exit 1; }
done
echo "sign-release: signing these files:"
cat "$sums"
"$O" pkeyutl -sign -inkey "$keys/slh.pem" -rawin -in "$sums" -out "$sums.slh.sig"
"$O" pkeyutl -sign -inkey "$keys/ed25519.pem" -rawin -in "$sums" -out "$sums.ed25519.sig"
"$O" pkeyutl -verify -pubin -inkey "$keys/slh.pub.pem" -rawin -in "$sums" -sigfile "$sums.slh.sig" >/dev/null
"$O" pkeyutl -verify -pubin -inkey "$keys/ed25519.pub.pem" -rawin -in "$sums" -sigfile "$sums.ed25519.sig" >/dev/null
echo "sign-release: wrote $sums.slh.sig ($(wc -c < "$sums.slh.sig" | tr -d ' ') bytes) and $sums.ed25519.sig, both verified"
