#!/usr/bin/env bash
# ==============================================================================
#  ClipType setup for Linux
#
#  Installs the script, then makes /dev/uinput usable so dotool can type on
#  GNOME and KDE Wayland:
#    * loads the uinput module at boot
#    * installs a udev rule that gives a dedicated "uinput" group write access
#    * adds your user to that group, and only to that group
#
#  Why a dedicated group: the "input" group can read every keyboard, mouse and
#  touchpad on the machine, so being in it is the same as being allowed to
#  log keystrokes. ClipType only needs to write to one virtual keyboard, so it
#  gets its own group and cannot read any real device.
#
#  Copyright (c) 2026 Ahmed Samy El-khouly
#
#  Run once:     sudo ./setup.sh
#  Undo it:      sudo ./setup.sh --uninstall
#
#  Nothing here is needed on X11 (xdotool) or on wlroots (wtype).
# ==============================================================================

set -uo pipefail

SCRIPT_NAME="cliptype"
GROUP_NAME="uinput"
MODULE_NAME="uinput"
RULE_FILE="${CLIPTYPE_ROOT:-}/etc/udev/rules.d/60-cliptype-uinput.rules"
MODULE_FILE="${CLIPTYPE_ROOT:-}/etc/modules-load.d/uinput.conf"

SOURCE_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
SOURCE_FILE="$SOURCE_DIR/cliptype.sh"

say() { printf '%s\n' "$*"; }
fail() { printf 'Error: %s\n' "$*" >&2; exit 1; }

# --- Test hooks ---------------------------------------------------------------
# CLIPTYPE_ROOT prefixes the /etc paths above and CLIPTYPE_TEST_NO_SYSTEM makes
# the group and udev commands print instead of running, so the script can be
# exercised without root. Neither is used in normal runs.
run_system() {
    if [ "${CLIPTYPE_TEST_NO_SYSTEM:-0}" = "1" ]; then
        printf '  would run: %s\n' "$*"
        return 0
    fi
    "$@"
}

require_root() {
    [ "${CLIPTYPE_TEST_NO_SYSTEM:-0}" = "1" ] && return 0
    [ "$(id -u)" -eq 0 ] || fail "run this with sudo: sudo $0"
}

target_user() {
    if [ -n "${CLIPTYPE_TEST_USER:-}" ]; then
        printf '%s' "$CLIPTYPE_TEST_USER"
        return
    fi
    printf '%s' "${SUDO_USER:-}"
}

# --- Install the script -------------------------------------------------------
install_script() {
    local dir
    if [ "$(id -u)" -eq 0 ]; then
        dir="/usr/local/bin"
    else
        dir="${HOME}/.local/bin"
    fi
    mkdir -p "$dir" || fail "cannot create $dir"
    install -m 755 "$SOURCE_FILE" "$dir/$SCRIPT_NAME" || fail "cannot install to $dir"
    say "Installed $dir/$SCRIPT_NAME"
    case ":${PATH}:" in
        *":$dir:"*) ;;
        *) say "Note: $dir is not in PATH. Add it, or call the script by its full path." ;;
    esac
}

# --- uinput -------------------------------------------------------------------
write_udev_rule() {
    mkdir -p "$(dirname "$RULE_FILE")" || fail "cannot create $(dirname "$RULE_FILE")"
    cat > "$RULE_FILE" <<EOF
# ClipType: a virtual keyboard through /dev/uinput, writable by the dedicated
# $GROUP_NAME group. Not the input group: members of that one can read every
# real keyboard and mouse on the machine.
KERNEL=="uinput", GROUP="$GROUP_NAME", MODE="0660", OPTIONS+="static_node=uinput"
EOF
    chmod 644 "$RULE_FILE"
    say "Wrote $RULE_FILE"
}

add_module() {
    mkdir -p "$(dirname "$MODULE_FILE")" || fail "cannot create $(dirname "$MODULE_FILE")"
    if [ -f "$MODULE_FILE" ] && grep -qx "$MODULE_NAME" "$MODULE_FILE"; then
        say "$MODULE_NAME is already listed in $MODULE_FILE"
        return 0
    fi
    # Append, never truncate: this file may already list other modules.
    printf '%s\n' "$MODULE_NAME" >> "$MODULE_FILE" || fail "cannot write $MODULE_FILE"
    say "Added $MODULE_NAME to $MODULE_FILE"
}

