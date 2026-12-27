#!/usr/bin/env bash
# ==============================================================================
#  Types clipboard text one key at a time, with human-like pauses, so it lands in fields that block paste and in editors where real keystrokes matter.
#  (Linux)
#  Version: 0.0.0-dev
#  Author: Ahmed Samy El-khouly
#  Copyright (c) 2026 Ahmed Samy El-khouly
#  License: GPL-3.0
#
#  Backends (chosen automatically, override with --backend):
#    xdotool  X11. Types any Unicode character.
#    wtype    Wayland on wlroots compositors (sway, Hyprland, river...).
#             Types any Unicode character through the virtual-keyboard protocol.
#    dotool   Wayland on GNOME/KDE through /dev/uinput. Looks like a real
#             keyboard to the system, so it works in every app. It can only
#             send keys your active keyboard layout can produce.
#
#  On Wayland no ordinary program can register a global hotkey. Bind this
#  script to a key in your desktop's own keyboard settings (see --help).
# ==============================================================================

set -uo pipefail

VERSION="0.0.0-dev"
PROG="${0##*/}"

# --- Defaults (config file overrides these, flags override the config) --------
DELAY=50
MAX_DELAY=150
RANDOM_DELAY=0
SMART_PUNCT=0
SECURE_WIPE=0
BACKEND_REQUEST="auto"
QUIET=0
CHECK_ONLY=0

CONFIG_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/cliptype"
CONFIG_FILE="$CONFIG_DIR/config"

msg()  { printf '%s\n' "$*"; }
err()  { printf '%s\n' "$*" >&2; }
note() { [ "$QUIET" -eq 1 ] || printf '%s\n' "$*" >&2; }

usage() {
    cat <<EOF
ClipType $VERSION - Types clipboard text one key at a time, with human-like pauses, so it lands in fields that block paste and in editors where real keystrokes matter.

Usage: $PROG [options]

Options:
  -d, --delay <ms>       Base delay between keystrokes (default: 50)
  -r, --random <ms>      Randomised timing, up to <ms> (default: 150)
  -s, --smart            Longer pauses after . , ? ! :
  -w, --wipe             Clear the clipboard after typing
  -b, --backend <name>   auto, dotool, wtype or xdotool
      --check            Report what ClipType would do, type nothing
      --settings         Edit settings in a dialog (zenity/kdialog/yad)
  -q, --quiet            Do not print progress notes
  -h, --help             Show this help
  -v, --version          Show version

Config file: $CONFIG_FILE
Keys: delay, max_delay, random, smart, wipe, backend

Global hotkey on Wayland:
  Wayland does not let an ordinary program grab a global hotkey. Add a custom
  keyboard shortcut in your desktop that runs:

      $PROG -d 50

  GNOME: Settings > Keyboard > Custom Shortcuts
  KDE:   System Settings > Shortcuts > Add Command
  sway:  bindsym \$mod+shift+v exec $PROG

Which characters can be typed:
  xdotool and wtype type any Unicode character. dotool sends the keys your
  active keyboard layout can produce, so Arabic text needs the Arabic layout
  active (or use --backend wtype on wlroots).
EOF
}

# --- Config file --------------------------------------------------------------
load_config() {
    [ -f "$CONFIG_FILE" ] || return 0
    local key value
    while IFS='=' read -r key value; do
        key="${key%%[[:space:]]*}"
        value="${value%%#*}"
        value="${value#"${value%%[![:space:]]*}"}"
        value="${value%"${value##*[![:space:]]}"}"
        case "$key" in
            delay)     [[ "$value" =~ ^[0-9]+$ ]] && DELAY="$value" ;;
            max_delay) [[ "$value" =~ ^[0-9]+$ ]] && MAX_DELAY="$value" ;;
            random)    [[ "$value" =~ ^[01]$ ]] && RANDOM_DELAY="$value" ;;
            smart)     [[ "$value" =~ ^[01]$ ]] && SMART_PUNCT="$value" ;;
            wipe)      [[ "$value" =~ ^[01]$ ]] && SECURE_WIPE="$value" ;;
            backend)   [[ "$value" =~ ^(auto|dotool|wtype|xdotool)$ ]] && BACKEND_REQUEST="$value" ;;
        esac
    done < "$CONFIG_FILE"
}

