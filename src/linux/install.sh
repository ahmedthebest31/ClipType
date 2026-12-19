#!/bin/bash
# ==============================================================================
#  ClipType install for Linux
#
#  Copies the script somewhere on PATH and then tells you the truth about
#  whether it can type yet. On GNOME and KDE it cannot, until setup.sh has run
#  once: those desktops do not implement the virtual-keyboard protocol, so
#  ClipType needs /dev/uinput, and that needs a udev rule.
#
#  Copyright (c) 2026 Ahmed Samy El-khouly
#
#  Use setup.sh for the whole job:   sudo ./setup.sh
#  This script only installs the file.
# ==============================================================================

set -uo pipefail

SCRIPT_NAME="cliptype"
SOURCE_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
SOURCE_FILE="$SOURCE_DIR/cliptype.sh"

say() { printf '%s\n' "$*"; }
fail() { printf 'Error: %s\n' "$*" >&2; exit 1; }

[ -f "$SOURCE_FILE" ] || fail "cliptype.sh not found next to install.sh ($SOURCE_DIR)."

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

# Report what is actually true for this session rather than promising that it
# works. --check names the backend it would use and what is missing.
say ""
say "Checking this session:"
"$INSTALL_DIR/$SCRIPT_NAME" --check || true

say ""
case "$(printf '%s' "${XDG_SESSION_TYPE:-}")" in
    wayland)
        say "On GNOME and KDE, ClipType still needs one setup step before it can type:"
        say "    sudo ./setup.sh"
        say "That installs a udev rule so dotool may write to /dev/uinput, and adds"
        say "you to a dedicated uinput group. On sway, Hyprland and other wlroots"
        say "compositors, wtype is enough and nothing else is needed."
        ;;
    *)
        say "If the check above reported a working backend, it is ready."
        ;;
esac