setup() {
    require_root

    local user
    user="$(target_user)"
    [ -n "$user" ] || fail "run this with sudo from your own account (sudo ./setup.sh) so it knows which user to add to the $GROUP_NAME group"

    install_script

    run_system modprobe "$MODULE_NAME" 2>/dev/null || say "Note: modprobe $MODULE_NAME failed; the kernel may lack the module."
    add_module

    if getent group "$GROUP_NAME" >/dev/null 2>&1; then
        say "Group $GROUP_NAME already exists"
    else
        run_system groupadd --system "$GROUP_NAME" || fail "cannot create group $GROUP_NAME"
        say "Created group $GROUP_NAME"
    fi

    write_udev_rule

    if id -nG "$user" 2>/dev/null | tr ' ' '\n' | grep -qx "$GROUP_NAME"; then
        say "$user is already in the $GROUP_NAME group"
    else
        run_system usermod -aG "$GROUP_NAME" "$user" || fail "cannot add $user to $GROUP_NAME"
        say "Added $user to the $GROUP_NAME group"
    fi

    # An earlier version of this script used the input group. Say so rather
    # than changing group membership behind the user's back.
    if id -nG "$user" 2>/dev/null | tr ' ' '\n' | grep -qx input; then
        say ""
        say "Note: $user is also in the input group, which can read every keyboard"
        say "on this machine. ClipType does not need it. If an earlier version of"
        say "this script put you there, remove it with:"
        say "    sudo gpasswd -d $user input"
    fi

    run_system udevadm control --reload 2>/dev/null || say "Note: udevadm control --reload failed"
    run_system udevadm trigger 2>/dev/null || say "Note: udevadm trigger failed"

    say ""
    say "Done. Log out and back in (or reboot) so the group membership applies,"
    say "then check with:  echo 'type hello' | dotool"
    say ""
    say "Check what ClipType will use:   $SCRIPT_NAME --check"
    say "Type the clipboard:             $SCRIPT_NAME"
    say "Bind it to a key in your desktop's keyboard settings (see --help)."
}

# --- Undo everything ----------------------------------------------------------
uninstall() {
    require_root
    local user
    user="$(target_user)"

    if [ -f "$RULE_FILE" ]; then
        rm -f "$RULE_FILE" && say "Removed $RULE_FILE"
    else
        say "No udev rule at $RULE_FILE"
    fi

    if [ -f "$MODULE_FILE" ]; then
        if grep -qx "$MODULE_NAME" "$MODULE_FILE"; then
            # Remove only our line, and only the file if nothing else is in it.
            grep -vx "$MODULE_NAME" "$MODULE_FILE" > "$MODULE_FILE.tmp" || true
            if [ -s "$MODULE_FILE.tmp" ]; then
                mv "$MODULE_FILE.tmp" "$MODULE_FILE"
                say "Removed $MODULE_NAME from $MODULE_FILE"
            else
                rm -f "$MODULE_FILE.tmp" "$MODULE_FILE"
                say "Removed $MODULE_FILE"
            fi
        fi
    fi

    if [ -n "$user" ] && id -nG "$user" 2>/dev/null | tr ' ' '\n' | grep -qx "$GROUP_NAME"; then
        run_system gpasswd -d "$user" "$GROUP_NAME" >/dev/null || say "Note: could not remove $user from $GROUP_NAME"
        say "Removed $user from the $GROUP_NAME group"
    fi

    if getent group "$GROUP_NAME" >/dev/null 2>&1; then
        local members
        members="$(getent group "$GROUP_NAME" | cut -d: -f4)"
        if [ -z "$members" ]; then
            run_system groupdel "$GROUP_NAME" || say "Note: could not delete group $GROUP_NAME"
            say "Deleted group $GROUP_NAME"
        else
            say "Kept group $GROUP_NAME: it still has members ($members)"
        fi
    fi

    run_system udevadm control --reload 2>/dev/null || say "Note: udevadm control --reload failed"
    run_system udevadm trigger 2>/dev/null || say "Note: udevadm trigger failed"

    say ""
    say "Done. Log out and back in for the group change to take effect."
    say "The installed script is still in place; remove it with:"
    say "    sudo rm -f /usr/local/bin/$SCRIPT_NAME"
}

# --- Main ---------------------------------------------------------------------
case "${1:-}" in
    --uninstall|--teardown)
        uninstall
        ;;
    "")
        setup
        ;;
    *)
        fail "unknown option: $1 (use --uninstall to undo)"
        ;;
esac