save_config() {
    mkdir -p "$CONFIG_DIR" || return 1
    cat > "$CONFIG_FILE" <<EOF
# ClipType settings. Command line flags override these.
delay=$DELAY
max_delay=$MAX_DELAY
random=$RANDOM_DELAY
smart=$SMART_PUNCT
wipe=$SECURE_WIPE
backend=$BACKEND_REQUEST
EOF
}

# --- Locale -------------------------------------------------------------------
# Character-by-character work needs a UTF-8 locale; otherwise multibyte
# characters are split into bytes and every non-ASCII character is mangled.
setup_locale() {
    local candidate
    case "${LC_ALL:-${LC_CTYPE:-${LANG:-}}}" in
        *UTF-8*|*utf8*|*UTF8*|*utf-8*) return 0 ;;
    esac
    for candidate in C.UTF-8 C.utf8 en_US.UTF-8; do
        if LC_ALL="$candidate" locale charmap 2>/dev/null | grep -qi 'utf-8'; then
            export LC_ALL="$candidate"
            return 0
        fi
    done
    return 1
}

# --- Backend probing ----------------------------------------------------------
# A dependency check must prove the backend works, not just that a binary
# exists. Each probe sends one harmless no-op and explains its failure.
have() { command -v "$1" >/dev/null 2>&1; }

probe_xdotool() {
    have xdotool || { echo "xdotool is not installed"; return 1; }
    [ -n "${DISPLAY:-}" ] || { echo "DISPLAY is not set (no X11 session)"; return 1; }
    xdotool key --clearmodifiers Shift_L >/dev/null 2>&1 && return 0
    echo "xdotool cannot reach the X server (DISPLAY=$DISPLAY)"
    return 1
}

probe_wtype() {
    have wtype || { echo "wtype is not installed"; return 1; }
    [ -n "${WAYLAND_DISPLAY:-}" ] || { echo "WAYLAND_DISPLAY is not set"; return 1; }
    # Press and release Ctrl: no text, no side effect.
    wtype -M ctrl -m ctrl >/dev/null 2>&1 && return 0
    echo "the compositor does not implement the virtual-keyboard protocol (GNOME and KDE do not)"
    return 1
}

probe_dotool() {
    have dotool || { echo "dotool is not installed"; return 1; }
    # An empty action stream makes dotool register its virtual devices and exit,
    # so this tests the thing that actually has to work.
    printf '' | dotool >/dev/null 2>&1 && return 0
    if have sg && printf '' | sg input -c dotool >/dev/null 2>&1; then
        return 0
    fi
    # It failed: say why in terms the user can act on.
    if [ ! -e /dev/uinput ]; then
        echo "/dev/uinput does not exist (the uinput module is not loaded)"
    elif [ ! -w /dev/uinput ]; then
        if [ "${CLIPTYPE_INSTALL_METHOD:-}" = nix ]; then
            echo "no write access to /dev/uinput"
        else
            echo "no write access to /dev/uinput (run: sudo ./setup.sh)"
        fi
    else
        echo "dotool could not create its virtual keyboard"
    fi
    return 1
}

probe_backend() {
    case "$1" in
        xdotool) probe_xdotool ;;
        wtype)   probe_wtype ;;
        dotool)  probe_dotool ;;
        *) echo "unknown backend"; return 1 ;;
    esac
}

session_kind() {
    if [ "${XDG_SESSION_TYPE:-}" = "wayland" ] || [ -n "${WAYLAND_DISPLAY:-}" ]; then
        echo wayland
    elif [ -n "${DISPLAY:-}" ]; then
        echo x11
    elif [ -n "${XDG_SESSION_TYPE:-}" ]; then
        echo "${XDG_SESSION_TYPE}"
    else
        echo unknown
    fi
}

