#!/usr/bin/env bash
# Regenerate the patch series from a working tree that already contains our
# changes on top of the pinned Godot commit.
#
#   tools/make-patches.sh <godot-source-dir>
#
# Each patch is one directory under ./patches/. The split into layers comes from
# the per-layer path lists (`patches/<NNNN-name>/<NNNN-name>.layer`), and each
# regenerated diff is written next to its layer file:
#
#   patches/<NNNN-name>/
#       <NNNN-name>.patch   <- regenerated (this script)
#       <NNNN-name>.layer   <- path list, hand-maintained
#       README.md           <- hand-maintained documentation
#
# Folders are processed in name order (0001 ... 0099).
set -euo pipefail
ROOT=$(cd "$(dirname "$0")/.." && pwd)
SRC=${1:?usage: $0 <godot-source-dir>}
PATCH_DIR="$ROOT/patches"
# The editor's Download Build Tools applies this bundle with plain `git apply`
# on a non-git source tree. That only works if every path is owned by exactly
# one layer; overlapping layers re-apply the same hunk and fail.
dups=$(cat "$PATCH_DIR"/*/*.layer | awk 'NF' | sort | uniq -d)
if [ -n "$dups" ]; then
	echo "error: paths listed in more than one layer (the bootstrap cannot apply them):" >&2
	printf '%s\n' "$dups" >&2
	exit 4
fi
PINNED=$(sed -n 's/^godot_commit *= *"\(.*\)"/\1/p' "$ROOT/patches/upstream.lock")
mkdir -p "$PATCH_DIR"
# Accept linked worktrees too (their .git is a file, not a directory).
git -C "$SRC" rev-parse --git-dir >/dev/null 2>&1 || { echo "$SRC is not a git checkout" >&2; exit 2; }

for list in "$PATCH_DIR"/*/*.layer; do
	name=$(basename "$list" .layer)
	dir=$(dirname "$list")
	paths=()
	while IFS= read -r p; do
		if [ -n "$p" ]; then paths+=("$p"); fi
	done < "$list"
	# New (untracked) files would be silently skipped by `git diff <commit>`, so
	# mark them intent-to-add first: that makes the diff carry their full
	# contents as additions. `-f` also covers a new file whose name matches a
	# .gitignore rule (`*.gen.*` used to swallow generated headers). The
	# intent-to-add entries live only in the source tree's index and do not
	# modify the working tree.
	while IFS= read -r newfile; do
		if [ -n "$newfile" ]; then
			git -C "$SRC" add -N -f -- "$newfile" || {
				echo "failed to mark new file as intent-to-add: $newfile" >&2
				exit 3
			}
		fi
	done < <(git -C "$SRC" ls-files --others -- "${paths[@]}" 2>/dev/null || true)
	# Fix the abbreviation length: git otherwise scales the abbreviated blob
	# hashes in `index` lines with the repository's object count, so the same tree
	# regenerated in a smaller repo (fresh clone, slim history-free repo) would not
	# reproduce the committed patches byte-for-byte.
	git -C "$SRC" diff --binary --abbrev=11 "$PINNED" -- "${paths[@]}" > "$dir/$name.patch" 2>/dev/null || \
		git -C "$SRC" diff --binary --abbrev=11 HEAD -- "${paths[@]}" > "$dir/$name.patch"
	echo "$name.patch $(wc -c < "$dir/$name.patch") bytes"
done
