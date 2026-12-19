#!/usr/bin/env bash
# ==============================================================================
#  One version for all three builds, taken from the git tag.
#
#    scripts/version.sh print    the display version, e.g. 3.0.0
#    scripts/version.sh stamp    write it into the four places it lives
#    scripts/version.sh check    fail unless those four already agree
#
#  The tag is the source of truth: an exact tag v3.0.0 gives 3.0.0. A commit
#  with no tag gets 0.0.0-dev.<commit count>, which cannot be mistaken for a
#  release, and the numeric form used by Windows file versions and by
#  CFBundleVersion becomes 0.0.0.<commit count>.
#
#  CLIPTYPE_VERSION overrides the tag, for testing the stamp with a version
#  that does not exist yet: CLIPTYPE_VERSION=9.9.9 scripts/version.sh stamp
# ==============================================================================

set -uo pipefail

ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
AHK="$ROOT/src/windows/ClipType.ahk"
PLIST="$ROOT/src/mac/Info.plist"
SWIFT="$ROOT/src/mac/main.swift"
LINUX="$ROOT/src/linux/cliptype.sh"

die() { printf 'version: %s\n' "$*" >&2; exit 1; }

tag_version() {
    if [ -n "${CLIPTYPE_VERSION:-}" ]; then
        printf '%s' "$CLIPTYPE_VERSION"
        return 0
    fi
    local tag
    tag="$(git -C "$ROOT" describe --tags --exact-match --match 'v[0-9]*' 2>/dev/null || true)"
    [ -n "$tag" ] || return 1
    printf '%s' "${tag#v}"
}

commit_count() {
    local count
    count="$(git -C "$ROOT" rev-list --count HEAD 2>/dev/null || true)"
    printf '%s' "${count:-0}"
}

display_version() {
    local version
    if version="$(tag_version)"; then
        printf '%s' "$version"
        return 0
    fi
    printf '0.0.0-dev.%s' "$(commit_count)"
}

# Four numeric parts: Windows file versions and CFBundleVersion both want that.
numeric_version() {
    local display base count
    display="$(display_version)"
    count="$(commit_count)"
    case "$display" in
        *[!0-9.]*)
            # Not a plain release number: keep its leading numbers and put the
            # commit count in the last field, so builds stay ordered.
            base="${display%%-*}"
            case "$base" in
                ''|*[!0-9.]*) base="0.0.0" ;;
            esac
            ;;
        *) base="$display" ;;
    esac
    local a b c d fourth
    IFS=. read -r a b c d <<< "$base"
    case "$display" in
        # A release tag keeps its own fourth field; anything else (a dev build,
        # a release candidate) carries the commit count there so builds stay
        # ordered and none of them can look like the release.
        *[!0-9.]*) fourth="${d:-$count}" ;;
        *) fourth="${d:-0}" ;;
    esac
    printf '%s.%s.%s.%s' "${a:-0}" "${b:-0}" "${c:-0}" "$fourth"
}

# CFBundleShortVersionString allows at most three numeric components.
short_version() {
    local a b c rest
    IFS=. read -r a b c rest <<< "$(numeric_version)"
    printf '%s.%s.%s' "${a:-0}" "${b:-0}" "${c:-0}"
}

# Rewrite one file in place, portably: sed -i is not the same on GNU and BSD.
rewrite() {
    local file="$1"; shift
    local tmp
    tmp="$(mktemp)" || die "cannot create a temporary file"
    sed "$@" "$file" > "$tmp" || { rm -f "$tmp"; die "sed failed on $file"; }
    cat "$tmp" > "$file" || { rm -f "$tmp"; die "cannot write $file"; }
    rm -f "$tmp"
}

stamp() {
    local display numeric short
    display="$(display_version)"
    numeric="$(numeric_version)"
    short="$(short_version)"

    [ -f "$AHK" ] || die "missing $AHK"
    [ -f "$PLIST" ] || die "missing $PLIST"
    [ -f "$SWIFT" ] || die "missing $SWIFT"
    [ -f "$LINUX" ] || die "missing $LINUX"

    # The AutoHotkey file is CRLF, so no pattern may end in .*: that would eat
    # the carriage return and leave the file with mixed line endings.
    rewrite "$AHK" \
        -e "s|^;@Ahk2Exe-SetVersion [0-9.]*|;@Ahk2Exe-SetVersion $numeric|" \
        -e "s|^;  Version [0-9A-Za-z.+-]*|;  Version $display|" \
        -e "s|^Global Version := \"[^\"]*\"|Global Version := \"$display\"|"

    rewrite "$PLIST" \
        -e "/<key>CFBundleShortVersionString<\/key>/{n;s|<string>[^<]*</string>|<string>$short</string>|;}" \
        -e "/<key>CFBundleVersion<\/key>/{n;s|<string>[^<]*</string>|<string>$numeric</string>|;}"

    rewrite "$SWIFT" \
        -e "s|^//  Version: .*|//  Version: $display|" \
        -e "s|^let ClipTypeVersion = \".*\"|let ClipTypeVersion = \"$display\"|"

    rewrite "$LINUX" \
        -e "s|^#  Version: .*|#  Version: $display|" \
        -e "s|^VERSION=\"[^\"]*\"|VERSION=\"$display\"|"

    printf 'stamped %s (%s)\n' "$display" "$numeric"
}

check() {
    local display numeric short ok=0
    display="$(display_version)"
    numeric="$(numeric_version)"
    short="$(short_version)"

    # The AutoHotkey file is CRLF, and grep counts the carriage return as part
    # of the line, so strip it before matching.
    local ahk_text
    ahk_text="$(tr -d '\r' < "$AHK")"
    grep -q "^;@Ahk2Exe-SetVersion $numeric$" <<< "$ahk_text" || { printf 'windows: SetVersion is not %s\n' "$numeric" >&2; ok=1; }
    grep -q "^Global Version := \"$display\"$" <<< "$ahk_text" || { printf 'windows: Version is not %s\n' "$display" >&2; ok=1; }
    grep -q "<string>$short</string>" "$PLIST" || { printf 'macos: CFBundleShortVersionString is not %s\n' "$short" >&2; ok=1; }
    grep -q "<string>$numeric</string>" "$PLIST" || { printf 'macos: CFBundleVersion is not %s\n' "$numeric" >&2; ok=1; }
    grep -q "^let ClipTypeVersion = \"$display\"$" "$SWIFT" || { printf 'macos: ClipTypeVersion is not %s\n' "$display" >&2; ok=1; }
    grep -q "^VERSION=\"$display\"$" "$LINUX" || { printf 'linux: VERSION is not %s\n' "$display" >&2; ok=1; }

    [ "$ok" -eq 0 ] || die "the stamped version does not match $display"
    printf 'all four agree on %s (%s, %s)\n' "$display" "$numeric" "$short"
}

case "${1:-print}" in
    print) display_version; printf '\n' ;;
    numeric) numeric_version; printf '\n' ;;
    short) short_version; printf '\n' ;;
    stamp) stamp ;;
    check) check ;;
    *) die "unknown command: ${1:-} (print, numeric, short, stamp, check)" ;;
esac