# On Wayland wtype comes first: where it works it types any character, which
# matters more than dotool's wider compositor support.
choose_backend() {
    local wanted="$1" candidate
    local -a order
    case "$(session_kind)" in
        x11)     order=(xdotool) ;;
        wayland) order=(wtype dotool) ;;
        *)       order=(xdotool wtype dotool) ;;
    esac
    [ "$wanted" != "auto" ] && order=("$wanted")

    for candidate in "${order[@]}"; do
        probe_backend "$candidate" >/dev/null 2>&1 && { echo "$candidate"; return 0; }
    done

    err "ClipType: no working backend for this session ($(session_kind))."
    for candidate in "${order[@]}"; do
        err "  $candidate: $(probe_backend "$candidate" 2>&1)"
    done
    err ""
    err "What to do:"
    case "$(session_kind)" in
        wayland)
            if [ "${CLIPTYPE_INSTALL_METHOD:-}" = nix ]; then
                err "  * NixOS: set hardware.uinput.enable = true, add your user to the uinput group,"
                err "    apply the configuration and log out and back in."
                err "  * Other Linux distributions: configure write access to /dev/uinput."
                err "    See https://github.com/ahmedthebest31/ClipType#gnome-and-kde-on-wayland"
            else
                err "  * GNOME or KDE: install dotool, then run the ClipType setup script once"
                err "    so this user may write to /dev/uinput:   sudo ./setup.sh"
                err "  * sway, Hyprland, river: install wtype and wl-clipboard."
            fi
            ;;
        x11)
            err "  * Install xdotool and xclip."
            ;;
        *)
            err "  * Start ClipType from inside a desktop session."
            ;;
    esac
    return 1
}

# --- Clipboard ----------------------------------------------------------------
# The clipboard goes to a private temporary file: command substitution strips
# trailing newlines, and clipboard text often ends with one.
CLIP_FILE=""
cleanup() {
    if [ -n "$CLIP_FILE" ] && [ -f "$CLIP_FILE" ]; then
        if [ "$SECURE_WIPE" -eq 1 ]; then
            local size
            size=$(wc -c < "$CLIP_FILE" 2>/dev/null || echo 0)
            dd if=/dev/zero of="$CLIP_FILE" bs=1024 count=$(( size / 1024 + 1 )) conv=notrunc status=none 2>/dev/null
        fi
        rm -f "$CLIP_FILE"
    fi
    return 0
}
trap cleanup EXIT
trap 'err ""; err "[!] Interrupted."; exit 130' INT TERM

read_clipboard() {
    local kind
    kind="$(session_kind)"
    CLIP_FILE=$(mktemp "${TMPDIR:-/tmp}/cliptype.XXXXXX") || return 1
    chmod 600 "$CLIP_FILE"

    if [ "$kind" = "wayland" ]; then
        have wl-paste || { err "ClipType: wl-clipboard is not installed (needed to read the clipboard on Wayland)."; return 1; }
        wl-paste --no-newline --type text > "$CLIP_FILE" 2>/dev/null || : > "$CLIP_FILE"
    else
        have xclip || { err "ClipType: xclip is not installed (needed to read the clipboard on X11)."; return 1; }
        timeout 5 xclip -selection clipboard -o > "$CLIP_FILE" 2>/dev/null || : > "$CLIP_FILE"
    fi
    return 0
}

normalize_crlf() {
    # A Windows clipboard holds CRLF; a stray CR would type as an extra Return.
    local tmp
    tmp=$(mktemp "${TMPDIR:-/tmp}/cliptype.XXXXXX") || return 1
    chmod 600 "$tmp"
    tr -d '\r' < "$CLIP_FILE" > "$tmp" && mv "$tmp" "$CLIP_FILE"
}

char_count() { LC_ALL=C.UTF-8 wc -m < "$CLIP_FILE" | tr -d ' '; }
# Any byte above 0x7F means the text has characters outside plain ASCII.
has_non_ascii() {
    local count
    count=$(LC_ALL=C tr -d '\000-\177' < "$CLIP_FILE" 2>/dev/null | head -c 1 | wc -c)
    [ "${count:-0}" -gt 0 ]
}

# --- dotool character support -------------------------------------------------
# dotool synthesises keycodes from the active layout, so a character the layout
# cannot produce is dropped. --list-x-keys prints the reachable keysyms, and
# every Unicode character has the keysym name U+XXXX.
dotool_missing_chars() {
    local list char cp name
    list=$(dotool --list-x-keys 2>/dev/null) || return 2
    [ -n "$list" ] || return 2
    while IFS= read -rN1 char; do
        case "$char" in
            ''|$'\n'|$'\t'|' ') continue ;;
        esac
        cp=$(LC_ALL=C.UTF-8 printf '%d' "'$char" 2>/dev/null) || continue
        [ -n "$cp" ] || continue
        [ "$cp" -lt 128 ] && continue
        name=$(printf 'U%04X' "$cp")
        grep -qix -- "$name" <<< "$list" || printf '%s ' "$char"
    done < "$CLIP_FILE"
}

