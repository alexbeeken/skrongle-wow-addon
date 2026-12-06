#!/usr/bin/env bash
# Checks an addon zip built from this repository.
#
#   .github/check-zip.sh <zip> [expected-version]
#
# Run from the repository root. Passes only when:
#   - every path is inside the single root folder Skrongle/
#   - the zip holds exactly the files git tracks, minus dotfiles and the
#     "ignore" entries of .pkgmeta (README.md and docs/)
#   - no dotfiles, scripts or executables are inside
#   - there is one TOC, Skrongle/Skrongle.toc, with one Interface line (16001),
#     a substituted version, and every file it lists is in the zip
#   - with [expected-version]: the TOC version is exactly that text
set -u

zip=${1:-}
expected_version=${2:-}
if [ -z "$zip" ] || [ ! -f "$zip" ]; then
	echo "usage: .github/check-zip.sh <zip> [expected-version]" >&2
	echo "error: zip not found: '$zip'" >&2
	exit 2
fi

fails=0
fail() { echo "FAIL: $*" >&2; fails=$((fails + 1)); }

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

if ! unzip -Z1 "$zip" > "$work/all.txt"; then
	echo "error: cannot list $zip" >&2
	exit 2
fi
grep -v '/$' "$work/all.txt" | LC_ALL=C sort > "$work/files.txt"
[ -s "$work/files.txt" ] || fail "the zip is empty"

bad=$(grep -v '^Skrongle/' "$work/all.txt")
[ -z "$bad" ] || fail "paths outside Skrongle/:"$'\n'"$bad"
bad=$(grep -E '(^|/)\.[^/]' "$work/all.txt")
[ -z "$bad" ] || fail "dotfiles in the zip:"$'\n'"$bad"
bad=$(grep -iE '\.(exe|bat|cmd|com|sh|command|ps1|dll|so|dylib|msi|scr|jar|app|js|json|py|rb|pl)$' "$work/files.txt")
[ -z "$bad" ] || fail "scripts or executables in the zip:"$'\n'"$bad"

git ls-files | grep -v -E '^(\.|README\.md$|docs/)' | sed 's#^#Skrongle/#' | LC_ALL=C sort -u > "$work/expected.txt"
extra=$(LC_ALL=C comm -23 "$work/files.txt" "$work/expected.txt")
missing=$(LC_ALL=C comm -13 "$work/files.txt" "$work/expected.txt")
[ -z "$extra" ] || fail "files in the zip that should not be there (add the source to 'ignore' in .pkgmeta):"$'\n'"$extra"
[ -z "$missing" ] || fail "addon files missing from the zip:"$'\n'"$missing"

tocs=$(grep -E '\.toc$' "$work/files.txt")
[ "$tocs" = "Skrongle/Skrongle.toc" ] || fail "expected exactly one TOC, Skrongle/Skrongle.toc, found:"$'\n'"$tocs"

version=
if unzip -p "$zip" Skrongle/Skrongle.toc 2>/dev/null | tr -d '\r' > "$work/toc.txt" && [ -s "$work/toc.txt" ]; then
	interface=$(grep -E '^## *Interface' "$work/toc.txt")
	[ "$interface" = "## Interface: 16001" ] || fail "expected the single line '## Interface: 16001', found:"$'\n'"$interface"

	version=$(sed -n 's/^## *Version: *//p' "$work/toc.txt")
	case "$version" in
		"") fail "the TOC has no '## Version:' line" ;;
		*@*) fail "the TOC version was not substituted: '$version'" ;;
	esac
	if [ -n "$expected_version" ] && [ "$version" != "$expected_version" ]; then
		fail "the TOC version is '$version', expected '$expected_version'"
	fi

	grep -v -E '^(#|[[:space:]]*$)' "$work/toc.txt" | while IFS= read -r line; do
		path="Skrongle/${line//\\//}"
		grep -qxF "$path" "$work/files.txt" || echo "$path"
	done > "$work/toc-missing.txt"
	if [ -s "$work/toc-missing.txt" ]; then
		fail "files listed in the TOC but not in the zip:"$'\n'"$(cat "$work/toc-missing.txt")"
	fi
else
	fail "cannot read Skrongle/Skrongle.toc from the zip"
fi

if [ "$fails" -gt 0 ]; then
	echo "$zip: $fails check(s) failed" >&2
	exit 1
fi
echo "$zip: ok ($(wc -l < "$work/files.txt" | tr -d ' ') files, version '${version:-?}')"
