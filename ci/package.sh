#!/usr/bin/env bash
# Puts the plugin folder together for a release zip or a CI artifact:
#
#   ci/package.sh <exe dir> <vcpkg triplet dir> <output dir>
#
# <output dir>/rustdesk/ gets the exe, the files Casement reads and the
# licences of the code built into the exe: those of the libraries vcpkg
# built (the triplet dir, for example vcpkg/installed/x64-windows-static,
# has them), in licenses/rust-crates.txt those of the crates, written by
# cargo-about (cargo install cargo-about --locked --version 0.9.3
# --features cli) from about.toml and about.hbs, and the ones in
# ci/licenses/ that neither brings along.
set -euo pipefail

if [ $# -ne 3 ]; then
    echo "usage: $0 <exe dir> <vcpkg triplet dir> <output dir>" >&2
    exit 2
fi
exe=$1
libs=$2
out=$3
root=$(cd "$(dirname "$0")/.." && pwd)
dest="$out/rustdesk"

rm -rf "$dest"
mkdir -p "$dest/licenses"
cp "$exe/casement-rustdesk.exe" "$dest/"
for f in plugin.json icon.png LICENSE README.md CHANGELOG.md; do cp "$root/$f" "$dest/"; done

# Each library vcpkg built, including the ones those need, installs its
# licence as share/<port>/copyright.
ports=0
for f in "$libs"/share/*/copyright; do
    [ -f "$f" ] || continue
    port=$(basename "$(dirname "$f")")
    cp "$f" "$dest/licenses/$port.txt"
    ports=$((ports + 1))
done
if [ "$ports" -eq 0 ]; then
    echo "no licences under $libs/share" >&2
    exit 1
fi

# The licences of the x86inc.asm that libvpx's and aom's assembly code uses,
# of libsodium, which libsodium-sys builds in, of the Rust standard library
# and of the C++ zmij (the zmij crate is a port of it).
for f in x86inc.txt libsodium.txt rust-std.txt zmij.txt; do cp "$root/ci/licenses/$f" "$dest/licenses/"; done

# Some crates come without their licence text; the licence files are in
# ci/licenses/ too. cargo-about takes such a file only by a path from the
# crate's own folder or by an absolute path, so this run's config is
# about.toml with those entries added. The checksums are taken here because
# git may check the files out with CRLF line ends.
config=$(mktemp)
trap 'rm -f "$config"' EXIT
cp "$root/about.toml" "$config"
files=$(cd "$root/ci/licenses" && { pwd -W 2>/dev/null || pwd; })
clarify() {
    local crate=$1 licence=$2 file=$3
    local sum
    sum=$(sha256sum "$root/ci/licenses/$file" | cut -d' ' -f1)
    printf '\n[%s.clarify]\nlicense = "%s"\n[[%s.clarify.files]]\npath = "%s"\nlicense = "%s"\nchecksum = "%s"\n' \
        "$crate" "$licence" "$crate" "$files/$file" "$licence" "$sum" >> "$config"
}
# RustDesk's own crates, from its repositories at the commits in Cargo.lock,
# under RustDesk's licence (its LICENCE file, AGPL-3.0).
clarify hbb_common AGPL-3.0-only rustdesk.txt
clarify base AGPL-3.0-only rustdesk.txt
clarify default_net AGPL-3.0-only rustdesk.txt
# Part of rust-dlopen (MIT, Szymon Wieloch).
clarify dlopen_derive MIT dlopen.txt
cargo about generate --locked --fail -c "$config" -m "$root/Cargo.toml" \
    -o "$dest/licenses/rust-crates.txt" "$root/about.hbs"

echo "packaged $dest:"
(cd "$dest" && find . -type f | sort)