# --- Typing engine ------------------------------------------------------------
# The text is sent in chunks. One chunk goes out in one backend call with the
# base delay between its characters; between chunks the script waits, and that
# is where random and smart-punctuation pauses happen.
#
# Boundaries: newline, tab, space (dotool only), after punctuation in smart
# mode, and every 1-6 characters in random mode.

emit_text() {
    local text="$1" backend="$2"
    case "$backend" in
        dotool)   printf 'type %s\n' "$text" ;;
        wtype)    wtype -d "$DELAY" -- "$text" >/dev/null 2>&1 || return 1 ;;
        # xdotool sleeps half of --delay between keystrokes, whatever it is
        # given: measured with xdotool 3.20160805.1, --delay 500 produced a
        # character every 250 ms, and 2000 produced one every 1000 ms. Passing
        # the doubled value is what makes the pace the user set the pace they
        # get. Typing a block is unchanged; only the interval between
        # characters moves.
        xdotool)  printf '%s' "$text" | xdotool type --clearmodifiers --delay "$(( DELAY * 2 ))" --file - >/dev/null 2>&1 || return 1 ;;
    esac
}

keyname() {
    case "$1" in
        enter) echo Return ;;
        tab)   echo Tab ;;
        space) echo space ;;
    esac
}

emit_key() {
    local key="$1" backend="$2"
    case "$backend" in
        dotool)  printf 'key %s\n' "$key" ;;
        wtype)   wtype -k "$(keyname "$key")" >/dev/null 2>&1 || return 1 ;;
        xdotool) xdotool key --clearmodifiers "$(keyname "$key")" >/dev/null 2>&1 || return 1 ;;
    esac
}

random_between() {
    local min="$1" max="$2"
    [ "$max" -le "$min" ] && { printf '%s' "$min"; return; }
    printf '%s' $(( min + (RANDOM * 32768 + RANDOM) % (max - min + 1) ))
}

sleep_ms() {
    local ms="$1"
    [ "$ms" -le 0 ] && return 0
    if have perl; then
        perl -e "select(undef,undef,undef,$ms/1000)" 2>/dev/null && return 0
    fi
    sleep "$(printf '%d.%03d' $(( ms / 1000 )) $(( ms % 1000 )))" 2>/dev/null || sleep "$(( ms / 1000 ))"
}

# Walk the clipboard character by character (read -N1 returns newlines too,
# unlike read -n1) and send it through the backend.
#
# Every pause below happens here, in the process feeding the backend, so the
# same timing applies whichever backend is in use. For dotool that process is
# the generator on the pipe: dotool blocks reading stdin while the generator
# sleeps, which is the pattern dotool's own man page shows.
#   $1 backend
type_all() {
    local backend="$1"
    local char run="" limit pause

    while IFS= read -rN1 char; do
        case "$char" in
            $'\n'|$'\t'|' ')
                if [ "$char" = ' ' ] && [ "$backend" != dotool ]; then
                    run+="$char"
                    continue
                fi
                [ -n "$run" ] && { emit_text "$run" "$backend" || return 1; run=""; }
                case "$char" in
                    $'\n') emit_key enter "$backend" || return 1 ;;
                    $'\t') emit_key tab "$backend" || return 1 ;;
                    *)     emit_key space "$backend" || return 1 ;;
                esac
                pause=$DELAY
                [ "$RANDOM_DELAY" -eq 1 ] && pause=$(random_between "$DELAY" "$MAX_DELAY")
                sleep_ms "$pause"
                continue
                ;;
        esac

        run+="$char"

        if [ "$SMART_PUNCT" -eq 1 ]; then
            case "$char" in
                .|,|'?'|'!'|:)
                    emit_text "$run" "$backend" || return 1
                    run=""
                    sleep_ms 400
                    continue
                    ;;
            esac
        fi

        if [ "$RANDOM_DELAY" -eq 1 ]; then
            limit=$(random_between 1 6)
            if [ "${#run}" -ge "$limit" ]; then
                emit_text "$run" "$backend" || return 1
                run=""
                sleep_ms "$(random_between "$DELAY" "$MAX_DELAY")"
            fi
        fi
    done < "$CLIP_FILE"

    [ -n "$run" ] && { emit_text "$run" "$backend" || return 1; }
    return 0
}

