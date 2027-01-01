# 📋 ClipType

> Types clipboard text one key at a time, with human-like pauses, so it lands in fields that block paste and in editors where real keystrokes matter.

![license: GPL-3.0](https://img.shields.io/badge/license-GPL--3.0-blue.svg) ![release: v3.0.1](https://img.shields.io/github/v/release/ahmedthebest31/ClipType?style=flat-square) ![platform: Windows | Linux | macOS](https://img.shields.io/badge/platform-Windows%20%7C%20Linux%20%7C%20macOS-lightgrey.svg) ![Downloads: 4.5k](https://img.shields.io/github/downloads/ahmedthebest31/ClipType/total?style=flat-square&label=Downloads)

---

## 📥 Download & install

[**👉 Download the latest release**](https://github.com/ahmedthebest31/ClipType/releases/latest)

Windows users can also install with winget:

```powershell
winget install AhmedSamy.ClipType
```

On macOS, Intel / Apple Silicon:

```sh
brew install --cask ahmedthebest31/tap/cliptype
```

The same downloads, the install steps for all three platforms and the privacy policy are on the
project page: [ahmedthebest31.github.io/ClipType](https://ahmedthebest31.github.io/ClipType/).

---

## 🚀 Why ClipType

`Ctrl+V` is refused in more places than you would expect: a bank's transfer form, an old government portal, a remote desktop console, a password box that blocks the clipboard on purpose. And in a code editor, pasting a block is not the same as typing it: real keystrokes trigger completion, auto-indent and bracket matching, and a paste does not.

ClipType types the clipboard instead of pasting it. Every character goes out as a real key press, so the program on the other side sees typing.

## 🎯 What it's for

- **Typing into a code editor while recording or editing a video**, where a pasted block looks nothing like typing and autocomplete has to behave.
- **Terminals**, including an elevated one, where paste is blocked or mangles the text.
- **Remote desktop and VNC sessions**, where the clipboard often does not travel at all.
- **Old portals, bank fields and login forms** that refuse paste outright.

## ✨ Features

- **⌨️ Types, never pastes.** Real keystrokes, character by character.
- **🎲 Uneven timing.** Randomised delays between keystrokes instead of a metronome, and optionally a longer pause after `.` `,` `?` `!` `:`. Both are settings.
- **🛡️ Secure clipboard wipe.** Clear the clipboard the moment typing finishes, so a password does not sit in it. This clears the clipboard itself; a clipboard manager or Windows clipboard history may keep its own copy.
- **🧩 Formatting survives.** Python indentation and spacing arrive intact, Windows CRLF line endings are fixed on the way out, and leading or trailing whitespace can be trimmed.
- **🛑 Stop whenever you like.** On Windows, Escape stops a run; on macOS, press the shortcut again or use Stop Typing in the menu; on Linux, Ctrl+C in the terminal it was started from. On Windows and macOS a run also stops by itself if you switch to another window or tab to another field, so it cannot type your password into the wrong place.
- **🔊 Feedback you can hear.** A tone at the start, at the end and on a stop; progress ticks through a long run on Windows; optional spoken announcements on Windows and macOS, and on macOS those go through VoiceOver when it is running instead of talking over it.
- **♿ Built to be used without a mouse.** Every action is on a shortcut or a menu, the Windows tray menu states whether ClipType is ready, typing, paused or in error, and the macOS menu bar item and settings window carry VoiceOver labels.
- **🌍 English and Arabic interface**, mirrored right to left, on Windows and macOS.
- **⚙️ Settings.** Windows: **Ctrl+Alt+S**, or the tray menu. macOS: the menu bar item. Linux: `cliptype --settings` if zenity or kdialog is installed, or edit the config file.
- **🪟 Windows extras.** Run as Administrator, for typing into elevated windows; start with Windows; a log at `%LOCALAPPDATA%\ClipType\cliptype.log` for when something misbehaves.

## 🪟 Windows

1. Install it with winget, `winget install AhmedSamy.ClipType`, or run `ClipType-Windows-x64.exe`.
2. Put text on the clipboard and press **Ctrl+Shift+V**.
3. **Ctrl+Alt+S** opens settings: shortcut, delays, pauses, wipe, language, sounds, speech, Run as Admin, Start with Windows.
4. **Escape** stops a run in progress.

The exe is 64-bit, built from AutoHotkey v2 with Ahk2Exe. It does not ask for administrator rights unless you tick Run as Admin, and the shortcut works without them.

## 🐧 Linux

### Install with Nix

With the `nix-command` and `flakes` features enabled, install ClipType on x86-64 or ARM64 Linux:

```sh
nix profile install github:ahmedthebest31/ClipType
```

On newer Nix versions you can also use `nix profile add` with the same flake reference. To try ClipType without installing it, run `nix run github:ahmedthebest31/ClipType -- --help`.

The Nix package includes `xdotool` and `xclip` for X11, `wtype` and `wl-clipboard` for wlroots Wayland (sway, Hyprland, river), and `dotool` for GNOME and KDE on Wayland.

### Install from a release archive

Download `ClipType-Linux-Installer.tar.gz` from the [releases page](https://github.com/ahmedthebest31/ClipType/releases/latest), unpack it, and run `./install.sh` to put `cliptype` on your PATH. Install the tools listed above for your desktop session.

### GNOME and KDE on Wayland

ClipType uses `dotool` with a virtual keyboard through `/dev/uinput`. On NixOS, add these settings to your NixOS configuration (replace `your-username` with your login):

```nix
hardware.uinput.enable = true;
users.users."your-username".extraGroups = [ "uinput" ];
```

Add `uinput` to your existing `extraGroups` list if you have one. Apply the configuration with `sudo nixos-rebuild switch`, then log out and back in.

On other Linux distributions, load the `uinput` kernel module and give your user write access to `/dev/uinput` through a dedicated `uinput` group. See the [dotool setup instructions](https://git.sr.ht/~geb/dotool). If you install from the release archive, the included setup script configures access and installs ClipType:

```bash
sudo ./setup.sh
```

It installs a udev rule that gives a dedicated `uinput` group write access to `/dev/uinput`, loads the uinput module at boot, and adds you to that group and no other. It does **not** add you to the `input` group, whose members can read every keyboard and mouse on the machine. `sudo ./setup.sh --uninstall` removes the rule, the group and the membership again.

### Run ClipType

```bash
cliptype --check          # what it will use here, and whether the text is typeable
cliptype                  # type the clipboard
cliptype -d 50 -s -w      # base delay, punctuation pauses, wipe afterwards
```

Wayland does not let an ordinary program grab a global shortcut, so bind `cliptype` to a key in your desktop's own keyboard settings.

## 🍎 macOS

1. Install it with Homebrew, `brew install --cask ahmedthebest31/tap/cliptype`. That is one download for both Intel and Apple Silicon, and the cask clears the quarantine flag for you. Or download `ClipType-macOS-universal.zip`, unzip it, and drag **ClipType.app** to Applications.
2. If you installed by hand, the first launch is blocked by Gatekeeper. Open **System Settings → Privacy & Security**, scroll down, and press **Open Anyway** for ClipType. Or, in Terminal: `xattr -dr com.apple.quarantine /Applications/ClipType.app`.
3. Open **System Settings → Privacy & Security → Accessibility**, add ClipType and switch it on. Without this it can show its menu but cannot type.
4. ClipType lives in the menu bar (⌨), with no Dock icon. The default shortcut is **⌃⌥⌘V**; the menu has Type Clipboard Now, Stop Typing, Settings and Quit.
5. `"/Applications/ClipType.app/Contents/MacOS/ClipType" --check` reports the permission and the clipboard without typing anything.

The macOS build is ad-hoc signed, not notarized, because notarizing requires a $99/year Apple Developer subscription, which isn't sustainable yet for a free open-source project. So for now, it is the Open Anyway route. If ClipType saves you time, sponsoring the project helps fund notarization.

There is a **Sponsor** button at the top of the repository page on GitHub.

The macOS build is new: it is built and code-reviewed on every change, but nobody has run it on a Mac yet. If something misbehaves, please open an issue with what you saw, and the log at `~/Library/Logs/ClipType.log`.

## 🧠 Under the hood

- **🪟 Windows:** AutoHotkey v2, compiled to a 64-bit exe with Ahk2Exe. Each character goes out through `SendEvent` in `{Text}` mode, so braces, quotes and Arabic arrive as characters instead of being read as key names.
- **🐧 Linux:** one Bash script. It picks a backend by testing it rather than by looking for a binary: `xdotool` on X11, `wtype` on wlroots, `dotool` through `/dev/uinput` on GNOME and KDE.
- **🍎 macOS:** Swift and AppKit, a menu bar app, `CGEvent` for the keystrokes and Carbon's `RegisterEventHotKey` for the shortcut. No third-party dependencies.

## 🤝 Contributing

Issues and pull requests are welcome.

> **Note:** please use **LF** line endings for Linux/macOS files and **UTF-8 with BOM** for the Windows `.ahk` script.

## 📄 License

ClipType is licensed under the **GNU General Public License v3.0**. See [LICENSE](/LICENSE).
