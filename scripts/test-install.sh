#!/bin/sh
# Installer test with no network: pack the fresh build like a release, install it from a file:// mirror,
# run it, then prove a tampered archive is refused. When OpenSSL 3.5+ is here it also signs the mirror with
# throwaway SLH-DSA + Ed25519 keys made inside the temp dir, and proves the installer accepts good
# signatures, refuses a bad one and a release whose signatures were deleted. It also covers an unsigned
# mirror with CLOT_REQUIRE_SIG=0, the pre-rename bloodgate-* asset names and a pinned pre-signing release.
set -eu
bin=${1:-./build/clot-next}
scan=${2:-./build/clot-scan-next}
issue=${3:-./build/clot-issue-next}
case "$(uname -s):$(uname -m)" in
  Linux:x86_64)              asset=clot-linux-x86_64.tar.gz ;;
  Linux:aarch64|Linux:arm64) asset=clot-linux-arm64.tar.gz ;;
  Darwin:arm64)              asset=clot-macos-arm64.tar.gz ;;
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
cp "$issue" "$tmp/pack/clot-issue"
tar -czf "$tmp/mirror/$asset" -C "$tmp/pack" clot clot-scan clot-issue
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
  if inst unsigned; then fail "a release with its signatures deleted was installed"; fi
  [ ! -e "$tmp/unsigned/bin/clot" ] || fail "an unsigned release left a binary behind"
  if CLOT_REQUIRE_SIG=1 inst required; then fail "CLOT_REQUIRE_SIG=1 installed an unsigned release"; fi
  [ ! -e "$tmp/required/bin/clot" ] || fail "CLOT_REQUIRE_SIG=1 left a binary behind"
  unset CLOT_INSTALL_KEYS_DIR
  signed="signatures good/bad/deleted/required ok ($O)"
fi

if inst nosig; then fail "an unsigned mirror was installed without CLOT_REQUIRE_SIG=0"; fi
CLOT_REQUIRE_SIG=0 inst prefix || { cat "$tmp/prefix.log"; fail "install failed"; }
grep -q 'warning: this release is not signed' "$tmp/prefix.log" || fail "an unsigned mirror gave no warning"
"$tmp/prefix/bin/clot" version | grep -q "^clot "
"$tmp/prefix/bin/clot-scan" --version >/dev/null
[ -x "$tmp/prefix/bin/clot-issue" ] || fail "clot-issue was not installed"
(cd "$tmp" && env -u CLOT_ISSUE_BIN CLOT_DB="$tmp/issues.db" PATH=/usr/bin:/bin "$tmp/prefix/bin/clot" ready --json >"$tmp/issue.out" 2>&1) || { cat "$tmp/issue.out"; fail "clot ready did not run clot-issue from next to clot"; }
# verify-release runs in clot-issue too: the test vectors are signed with test keys, so the release keys reject them.
rc=0; (cd "$tmp" && env -u CLOT_ISSUE_BIN PATH=/usr/bin:/bin "$tmp/prefix/bin/clot" verify-release "$root/test/vectors/release" >"$tmp/vr.out" 2>&1) || rc=$?
[ "$rc" = 1 ] && grep -q '^SLH-DSA-SHAKE-128s: INVALID' "$tmp/vr.out" || { cat "$tmp/vr.out"; fail "clot verify-release did not run its verifier in clot-issue (exit $rc)"; }
"$tmp/prefix/bin/bloodgate" version | grep -q "^clot " || fail "the bloodgate alias does not run clot"
"$tmp/prefix/bin/bloodgate-scan" --version >/dev/null || fail "the bloodgate-scan alias does not run"
printf 'x' >> "$tmp/mirror/$asset"
if CLOT_REQUIRE_SIG=0 inst bad; then fail "a tampered archive was installed"; fi
[ ! -e "$tmp/bad/bin/clot" ] || fail "tampered binary left behind"

