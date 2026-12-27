#!/bin/sh
# Installer test with no network: pack the fresh build like a release, install it from a file:// mirror,
# run it, then prove a tampered archive is refused. When OpenSSL 3.5+ is here it also signs the mirror with
# throwaway SLH-DSA + Ed25519 keys made inside the temp dir, and proves the installer accepts good
# signatures, refuses a bad one, warns on an unsigned release and refuses it with CLOT_REQUIRE_SIG=1.
set -eu
bin=${1:-./build/clot-next}
scan=${2:-./build/clot-scan-next}
case "$(uname -s):$(uname -m)" in
  Linux:x86_64) asset=clot-linux-x86_64.tar.gz ;;
  Darwin:arm64) asset=clot-macos-arm64.tar.gz ;;
  *) echo "test-install: no release asset for this platform, skipped"; exit 0 ;;
esac
root=$(pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
fail() { echo "test-install: $1"; exit 1; }
inst() { CLOT_INSTALL_BASE_URL="file://$tmp/mirror" sh "$root/install.sh" --prefix "$tmp/$1" >"$tmp/$1.log" 2>&1; }
mkdir -p "$tmp/pack" "$tmp/mirror"
cp "$bin" "$tmp/pack/clot"
cp "$scan" "$tmp/pack/clot-scan"
tar -czf "$tmp/mirror/$asset" -C "$tmp/pack" clot clot-scan
(cd "$tmp/mirror" && { sha256sum "$asset" 2>/dev/null || shasum -a 256 "$asset"; } > SHA256SUMS)

signed=skipped
O=
for o in openssl /opt/homebrew/bin/openssl /opt/homebrew/opt/openssl@3/bin/openssl; do
  if command -v "$o" >/dev/null 2>&1 && "$o" list -signature-algorithms 2>/dev/null | grep -qi 'slh-dsa-shake-128s'; then O=$o; break; fi
done
if [ -n "$O" ]; then
  k="$tmp/keys"; mkdir -p "$k"; chmod 700 "$k"
  "$O" genpkey -algorithm SLH-DSA-SHAKE-128s -out "$k/slh.pem" 2>/dev/null
  "$O" genpkey -algorithm ED25519 -out "$k/ed.pem" 2>/dev/null
  "$O" pkey -in "$k/slh.pem" -pubout -out "$k/release-slh-dsa-shake-128s.pub.pem"
  "$O" pkey -in "$k/ed.pem" -pubout -out "$k/release-ed25519.pub.pem"
  sign() { "$O" pkeyutl -sign -inkey "$k/$1.pem" -rawin -in "$tmp/mirror/SHA256SUMS" -out "$tmp/mirror/SHA256SUMS.$2.sig"; }
  sign slh slh; sign ed ed25519
  export CLOT_INSTALL_KEYS_DIR="$k"
  inst good || { cat "$tmp/good.log"; fail "a correctly signed release was refused"; }
  grep -q 'Signatures verified: SLH-DSA-SHAKE-128s + Ed25519' "$tmp/good.log" || fail "signatures were not checked"
  "$tmp/good/bin/clot" version | grep -q "^clot " || fail "signed install does not run"
  for s in slh ed25519; do
    cp "$tmp/mirror/SHA256SUMS.$s.sig" "$tmp/keep.sig"
    printf '\001' | dd of="$tmp/mirror/SHA256SUMS.$s.sig" bs=1 seek=100 conv=notrunc 2>/dev/null
    if inst "bad-$s"; then fail "a bad $s signature was accepted"; fi
    [ ! -e "$tmp/bad-$s/bin/clot" ] || fail "a bad $s signature left a binary behind"
    mv "$tmp/keep.sig" "$tmp/mirror/SHA256SUMS.$s.sig"
  done
  printf 'x' >> "$tmp/mirror/SHA256SUMS"
  if inst bad-sums; then fail "an edited SHA256SUMS passed its signatures"; fi
  (cd "$tmp/mirror" && { sha256sum "$asset" 2>/dev/null || shasum -a 256 "$asset"; } > SHA256SUMS)
  inst good2 || fail "re-signed mirror broke"
  mv "$tmp/mirror/SHA256SUMS.slh.sig" "$tmp/mirror/SHA256SUMS.ed25519.sig" "$tmp/"
  inst unsigned || fail "an unsigned release was refused without CLOT_REQUIRE_SIG"
  grep -q 'warning: this release is not signed' "$tmp/unsigned.log" || fail "an unsigned release gave no warning"
  if CLOT_REQUIRE_SIG=1 inst required; then fail "CLOT_REQUIRE_SIG=1 installed an unsigned release"; fi
  [ ! -e "$tmp/required/bin/clot" ] || fail "CLOT_REQUIRE_SIG=1 left a binary behind"
  unset CLOT_INSTALL_KEYS_DIR
  signed="signatures good/bad/unsigned/required ok ($O)"
fi

inst prefix || { cat "$tmp/prefix.log"; fail "install failed"; }
"$tmp/prefix/bin/clot" version | grep -q "^clot "
"$tmp/prefix/bin/clot-scan" --version >/dev/null
"$tmp/prefix/bin/bloodgate" version | grep -q "^clot " || fail "the bloodgate alias does not run clot"
"$tmp/prefix/bin/bloodgate-scan" --version >/dev/null || fail "the bloodgate-scan alias does not run"
printf 'x' >> "$tmp/mirror/$asset"
if inst bad; then fail "a tampered archive was installed"; fi
[ ! -e "$tmp/bad/bin/clot" ] || fail "tampered binary left behind"
echo "test-install: install, run and tamper refusal ok ($asset); $signed"
