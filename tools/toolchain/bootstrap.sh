#!/bin/sh
# Bootstraps the whole Grit toolchain without any editor-side source logic.
#
#   bootstrap.sh <toolchain-dir> [progress-file]
#
# Downloads the patch stack and Godot source, obtains a Git (static build on
# Linux when the host has none), applies every patch layer, then delegates to
# the patched tree's tools/toolchain/download_toolchain.sh for compilers/SDKs.
set -e

dest=${1:-${HOME:-/tmp}/patch_stack_toolchain}
prog=${2:-}
case "$dest" in /*) ;; *) dest="$PWD/$dest" ;; esac

STACK_URL="https://github.com/2maac/godot-performance-patches/archive/refs/heads/4.8-stable.tar.gz"
GIT_STATIC_URL="https://github.com/darkvertex/static-git/releases/download/2.56.1/git-binaries.linux-64bit.tar.gz"
GIT_STATIC_SHA="1a555cd392db065bd1c02eeb2449d2dbadcbe3e7aac75cf16cda86518099b5f3"

fail() {
	printf 'GRIT_ERROR %s\n' "$1"
	[ -n "$prog" ] && printf 'GRIT_ERROR %s\n' "$1" >> "$prog"
	exit 1
}

progress() {
	printf 'GRIT_PROGRESS %s %s\n' "$1" "$2"
	if [ -n "$prog" ]; then
		printf 'GRIT_PROGRESS %s %s\n' "$1" "$2" >> "$prog"
	fi
}

sha256() {
	if command -v sha256sum >/dev/null 2>&1; then
		sha256sum "$1" | cut -d' ' -f1
	elif command -v shasum >/dev/null 2>&1; then
		shasum -a 256 "$1" | cut -d' ' -f1
	else
		return 1
	fi
}

fetch() {
	curl -sSfL --retry 3 -o "$2" "$1" || fail "could not download $1"
}

mkdir -p "$dest"

# A previous attempt may have prepared the engine source; its downloader is then
# the entry point (it skips the engine copy and refreshes the tools).
if [ -f "$dest/engine/source/tools/toolchain/download_toolchain.sh" ]; then
	exec /bin/sh "$dest/engine/source/tools/toolchain/download_toolchain.sh" "$dest" "$prog"
fi

work="$dest/.bootstrap-work"
rm -rf "$work"
mkdir -p "$work"
trap 'rm -rf "$work"' EXIT

progress 2 "Downloading the patch stack"
fetch "$STACK_URL" "$work/stack.tar.gz"
mkdir "$work/stack"
tar -xzf "$work/stack.tar.gz" -C "$work/stack" --strip-components=1 || fail "could not unpack the patch stack"
pin=$(sed -n 's/^godot_commit *= *"\(.*\)"/\1/p' "$work/stack/patches/upstream.lock")
[ -n "$pin" ] || fail "the patch stack has no godot_commit in upstream.lock"

progress 6 "Downloading the engine source"
fetch "https://github.com/godotengine/godot/archive/${pin}.tar.gz" "$work/godot.tar.gz"
mkdir "$work/godot"
tar -xzf "$work/godot.tar.gz" -C "$work/godot" --strip-components=1 || fail "could not unpack the Godot source"

if git --version >/dev/null 2>&1; then
	git_bin=git
else
	case "$(uname -s):$(uname -m)" in
		Linux:x86_64|Linux:amd64)
			progress 9 "Downloading a portable Git"
			fetch "$GIT_STATIC_URL" "$work/git.tar.gz"
			got=$(sha256 "$work/git.tar.gz") || fail "no sha256 tool"
			[ "$got" = "$GIT_STATIC_SHA" ] || fail "portable Git checksum mismatch"
			mkdir "$work/git"
			tar -xzf "$work/git.tar.gz" -C "$work/git" || fail "could not unpack the portable Git"
			git_bin="$work/git/git"
			chmod +x "$git_bin" 2>/dev/null || true
			"$git_bin" --version >/dev/null 2>&1 || fail "the portable Git could not run"
			;;
		*)
			fail "git is required to apply the patch stack; install Git and retry"
			;;
	esac
fi

progress 12 "Applying the patch stack"
for p in "$work"/stack/patches/*/*.patch; do
	"$git_bin" -C "$work/godot" apply --whitespace=nowarn "$p" || fail "applying ${p##*/} failed"
done

if [ "${BOOTSTRAP_ENGINE_ONLY:-0}" = "1" ]; then
	rm -rf "$dest/engine"
	mkdir -p "$dest/engine"
	mv "$work/godot" "$dest/engine/source"
	progress 100 "engine source ready"
	printf 'GRIT_DONE %s\n' "$dest"
	if [ -n "$prog" ]; then
		printf 'GRIT_DONE %s\n' "$dest" >> "$prog"
	fi
	exit 0
fi

# Let the patched tree's downloader copy the engine source and install the
# compilers/SDKs. Remove a stale engine tree so the freshly patched one is used.
rm -rf "$dest/engine"
/bin/sh "$work/godot/tools/toolchain/download_toolchain.sh" "$dest" "$prog"