# A release made before the rename: bloodgate-*.tar.gz holding bloodgate + bloodgate-scan.
rm -rf "$tmp/mirror" "$tmp/pack"; mkdir -p "$tmp/mirror" "$tmp/pack"
cp "$bin" "$tmp/pack/bloodgate"; cp "$scan" "$tmp/pack/bloodgate-scan"
old="bloodgate-${asset#clot-}"
tar -czf "$tmp/mirror/$old" -C "$tmp/pack" bloodgate bloodgate-scan
(cd "$tmp/mirror" && { sha256sum "$old" 2>/dev/null || shasum -a 256 "$old"; } > SHA256SUMS)
CLOT_REQUIRE_SIG=0 inst legacy || { cat "$tmp/legacy.log"; fail "a release with the old asset name did not install"; }
"$tmp/legacy/bin/clot" version | grep -q "^clot " || fail "the old asset name did not install clot"
"$tmp/legacy/bin/clot-scan" --version >/dev/null || fail "the old asset name did not install clot-scan"

# A release made before signing passes on its pinned SHA256SUMS hash alone (v0.1.0's bytes here); the
# archive must still match it, and CLOT_REQUIRE_SIG=1 still wants signatures.
printf '%s  %s\n' da456b3907533f889ec969d37e8103a2f10ab507215b6d30f60a4260034a0e44 bloodgate-linux-x86_64.tar.gz \
  39ee05df63eb4b31559fe74c9318566d7cf5385d6e0821afb61a145097bdea0a bloodgate-macos-arm64.tar.gz > "$tmp/mirror/SHA256SUMS"
if inst pinned; then fail "a fake archive passed under a pinned SHA256SUMS"; fi
case "$asset" in
  clot-linux-arm64.tar.gz)
    grep -q 'no clot-linux-arm64.tar.gz in SHA256SUMS' "$tmp/pinned.log" || { cat "$tmp/pinned.log"; fail "v0.1.0 did not reject missing linux-arm64 asset"; }
    ;;
  *)
    grep -q 'pinned one of v0.1.0' "$tmp/pinned.log" || { cat "$tmp/pinned.log"; fail "the pinned v0.1.0 SHA256SUMS was not recognised"; }
    grep -q 'SHA-256 mismatch' "$tmp/pinned.log" || fail "a pinned release skipped the archive hash"
    if CLOT_REQUIRE_SIG=1 inst pinned-req; then fail "CLOT_REQUIRE_SIG=1 took a pinned hash for a signature"; fi
    if grep -q 'pinned one' "$tmp/pinned-req.log"; then fail "CLOT_REQUIRE_SIG=1 accepted a pinned hash"; fi
    ;;
esac

# Linux:aarch64 and Linux:arm64 map to clot-linux-arm64.tar.gz and legacy bloodgate-linux-arm64.tar.gz.
test_linux_arm64() {
  arch_val=$1
  name_prefix=$2
  tag="linux-$arch_val-$name_prefix"
  rm -rf "$tmp/mirror" "$tmp/pack" "$tmp/shim"; mkdir -p "$tmp/mirror" "$tmp/pack" "$tmp/shim"
  cat > "$tmp/shim/uname" <<EOF
#!/bin/sh
case "\${1:-}" in
  -s) echo Linux ;;
  -m) echo $arch_val ;;
  *) exec /usr/bin/uname "\$@" ;;
esac
EOF
  chmod 755 "$tmp/shim/uname"
  if [ "$name_prefix" = clot ]; then
    cp "$bin" "$tmp/pack/clot"; cp "$scan" "$tmp/pack/clot-scan"; cp "$issue" "$tmp/pack/clot-issue"
    tar -czf "$tmp/mirror/clot-linux-arm64.tar.gz" -C "$tmp/pack" clot clot-scan clot-issue
    (cd "$tmp/mirror" && { sha256sum clot-linux-arm64.tar.gz 2>/dev/null || shasum -a 256 clot-linux-arm64.tar.gz; } > SHA256SUMS)
  else
    cp "$bin" "$tmp/pack/bloodgate"; cp "$scan" "$tmp/pack/bloodgate-scan"
    tar -czf "$tmp/mirror/bloodgate-linux-arm64.tar.gz" -C "$tmp/pack" bloodgate bloodgate-scan
    (cd "$tmp/mirror" && { sha256sum bloodgate-linux-arm64.tar.gz 2>/dev/null || shasum -a 256 bloodgate-linux-arm64.tar.gz; } > SHA256SUMS)
  fi
  PATH="$tmp/shim:$PATH" CLOT_REQUIRE_SIG=0 inst "$tag" || { cat "$tmp/$tag.log"; fail "Linux:$arch_val ($name_prefix) did not install"; }
  grep -q "Downloading ${name_prefix}-linux-arm64.tar.gz" "$tmp/$tag.log" || { cat "$tmp/$tag.log"; fail "Linux:$arch_val did not select ${name_prefix}-linux-arm64.tar.gz"; }
  "$tmp/$tag/bin/clot" version | grep -q "^clot " || fail "Linux:$arch_val ($name_prefix) installed binary does not run"
}
test_linux_arm64 aarch64 clot
test_linux_arm64 arm64 bloodgate

