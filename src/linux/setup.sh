#!/usr/bin/env bash
# ==============================================================================
#  ClipType setup for Linux
#
#  Installs the script, then makes uinput usable so dotool can type on GNOME
#  and KDE Wayland:
#    * loads the uinput module at boot
#    * installs a udev rule that gives the input group write access to it
#    * adds your user to the input group
#
#  Run it once:   sudo ./setup.sh
#  Nothing here is needed on X11 (xdotool) or on wlroots (wtype).
# ==============================================================================

set -uo pipefail

SCRIPT_NAME="cliptype"
SOURCE_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
SOURCE_FILE="$SOURCE_DIR/cliptype.sh"
UDEV_RULE="/etc/udev/rules.d/60-cliptype-uinput.rules"
MODULE_FILE="/etc/modules-load.d/uinput.conf"

say() { printf '%s\n' "$*"; }
fail() { printf 'Error: %s\n' "$*" >&2; exit 1; }

[ -f "$SOURCE_FILE" ] || fail "cliptype.sh not found next to setup.sh ($SOURCE_DIR)."

# --- 1. Install the script ----------------------------------------------------
if [ "$(id -u)" -eq 0 ]; then
    INSTALL_DIR="/usr/local/bin"
else
    INSTALL_DIR="${HOME}/.local/bin"
fi
mkdir -p "$INSTALL_DIR" || fail "cannot create $INSTALL_DIR"
install -m 755 "$SOURCE_FILE" "$INSTALL_DIR/$SCRIPT_NAME" || fail "cannot install to $INSTALL_DIR"
say "Installed $INSTALL_DIR/$SCRIPT_NAME"

case ":${PATH}:" in
    *":$INSTALL_DIR:"*) ;;
    *) say "Note: $INSTALL_DIR is not in PATH. Add it, or call the script by its full path." ;;
esac

# --- 2. uinput for dotool -----------------------------------------------------
if [ "$(id -u)" -ne 0 ]; then
    say ""
    say "The next steps need root. Re-run with:  sudo $0"
    exit 0
fi

TARGET_USER="${SUDO_USER:-}"
if [ -z "$TARGET_USER" ]; then
    say ""
    say "Run this script with sudo from your own account (sudo ./setup.sh) so it"
    say "knows which user to add to the input group."
else
    # Load uinput now and at every boot.
    modprobe uinput 2>/dev/null || say "Note: modprobe uinput failed; the kernel may lack the module."
    printf 'uinput\n' > "$MODULE_FILE" || say "Note: could not write $MODULE_FILE"

    # udev rule: the input group owns /dev/uinput and it is created at boot.
    cat > "$UDEV_RULE" <<'EOF'
# ClipType: let the input group drive /dev/uinput (used by dotool).
KERNEL=="uinput", GROUP="input", MODE="0660", OPTIONS+="static_node=uinput"
EOF
    chmod 644 "$UDEV_RULE"
    say "Installed udev rule $UDEV_RULE"

    getent group input >/dev/null 2>&1 || groupadd -f input
    if id -nG "$TARGET_USER" | tr ' ' '\n' | grep -qx input; then
        say "$TARGET_USER is already in the input group"
    else
        usermod -aG input "$TARGET_USER" && say "Added $TARGET_USER to the input group"
    fi

    udevadm control --reload 2>/dev/null || say "Note: udevadm control --reload failed"
    udevadm trigger 2>/dev/null || say "Note: udevadm trigger failed"

    say ""
    say "Done. Log out and back in (or reboot) so the group membership applies,"
    say "then check with:  echo 'type hello' | dotool"
fi

say ""
say "Check what ClipType will use:   $SCRIPT_NAME --check"
say "Type the clipboard:             $SCRIPT_NAME"
say "Bind it to a key in your desktop's keyboard settings (see --help)."