type_dotool() {
    # One dotool process for the whole run: the generator sleeps between
    # actions, so timing is exact and nothing is forked per character.
    local status
    { printf 'typedelay %s\n' "$DELAY"; type_all dotool; } | dotool >/dev/null 2>&1
    status=${PIPESTATUS[1]}
    return "$status"
}

type_with_backend() {
    case "$1" in
        dotool)  type_dotool ;;
        wtype)   type_all wtype ;;
        xdotool) type_all xdotool ;;
        *)       return 1 ;;
    esac
}

# --- Settings dialog ----------------------------------------------------------
# Optional convenience only: the config file and the flags stay the truth.
settings_dialog() {
    local out
    if have zenity; then
        out=$(zenity --forms --title="ClipType settings" --text="Typing settings" \
            --add-entry="Base delay (ms)" --add-entry="Random max delay (ms)" \
            --add-combo="Randomised timing" --combo-values="off|on" \
            --add-combo="Smart punctuation pauses" --combo-values="off|on" \
            --add-combo="Clear clipboard after typing" --combo-values="off|on" \
            --separator=$'\x1f' 2>/dev/null) || return 1
        IFS=$'\x1f' read -r DELAY MAX_DELAY r s w <<< "$out"
        [[ "$r" = on ]] && RANDOM_DELAY=1 || RANDOM_DELAY=0
        [[ "$s" = on ]] && SMART_PUNCT=1 || SMART_PUNCT=0
        [[ "$w" = on ]] && SECURE_WIPE=1 || SECURE_WIPE=0
        [[ "$DELAY" =~ ^[0-9]+$ ]] || DELAY=50
        [[ "$MAX_DELAY" =~ ^[0-9]+$ ]] || MAX_DELAY=150
        save_config && msg "Settings saved to $CONFIG_FILE"
        return 0
    fi
    if have kdialog; then
        out=$(kdialog --title "ClipType settings" \
            --inputbox "Base delay in milliseconds (current $DELAY):" "$DELAY" 2>/dev/null) || return 1
        [[ "$out" =~ ^[0-9]+$ ]] && DELAY="$out"
        out=$(kdialog --title "ClipType settings" \
            --inputbox "Random max delay in milliseconds (current $MAX_DELAY):" "$MAX_DELAY" 2>/dev/null) || return 1
        [[ "$out" =~ ^[0-9]+$ ]] && MAX_DELAY="$out"
        if kdialog --title "ClipType settings" --yesno "Randomised timing?" 2>/dev/null; then
            RANDOM_DELAY=1
        else
            RANDOM_DELAY=0
        fi
        if kdialog --title "ClipType settings" --yesno "Clear the clipboard after typing?" 2>/dev/null; then
            SECURE_WIPE=1
        else
            SECURE_WIPE=0
        fi
        save_config && msg "Settings saved to $CONFIG_FILE"
        return 0
    fi
    err "No dialog tool found (zenity, kdialog or yad). Edit $CONFIG_FILE directly:"
    err "  delay=50   max_delay=150   random=0   smart=0   wipe=0   backend=auto"
    return 1
}


# --- Check -------------------------------------------------------------------
# Prints what would happen here and exits non-zero if nothing can type.
report_check() {
    local backend status=0
    msg "Session:  $(session_kind)"

    if backend=$(choose_backend "$BACKEND_REQUEST"); then
        msg "Backend:  $backend"
    else
        msg "Backend:  none available"
        return 1
    fi

    if ! read_clipboard; then
        msg "Clipboard: cannot be read"
        return 1
    fi

    if [ ! -s "$CLIP_FILE" ]; then
        msg "Clipboard: empty"
        return 0
    fi

    normalize_crlf
    msg "Clipboard: $(char_count) characters"

    if [ "$backend" = "dotool" ] && has_non_ascii; then
        local missing
        if missing=$(dotool_missing_chars); then
            if [ -n "$missing" ]; then
                msg "Not typeable with the active keyboard layout: $missing"
                msg "Switch to a layout that has these characters, or use --backend wtype."
                status=1
            else
                msg "All characters are reachable with the active keyboard layout."
            fi
        else
            msg "Could not check the keyboard layout (dotool --list-x-keys unavailable)."
            msg "If the text does not appear, switch to a layout that has those characters."
        fi
    fi

    return "$status"
}