# Local atomic installer (scripts/install-local.sh): cold install, repeat no-op, and tampered-binary rollback.
local_bin="$tmp/local-bin"
out_cold=$(CLOT_INSTALL_DIR="$local_bin" sh "$root/scripts/install-local.sh" "$bin" "$scan" "$issue" 2>&1) || {
  echo "$out_cold"; fail "install-local.sh cold install failed"
}
printf '%s\n' "$out_cold" | grep -q 'installed=3 unchanged=0' || { echo "$out_cold"; fail "install-local.sh cold counts wrong"; }
[ "$(readlink "$local_bin/bloodgate")" = "clot" ] || fail "install-local.sh bloodgate symlink wrong"
[ "$(readlink "$local_bin/bloodgate-scan")" = "clot-scan" ] || fail "install-local.sh bloodgate-scan symlink wrong"
"$local_bin/clot" version | grep -q "^clot " || fail "install-local.sh installed clot does not run"
"$local_bin/clot-scan" --version >/dev/null || fail "install-local.sh installed clot-scan does not run"
[ -z "$(find "$local_bin" -maxdepth 1 -name '.*')" ] || fail "install-local.sh left temp files after cold install"

out_noop=$(CLOT_INSTALL_DIR="$local_bin" sh "$root/scripts/install-local.sh" "$bin" "$scan" "$issue" 2>&1) || {
  echo "$out_noop"; fail "install-local.sh repeat no-op failed"
}
printf '%s\n' "$out_noop" | grep -q 'installed=0 unchanged=3' || { echo "$out_noop"; fail "install-local.sh no-op counts wrong"; }

printf '#!/bin/sh\necho corrupted\nexit 1\n' > "$tmp/bad-scan"
chmod 755 "$tmp/bad-scan"
if CLOT_INSTALL_DIR="$local_bin" sh "$root/scripts/install-local.sh" "$bin" "$tmp/bad-scan" "$issue" >"$tmp/bad-local.log" 2>&1; then
  fail "install-local.sh accepted a bad clot-scan binary"
fi
[ -z "$(find "$local_bin" -maxdepth 1 -name '.*')" ] || fail "install-local.sh left temp files after failed install"
cmp -s "$scan" "$local_bin/clot-scan" || fail "install-local.sh corrupted existing working clot-scan on failure"
"$local_bin/clot-scan" --version >/dev/null || fail "install-local.sh broke existing clot-scan on failure"

# Hostile inputs on install-local.sh: spaces in CLOT_INSTALL_DIR, pre-existing symlinks (file & dir),
# real directory blocking target, empty/truncated/unreadable/missing/read-only source binaries.
space_bin="$tmp/clot dir with spaces"
out_sp=$(CLOT_INSTALL_DIR="$space_bin" sh "$root/scripts/install-local.sh" "$bin" "$scan" "$issue" 2>&1) || {
  echo "$out_sp"; fail "install-local.sh failed with spaces in CLOT_INSTALL_DIR"
}
printf '%s\n' "$out_sp" | grep -q 'installed=3 unchanged=0' || { echo "$out_sp"; fail "install-local.sh space-dir counts wrong"; }
"$space_bin/clot" version | grep -q "^clot " || fail "install-local.sh space-dir binary does not run"
[ -z "$(find "$space_bin" -maxdepth 1 -name '.*')" ] || fail "install-local.sh left temp files in space dir"

