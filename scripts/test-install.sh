#!/bin/sh
# Installer test with no network: pack the fresh build like a release, install it from a file:// mirror,
# run it, then prove a tampered archive is refused.
set -eu
bin=${1:-./build/bloodgate-next}
scan=${2:-./build/bloodgate-scan-next}
case "$(uname -s):$(uname -m)" in
  Linux:x86_64) asset=bloodgate-linux-x86_64.tar.gz ;;
  Darwin:arm64) asset=bloodgate-macos-arm64.tar.gz ;;
  *) echo "test-install: no release asset for this platform, skipped"; exit 0 ;;
esac
root=$(pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp/pack" "$tmp/mirror"
cp "$bin" "$tmp/pack/bloodgate"
cp "$scan" "$tmp/pack/bloodgate-scan"
tar -czf "$tmp/mirror/$asset" -C "$tmp/pack" bloodgate bloodgate-scan
(cd "$tmp/mirror" && { sha256sum "$asset" 2>/dev/null || shasum -a 256 "$asset"; } > SHA256SUMS)
BLOODGATE_INSTALL_BASE_URL="file://$tmp/mirror" sh "$root/install.sh" --prefix "$tmp/prefix" >/dev/null
"$tmp/prefix/bin/bloodgate" version | grep -q '^bloodgate '
"$tmp/prefix/bin/bloodgate-scan" --version >/dev/null
printf 'x' >> "$tmp/mirror/$asset"
if BLOODGATE_INSTALL_BASE_URL="file://$tmp/mirror" sh "$root/install.sh" --prefix "$tmp/bad" >/dev/null 2>&1; then
  echo "test-install: a tampered archive was installed"; exit 1
fi
[ ! -e "$tmp/bad/bin/bloodgate" ] || { echo "test-install: tampered binary left behind"; exit 1; }
echo "test-install: install, run and tamper refusal ok ($asset)"