# --- Main ---------------------------------------------------------------------
main() {
    local action="type"
    # Config file first, so flags given on the command line win.
    load_config
    while [[ "$#" -gt 0 ]]; do
        case "$1" in
            -d|--delay)    DELAY="${2:-50}"; shift ;;
            -r|--random)   MAX_DELAY="${2:-150}"; RANDOM_DELAY=1; shift ;;
            -s|--smart)    SMART_PUNCT=1 ;;
            -w|--wipe)     SECURE_WIPE=1 ;;
            -b|--backend)  BACKEND_REQUEST="${2:-auto}"; shift ;;
            --check)       CHECK_ONLY=1 ;;
            --settings)    action="settings" ;;
            -q|--quiet)    QUIET=1 ;;
            -h|--help)     usage; return 0 ;;
            -v|--version)  printf 'ClipType %s\nCopyright (c) 2026 Ahmed Samy El-khouly\n' "$VERSION"; return 0 ;;
            --setup)       err "Run the setup script instead: sudo ./setup.sh"; return 1 ;;
            *)             err "Unknown parameter: $1"; err "Try: $PROG --help"; return 1 ;;
        esac
        shift
    done

    case "$BACKEND_REQUEST" in
        auto|dotool|wtype|xdotool) ;;
        ydotool)
            err "ClipType: ydotool is not a backend this version has. Use auto, dotool, wtype or xdotool."
            return 1
            ;;
        *)
            err "ClipType: unknown backend '$BACKEND_REQUEST'. Use auto, dotool, wtype or xdotool."
            return 1
            ;;
    esac

    [[ "$DELAY" =~ ^[0-9]+$ ]] || { err "ClipType: delay must be a number of milliseconds."; return 1; }
    [[ "$MAX_DELAY" =~ ^[0-9]+$ ]] || { err "ClipType: random max delay must be a number of milliseconds."; return 1; }
    [ "$MAX_DELAY" -lt "$DELAY" ] && MAX_DELAY="$DELAY"

    [ "$action" = "settings" ] && { settings_dialog; return $?; }

    if ! setup_locale; then
        err "ClipType: no UTF-8 locale available; non-ASCII characters cannot be typed safely."
        return 1
    fi

    # --check answers "can this work here", which is the question a fresh
    # install has. It reports the backend first, because a clipboard that
    # cannot be read says nothing about whether typing would work.
    if [ "$CHECK_ONLY" -eq 1 ]; then
        report_check
        return $?
    fi

    read_clipboard || return 1

    if [ ! -s "$CLIP_FILE" ]; then
        msg "Clipboard is empty."
        return 0
    fi

    normalize_crlf

    local backend chars
    chars=$(char_count)
    backend=$(choose_backend "$BACKEND_REQUEST") || return 1

    note "Typing $chars characters with $backend..."

    if [ "$backend" = "dotool" ] && has_non_ascii; then
        local missing=""
        missing=$(dotool_missing_chars) || missing=""
        if [ -n "$missing" ]; then
            err "ClipType: the active keyboard layout cannot type: $missing"
            err "Switch to a layout that has these characters and run it again."
            err "(Nothing was typed.)"
            return 1
        fi
    fi

    sleep_ms 200

    if ! type_with_backend "$backend"; then
        err "ClipType: typing failed partway through."
        return 1
    fi

    if [ "$SECURE_WIPE" -eq 1 ]; then
        if [ "$(session_kind)" = "wayland" ]; then
            have wl-copy && wl-copy --clear >/dev/null 2>&1
        else
            have xclip && printf '' | xclip -selection clipboard >/dev/null 2>&1
        fi
        note "Clipboard cleared."
    fi

    return 0
}

main "$@"