sym_bin="$tmp/sym-bin"
mkdir -p "$sym_bin" "$tmp/victim-dir"
printf 'untouched\n' > "$tmp/victim-file"
ln -s "$tmp/victim-file" "$sym_bin/clot"
ln -s "$tmp/victim-dir" "$sym_bin/clot-scan"
CLOT_INSTALL_DIR="$sym_bin" sh "$root/scripts/install-local.sh" "$bin" "$scan" "$issue" >"$tmp/sym.log" 2>&1 || {
  cat "$tmp/sym.log"; fail "install-local.sh failed replacing pre-existing symlinks"
}
[ ! -L "$sym_bin/clot" ] && [ -f "$sym_bin/clot" ] || fail "install-local.sh did not replace file symlink at dest/clot"
[ "$(cat "$tmp/victim-file")" = "untouched" ] || fail "install-local.sh modified symlink target file"
[ ! -L "$sym_bin/clot-scan" ] && [ -f "$sym_bin/clot-scan" ] || fail "install-local.sh did not replace dir symlink at dest/clot-scan"
[ -z "$(ls -A "$tmp/victim-dir")" ] || fail "install-local.sh followed dir symlink into victim-dir"

dir_bin="$tmp/dir-block"
mkdir -p "$dir_bin/clot"
if CLOT_INSTALL_DIR="$dir_bin" sh "$root/scripts/install-local.sh" "$bin" "$scan" "$issue" >"$tmp/dir-block.log" 2>&1; then
  fail "install-local.sh accepted a real directory at dest/clot"
fi
[ -z "$(ls -A "$dir_bin/clot")" ] || fail "install-local.sh wrote inside real directory dest/clot"

: > "$tmp/empty-bin"
if CLOT_INSTALL_DIR="$tmp/err-empty" sh "$root/scripts/install-local.sh" "$tmp/empty-bin" "$scan" "$issue" >"$tmp/empty.log" 2>&1; then
  fail "install-local.sh accepted an empty binary"
fi
head -c 64 "$bin" > "$tmp/trunc-bin"
if CLOT_INSTALL_DIR="$tmp/err-trunc" sh "$root/scripts/install-local.sh" "$tmp/trunc-bin" "$scan" "$issue" >"$tmp/trunc.log" 2>&1; then
  fail "install-local.sh accepted a truncated binary"
fi
[ -z "$(find "$tmp/err-trunc" -maxdepth 1 -name '.*')" ] || fail "install-local.sh left temp files after truncated binary"
if CLOT_INSTALL_DIR="$tmp/err-miss" sh "$root/scripts/install-local.sh" "$tmp/does-not-exist" "$scan" "$issue" >"$tmp/miss.log" 2>&1; then
  fail "install-local.sh accepted a missing binary"
fi

cp "$bin" "$tmp/ro-bin"
chmod 444 "$tmp/ro-bin"
CLOT_INSTALL_DIR="$tmp/ro-dest" sh "$root/scripts/install-local.sh" "$tmp/ro-bin" "$scan" "$issue" >"$tmp/ro.log" 2>&1 || {
  cat "$tmp/ro.log"; fail "install-local.sh failed on read-only source binary"
}
[ -x "$tmp/ro-dest/clot" ] && "$tmp/ro-dest/clot" version | grep -q "^clot " || fail "install-local.sh read-only source not installed executable"
chmod 000 "$tmp/ro-bin"
if CLOT_INSTALL_DIR="$tmp/err-unreadable" sh "$root/scripts/install-local.sh" "$tmp/ro-bin" "$scan" "$issue" >"$tmp/unread.log" 2>&1; then
  chmod 644 "$tmp/ro-bin"; fail "install-local.sh accepted an unreadable source binary"
fi
chmod 644 "$tmp/ro-bin"

echo "test-install: install, run, tamper, deleted-signature, old-name, linux-arm64, install-local and pinned-hash checks ok ($asset); $signed"
