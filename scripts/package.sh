#!/usr/bin/env bash
# Packs a release build of Acid OS into a download people can unpack and run.
#
#   cargo build --release --locked --manifest-path v3/Cargo.toml -p acid-os
#   scripts/package.sh v3.0.0 [OUT_DIR]
#
# Linux gives acid-os-VERSION-linux-x86_64.tar.gz, Windows (Git Bash) gives
# acid-os-VERSION-windows-x86_64.zip. Inside: the program, the runtime
# folders it loads (v3/apps, v3/fsroot, v3/carts) and the licence files, in
# the layout the program expects, so it runs from wherever it's unpacked.
set -euo pipefail

version=${1:?usage: package.sh VERSION [OUT_DIR]}
out=${2:-dist}
repo=$(git rev-parse --show-toplevel)
cd "$repo"

case "$(uname -s)" in
  Linux) os=linux; exe=acid-os ;;
  MINGW*|MSYS*|CYGWIN*) os=windows; exe=acid-os.exe ;;
  *) echo "package.sh: unsupported system $(uname -s)" >&2; exit 1 ;;
esac
[ "$(uname -m)" = x86_64 ] || { echo "package.sh: only x86_64 builds are packaged" >&2; exit 1; }

bin=v3/target/release/$exe
[ -f "$bin" ] || { echo "no $bin: build with --release first" >&2; exit 1; }

name=acid-os-$version-$os-x86_64
stage=$(mktemp -d)
trap 'rm -rf "$stage"' EXIT
dir=$stage/$name
mkdir -p "$dir/v3"

cp "$bin" "$dir/"
cp README.md LICENSE THIRD_PARTY_NOTICES.md "$dir/"
# Only committed files: no test leftovers from this checkout's v3/fsroot.
git archive HEAD v3/apps v3/fsroot v3/carts | tar -x -C "$dir"
if [ "$os" = windows ]; then
  # A zip can't hold the Source link (tar on Windows unpacks it as a copy
  # of the folder). Leave what Git leaves on Windows, a
  # small file, and Acid OS treats Source as v3/apps (std_impl.rs).
  rm -rf "$dir/v3/fsroot/Source"
  printf '../apps' > "$dir/v3/fsroot/Source"
fi

mkdir -p "$out"
out=$(cd "$out" && pwd)
if [ "$os" = linux ]; then
  tar -czf "$out/$name.tar.gz" -C "$stage" "$name"
  echo "$out/$name.tar.gz"
else
  (cd "$stage" && 7z a -tzip -bso0 -bsp0 "$out/$name.zip" "$name")
  echo "$out/$name.zip"
fi
