;@Ahk2Exe-SetName ClipType
;@Ahk2Exe-SetDescription ClipType - types clipboard text instead of pasting
;@Ahk2Exe-SetVersion 0.0.0.0
;@Ahk2Exe-SetCopyright Copyright (c) 2026 Ahmed Samy El-khouly
;@Ahk2Exe-SetCompanyName Ahmed Samy El-khouly
;@Ahk2Exe-SetOrigFilename ClipType.exe
#Requires AutoHotkey v2.0
#SingleInstance Force
#NoTrayIcon
Persistent

; ==============================================================================
;  Types clipboard text one key at a time, with human-like pauses, so it lands in fields that block paste and in editors where real keystrokes matter.
;  (Windows)
;  Version 0.0.0-dev
;  Author: Ahmed Samy El-khouly
;  License: GPL-3.0
;
;  A tray app for people who cannot use a mouse: every action is reachable
;  from the tray menu and from keyboard shortcuts, and every state is announced
;  by a tone and, optionally, by speech.
; ==============================================================================

Global AppName := "ClipType"
Global Version := "0.0.0-dev"
Global IniFile := A_ScriptDir . "\settings.ini"
Global LogFile := InitLogPath()

; --- Run state ---
Global StopTyping := False
Global IsPaused := False
Global IsRunning := False
Global PauseRequested := False

; AutoHotkey answers an uncaught error with a dialog, and that dialog takes the
; focus away from whatever the user was typing into. ClipType lives in the tray:
; no error here is worth a window, so it goes to the log and the run ends
; quietly. Registered before anything else, so the startup work is covered too.
OnError(LogUncaughtError)

; --- Settings ---
Global CurrentLang := "EN"
Global TypingDelay := 50
Global MaxDelay := 150
Global UseRandom := 0
Global UserHotkey := "^+v"
Global SettingsHotkey := "^!s"
Global AutoStart := 0
Global PlaySounds := 1
Global SpeakStatus := 1
Global TrimSpaces := 0
Global RunAsAdmin := 0
Global SecureWipe := 0
Global SmartPunct := 0

; --- GUI controls ---
Global MyGui := ""
Global Ctrl_Delay := ""
Global Ctrl_MaxDelay := ""
Global Ctrl_Hotkey := ""
Global Ctrl_Lang := ""
Global Ctrl_Random := ""
Global Ctrl_Start := ""
Global Ctrl_Sound := ""
Global Ctrl_Speak := ""
Global Ctrl_Trim := ""
Global Ctrl_Admin := ""
Global Ctrl_Wipe := ""
Global Ctrl_Smart := ""

Global Lang := Map()

; ==============================================================================
;  Logging
; ==============================================================================
InitLogPath() {
    base := EnvGet("LOCALAPPDATA")
    if (base = "")
        base := A_ScriptDir
    dir := base . "\ClipType"
    try DirCreate(dir)
    return dir . "\cliptype.log"
}

; Every failure that used to be invisible goes here, so a user who reports
; "it does nothing" can hand over a file instead of guessing.
Log(msg) {
    Global LogFile
    try {
        if (FileExist(LogFile) && FileGetSize(LogFile) > 1048576)
            FileDelete(LogFile)
        FileAppend(FormatTime(, "yyyy-MM-dd HH:mm:ss") . "  " . msg . "`r`n", LogFile, "UTF-8")
    }
}

; An error nothing else caught ends up here instead of in a dialog. Returning a
; non-zero value is what suppresses the dialog; AutoHotkey then ends the thread,
; which is what the user got from pressing the button on it, minus the button.
LogUncaughtError(err, mode) {
    text := ""
    try {
        text := (err is Error) ? err.Message : String(err)
        if (err is Error && err.What != "")
            text .= " [" . err.What . "]"
        if (err is Error)
            text .= " at line " . err.Line
    }
    try Log("Uncaught error (" . mode . "): " . text)
    return 1
}

; ==============================================================================
;  Speech and tones
; ==============================================================================
; Speech is optional: a screen reader is already talking, so this can be
; switched off and the tones still carry start, progress, stop and completion.
Announce(text) {
    Global SpeakStatus
    if (!SpeakStatus || text = "")
        return
    try {
        speaker := ComObject("SAPI.SpVoice")
        speaker.Speak(text, 1)
    } catch as err {
        Log("Speech failed: " . err.Message)
    }
}

Tone(kind) {
    Global PlaySounds
    if (!PlaySounds)
        return
    ; A machine with no working sound device must not turn a tone into an error:
    ; the tone is feedback, never a reason to interrupt a run.
    try {
        switch kind {
            case "start":   SoundBeep(1000, 100)
            case "tick":    SoundBeep(1200, 30)
            case "done":    SoundBeep(1500, 120)
            case "stopped": SoundBeep(300, 300)
            case "paused":  SoundBeep(300, 80)
            case "resumed": SoundBeep(600, 80)
            case "error":   SoundBeep(200, 300)
            default:        SoundBeep(800, 100)
        }
    }
}

; ==============================================================================
;  Focus tracking
; ==============================================================================
; Comparing window handles only catches a window switch. A blind user tabs from
; one field to the next inside the same window, and the old check happily kept
; typing into the field they left. GetGUIThreadInfo reports the focused control
; itself, which is the thing that has to stay the same.
FocusSignature() {
    hwnd := WinExist("A")
    if (!hwnd)
        return ""
    tid := DllCall("GetWindowThreadProcessId", "Ptr", hwnd, "Ptr", 0, "UInt")
    ; GUITHREADINFO: cbSize, flags, hwndActive, hwndFocus, hwndCapture,
    ; hwndMenuOwner, hwndMoveSize, hwndCaret, rcCaret
    buf := Buffer(8 + A_PtrSize * 6 + 16, 0)
    NumPut("UInt", buf.Size, buf, 0)
    ; Same shape as the line below: SameTarget compares the window part as
    ; text, so a decimal handle here and a hex one there would read as two
    ; different windows and stop a run that had only lost the focused
    ; control for one call.
    if (!DllCall("GetGUIThreadInfo", "UInt", tid, "Ptr", buf, "Int"))
        return Format("{:x}|0", hwnd)
    focus := NumGet(buf, 8 + A_PtrSize, "Ptr")
    return Format("{:x}|{:x}", hwnd, focus)
}

; Two signatures match when the window is the same and, when both report a
; focused control, that control is the same. Electron apps such as VS Code
; often report no focused control at all; comparing that empty handle against
; a real one would stop a run that is fine, so an unknown handle only compares
; the window.
SameTarget(a, b) {
    if (a = "" || b = "")
        return a = b
    if (SubStr(a, 1, InStr(a, "|") - 1) != SubStr(b, 1, InStr(b, "|") - 1))
        return False
    fa := SubStr(a, InStr(a, "|") + 1)
    fb := SubStr(b, InStr(b, "|") + 1)
    if (fa = "0" || fb = "0")
        return True
    return fa = fb
}

ActiveTitle() {
    title := ""
    try title := WinGetTitle("A")
    if (title = "")
        title := "the active window"
    if (StrLen(title) > 60)
        title := SubStr(title, 1, 60) . "..."
    return title
}

; ==============================================================================
;  Core: type the clipboard
; ==============================================================================
InjectClipboard(hk := "") {
    Global StopTyping, IsPaused, IsRunning, PauseRequested, TrimSpaces, Lang

    if (IsRunning)
        return

    ; Claim the run here, not inside TypeText: the tray delay and the clipboard
    ; read are both interruptible, and a second key press during them used to
    ; start a second run on top of the first.
    IsRunning := True

    if (hk = "Tray") {
        ; Give the user time to switch to the window they want to type into.
        Sleep(2000)
    }

    if (IsPaused) {
        IsRunning := False
        Tone("paused")
        Announce(Lang["Status_Paused"])
        return
    }

    try {
        ClipContent := A_Clipboard
    } catch as err {
        IsRunning := False
        Log("Clipboard read failed: " . err.Message)
        Tone("error")
        return
    }

    if (TrimSpaces)
        ClipContent := Trim(ClipContent, " `t`r`n")

    ; Trimming can empty a clipboard that was only whitespace: that is not a
    ; successful run, so it must not play the success sound.
    if (ClipContent = "") {
        IsRunning := False
        Log("Clipboard was empty" . (TrimSpaces ? " after trimming" : ""))
        Tone("error")
        Announce(Lang["Msg_Empty"])
        return
    }

    ClipContent := StrReplace(ClipContent, "`r`n", "`n")
    ClipContent := StrReplace(ClipContent, "`r", "`n")

    ; Nothing below may raise an unhandled error: AutoHotkey answers one with a
    ; dialog, and that dialog takes the focus away from the window being typed
    ; into. A failed call inside the run has to be a log line and a tone.
    try {
        TypeText(ClipContent)
    } catch as err {
        Log("Run failed: " . err.Message . " (line " . err.Line . ")")
        Tone("error")
        Announce(Lang["Msg_Failed"])
        SetTrayState("stopped")
    }

    IsRunning := False
    PauseRequested := False
    StopTyping := False
}

TypeText(ClipContent) {
    Global StopTyping, PauseRequested, TypingDelay, MaxDelay, UseRandom
    Global SecureWipe, SmartPunct, Lang

    TotalChars := StrLen(ClipContent)
    TargetSig := FocusSignature()

    ; No window to type into at all (the secure desktop, a locked session, the
    ; game has just closed): there is nowhere for the text to land, so the run
    ; ends here without a tone, a spoken line, a message or a dialog. One log
    ; line says what happened for whoever later asks why nothing appeared.
    if (TargetSig = "") {
        Log("No window to type into; nothing was typed")
        return
    }

    TargetTitle := ActiveTitle()

    Log("Typing " . TotalChars . " characters into: " . TargetTitle)
    Announce(Format(Lang["Msg_Start"], TotalChars, TargetTitle))
    Tone("start")

    StopTyping := False
    PauseRequested := False
    SetTrayState("typing")

    ; The loop sends with SendEvent, which obeys SetKeyDelay; SendInput ignores
    ; it, so the mode is made explicit. AutoHotkey's default delay is 10 ms per
    ; keystroke, which would turn a 50 ms setting into 60 and a 0 into 10, so
    ; it is cleared here and the pacing is ours. This has to happen inside the
    ; run: every new hotkey thread starts from the default again. The third
    ; parameter of SetKeyDelay only ever takes "Play", never "Event".
    SendMode("Event")
    SetKeyDelay(0, -1)

    ; About ten ticks over a run of any length. A paste shorter than 20
    ; characters is over in a blink, and a tick for each one is just noise
    ; on top of the start and done tones, so a short run gets none.
    Step := (TotalChars >= 20) ? Max(1, Floor(TotalChars / 10)) : 0
    Index := 0
    Started := A_TickCount
    ErrorText := ""

    try {
        Loop Parse, ClipContent {
            if (StopTyping)
                break

            ; Pause holds the run where it is; focus changes still stop it.
            while (PauseRequested && !StopTyping) {
                Sleep(100)
                if (!SameTarget(FocusSignature(), TargetSig))
                    StopTyping := True
            }
            if (StopTyping)
                break

            ; Check often enough to catch a Tab to the next field.
            if (Mod(Index, 8) = 0 && !SameTarget(FocusSignature(), TargetSig)) {
                Log("Focus changed after " . Index . " characters; stopping")
                StopTyping := True
                break
            }

            if (A_LoopField = "`n")
                SendEvent("{Enter}")
            else if (A_LoopField = "`t")
                SendEvent("{Tab}")
            else
                SendEvent("{Text}" . A_LoopField)

            Index += 1

            if (Step > 0 && Mod(Index, Step) = 0)
                Tone("tick")

            if (SmartPunct && InStr(".,?!:", A_LoopField))
                Sleep(400)
            else if (UseRandom && MaxDelay > TypingDelay)
                Sleep(Random(TypingDelay, MaxDelay))
            else if (TypingDelay > 0)
                Sleep(TypingDelay)
        }
    } catch as err {
        ; An error inside the loop must never open a dialog that steals focus
        ; from the window being typed into.
        ErrorText := err.Message
        StopTyping := True
        Log("Typing error after " . Index . " characters: " . ErrorText . " (line " . err.Line . ")")
    }

    Elapsed := Round((A_TickCount - Started) / 1000, 1)
    PauseRequested := False

    if (ErrorText != "") {
        Tone("error")
        Announce(Lang["Msg_Failed"])
        SetTrayState("stopped")
    } else if (StopTyping) {
        Log("Stopped after " . Index . " of " . TotalChars . " characters in " . Elapsed . "s")
        Tone("stopped")
        Announce(Lang["Msg_Stopped"])
        SetTrayState("ready")
    } else {
        Log("Finished " . Index . " characters in " . Elapsed . "s")
        Tone("done")
        Announce(Lang["Msg_Done"])
        if (SecureWipe) {
            ; The log line used to be outside the try, so a clipboard that
            ; another app had locked was reported as wiped while the text
            ; was still on it.
            try {
                A_Clipboard := ""
                Log("Clipboard wiped")
            } catch as err {
                Log("Clipboard wipe failed: " . err.Message)
            }
        }
        SetTrayState("ready")
    }
}

#HotIf !StopTyping
~Esc:: {
    Global StopTyping, IsRunning
    if (IsRunning)
        StopTyping := True
}
#HotIf

; ==============================================================================
;  Tray
; ==============================================================================
SetTrayState(state) {
    Global Lang
    StatusText := Lang["Status_Ready"]
    IconIndex := 2
    switch state {
        case "typing":
            StatusText := Lang["Status_Typing"]
            IconIndex := 4
        case "paused":
            StatusText := Lang["Status_Paused"]
            IconIndex := 110
        case "stopped":
            StatusText := Lang["Status_Stopped"]
            IconIndex := 28
    }
    try TraySetIcon("Shell32.dll", IconIndex)
    InitTrayMenu(StatusText, state)
}

; "^!s" read by a screen reader is noise, so the menu spells it out.
FriendlyHotkey(hk) {
    out := ""
    i := 1
    while (i <= StrLen(hk)) {
        ch := SubStr(hk, i, 1)
        if (ch = "^")
            out .= "Ctrl+"
        else if (ch = "!")
            out .= "Alt+"
        else if (ch = "+")
            out .= "Shift+"
        else if (ch = "#")
            out .= "Win+"
        else
            out .= ch
        i += 1
    }
    return out
}

InitTrayMenu(StatusText := "", state := "") {
    Global Lang, IsPaused, SettingsHotkey, AppName
    if (StatusText = "")
        StatusText := IsPaused ? Lang["Status_Paused"] : Lang["Status_Ready"]

    Tray := A_TrayMenu
    Tray.Delete()

    Tray.Add(Lang["Tray_Status"] . StatusText, (*) => 0)
    Tray.Disable(Lang["Tray_Status"] . StatusText)
    Tray.Add()
    Tray.Add(Lang["Tray_TypeNow"], (*) => InjectClipboard("Tray"))
    SettingsLabel := Lang["Tray_Settings"] . " (" . FriendlyHotkey(SettingsHotkey) . ")"
    Tray.Add(SettingsLabel, ShowGui)
    Tray.Add(Lang["Tray_Pause"], TogglePause)
    if (IsPaused)
        Tray.Check(Lang["Tray_Pause"])
    Tray.Add(Lang["Tray_Log"], OpenLog)
    Tray.Add()
    Tray.Add(Lang["Tray_Exit"], (*) => ExitApp())

    Tray.Default := SettingsLabel
    Tray.ClickCount := 1
    A_IconHidden := False

    ; The tooltip is set here, after the icon exists and last in the rebuild.
    ; #NoTrayIcon keeps the icon off the tray until this line shows it, and a tip
    ; assigned before there is an icon is dropped, so Windows fell back to the
    ; executable's file name: a test build read "ClipType-x64-0.0.0-dev.58"
    ; instead of "ClipType". The name comes from the constant, never from the
    ; file.
    ;
    ; Idle is the name on its own: a permanent "Ready" tells a user who is
    ; already looking at it nothing. Only a run in progress adds a word, and the
    ; end of a run puts the name back on its own, whether the run finished, was
    ; stopped, or found nowhere to type.
    Tip := AppName
    if (state = "typing")
        Tip .= " - " . StatusText
    A_IconTip := Tip
}

OpenLog(*) {
    Global LogFile, AppName
    try {
        if (!FileExist(LogFile))
            FileAppend("", LogFile, "UTF-8")
        Run('notepad.exe "' . LogFile . '"')
    } catch as err {
        MsgBox("Could not open the log file:`n" . LogFile, AppName, 16)
    }
}

; Pause now says so out loud and can hold a run that is already going.
TogglePause(*) {
    Global IsPaused, IsRunning, PauseRequested, Lang
    IsPaused := !IsPaused
    PauseRequested := IsPaused
    if (IsPaused) {
        Tone("paused")
        Announce(Lang["Status_Paused"])
    } else {
        Tone("resumed")
        Announce(Lang["Status_Ready"])
    }
    Log(IsPaused ? "Paused" : "Resumed")
    SetTrayState(IsPaused ? "paused" : (IsRunning ? "typing" : "ready"))
}

; ==============================================================================
;  Settings window
; ==============================================================================
GuiSeed := ""

ShowGui(*) {
    Global MyGui, Ctrl_Delay, Ctrl_MaxDelay, Ctrl_Hotkey, Ctrl_Lang
    Global Ctrl_Random, Ctrl_Start, Ctrl_Sound, Ctrl_Speak, Ctrl_Trim, Ctrl_Admin, Ctrl_Wipe, Ctrl_Smart
    Global CurrentLang, TypingDelay, MaxDelay, UseRandom, UserHotkey, AutoStart
    Global PlaySounds, SpeakStatus, TrimSpaces, RunAsAdmin, SecureWipe, SmartPunct, Lang, GuiSeed, AppName, Version

    ; Values to show: unsaved edits when the window is rebuilt for a language
    ; change, otherwise the settings in memory.
    seed := GuiSeed
    GuiSeed := ""

    showDelay := (seed = "") ? TypingDelay : seed.delay
    showMax := (seed = "") ? MaxDelay : seed.max
    showHk := (seed = "") ? UserHotkey : seed.hk
    showRandom := (seed = "") ? UseRandom : seed.random
    showStart := (seed = "") ? AutoStart : seed.start
    showSound := (seed = "") ? PlaySounds : seed.sound
    showSpeak := (seed = "") ? SpeakStatus : seed.speak
    showTrim := (seed = "") ? TrimSpaces : seed.trim
    showAdmin := (seed = "") ? RunAsAdmin : seed.admin
    showWipe := (seed = "") ? SecureWipe : seed.wipe
    showSmart := (seed = "") ? SmartPunct : seed.smart

    try MyGui.Destroy()

    MyGui := Gui("+AlwaysOnTop", AppName . " - " . Lang["Gui_Title"])
    ; Arabic reads right to left, so the whole layout is mirrored.
    if (CurrentLang = "AR")
        MyGui.Opt("+E0x00400000")
    MyGui.SetFont("s10", "Segoe UI")
    MyGui.OnEvent("Escape", (*) => MyGui.Destroy())

    MyGui.Add("Text", "xm y+10", Lang["Gui_Lang"])
    LangOptions := ["English", "العربية"]
    LangChoice := (CurrentLang = "AR") ? 2 : 1
    Ctrl_Lang := MyGui.Add("DropDownList", "w320 Choose" . LangChoice, LangOptions)
    Ctrl_Lang.OnEvent("Change", (*) => ChangeLang(Ctrl_Lang.Value == 2 ? "AR" : "EN"))

    MyGui.Add("Text", "xm y+15", Lang["Gui_Delay"])
    Ctrl_Delay := MyGui.Add("Edit", "w320 Number", showDelay)
    MyGui.Add("UpDown", "Range0-2000", showDelay)

    MyGui.Add("Text", "xm y+15", Lang["Gui_MaxDelay"])
    Ctrl_MaxDelay := MyGui.Add("Edit", "w320 Number", showMax)
    MyGui.Add("UpDown", "Range0-5000", showMax)

    MyGui.Add("Text", "xm y+15", Lang["Gui_Hotkey"])
    Ctrl_Hotkey := MyGui.Add("Hotkey", "w320", showHk)

    Ctrl_Random := MyGui.Add("Checkbox", "xm y+20", Lang["Gui_Random"])
    Ctrl_Random.Value := showRandom
    Ctrl_MaxDelay.Enabled := showRandom
    Ctrl_Random.OnEvent("Click", (*) => Ctrl_MaxDelay.Enabled := Ctrl_Random.Value)

    Ctrl_Smart := MyGui.Add("Checkbox", "xm y+10", Lang["Gui_Smart"])
    Ctrl_Smart.Value := showSmart

    Ctrl_Trim := MyGui.Add("Checkbox", "xm y+10", Lang["Gui_Trim"])
    Ctrl_Trim.Value := showTrim

    Ctrl_Wipe := MyGui.Add("Checkbox", "xm y+10", Lang["Gui_Wipe"])
    Ctrl_Wipe.Value := showWipe

    Ctrl_Admin := MyGui.Add("Checkbox", "xm y+10", Lang["Gui_Admin"])
    Ctrl_Admin.Value := showAdmin

    Ctrl_Start := MyGui.Add("Checkbox", "xm y+10", Lang["Gui_Startup"])
    Ctrl_Start.Value := showStart

    Ctrl_Sound := MyGui.Add("Checkbox", "xm y+10", Lang["Gui_Sound"])
    Ctrl_Sound.Value := showSound

    Ctrl_Speak := MyGui.Add("Checkbox", "xm y+10", Lang["Gui_Speak"])
    Ctrl_Speak.Value := showSpeak

    BtnSave := MyGui.Add("Button", "Default w100 xm+60 y+25", Lang["Btn_Save"])
    BtnSave.OnEvent("Click", SaveAndClose)

    BtnCancel := MyGui.Add("Button", "w100 x+20 yp", Lang["Btn_Cancel"])
    BtnCancel.OnEvent("Click", (*) => MyGui.Destroy())

    ; The version is the only way to tell one build from another without
    ; opening the log, and the compiled exe's properties dialog is no use to a
    ; screen reader user who cannot see it.
    MyGui.Add("Text", "xm y+20", AppName . " " . Version)

    MyGui.Show("AutoSize")
    Ctrl_Delay.Focus()
}

; Read the window as it stands, so a rebuild does not throw away edits.
CaptureGuiValues() {
    Global Ctrl_Delay, Ctrl_MaxDelay, Ctrl_Hotkey, Ctrl_Start, Ctrl_Sound
    Global Ctrl_Speak, Ctrl_Trim, Ctrl_Random, Ctrl_Admin, Ctrl_Wipe, Ctrl_Smart
    return {
        delay: Ctrl_Delay.Value,
        max: Ctrl_MaxDelay.Value,
        hk: Ctrl_Hotkey.Value,
        start: Ctrl_Start.Value,
        sound: Ctrl_Sound.Value,
        speak: Ctrl_Speak.Value,
        trim: Ctrl_Trim.Value,
        random: Ctrl_Random.Value,
        admin: Ctrl_Admin.Value,
        wipe: Ctrl_Wipe.Value,
        smart: Ctrl_Smart.Value
    }
}

ChangeLang(NewLang) {
    Global CurrentLang, IniFile, GuiSeed
    if (NewLang = CurrentLang) {
        ShowGui()
        return
    }
    GuiSeed := CaptureGuiValues()
    CurrentLang := NewLang
    try IniWrite(CurrentLang, IniFile, "Settings", "Language")
    SetupLanguage()
    InitTrayMenu()
    ShowGui()
}

SaveAndClose(*) {
    Global TypingDelay, MaxDelay, PlaySounds, SpeakStatus, UserHotkey, AutoStart
    Global TrimSpaces, UseRandom, RunAsAdmin, SecureWipe, SmartPunct
    Global Ctrl_Delay, Ctrl_MaxDelay, Ctrl_Hotkey, Ctrl_Start, Ctrl_Sound, Ctrl_Speak
    Global Ctrl_Trim, Ctrl_Random, Ctrl_Admin, Ctrl_Wipe, Ctrl_Smart, MyGui, IniFile, Lang, AppName

    ; An empty field would throw here and open an error dialog.
    if (!IsInteger(Ctrl_Delay.Value) || !IsInteger(Ctrl_MaxDelay.Value)) {
        Tone("error")
        MsgBox(Lang["Msg_InvalidDelay"], AppName, 16)
        Ctrl_Delay.Focus()
        return
    }

    SavedDelay := Integer(Ctrl_Delay.Value)
    SavedMax := Integer(Ctrl_MaxDelay.Value)
    SavedHk := Ctrl_Hotkey.Value
    SavedStart := Ctrl_Start.Value
    SavedSound := Ctrl_Sound.Value
    SavedSpeak := Ctrl_Speak.Value
    SavedTrim := Ctrl_Trim.Value
    SavedRand := Ctrl_Random.Value
    SavedAdmin := Ctrl_Admin.Value
    SavedWipe := Ctrl_Wipe.Value
    SavedSmart := Ctrl_Smart.Value

    if (SavedHk = "") {
        Tone("error")
        MsgBox(Lang["Msg_InvalidHk"], AppName, 16)
        Ctrl_Hotkey.Focus()
        return
    }

    ; Register the shortcut before anything is written to disk: a chord that
    ; Windows refuses must not be left saved as if it worked.
    if (SavedHk != UserHotkey) {
        if (!UpdateHotkey(SavedHk, True)) {
            Ctrl_Hotkey.Focus()
            return
        }
    }

    ; Apply to memory first, so this session behaves the way the user asked
    ; even if the write below fails, then persist.
    TypingDelay := SavedDelay
    MaxDelay := SavedMax
    PlaySounds := SavedSound
    SpeakStatus := SavedSpeak
    TrimSpaces := SavedTrim
    UseRandom := SavedRand
    RunAsAdmin := SavedAdmin
    SecureWipe := SavedWipe
    SmartPunct := SavedSmart
    AutoStart := SavedStart

    ; Writing the file or the registry can fail: a read-only folder, a policy
    ; that blocks the Run key. That used to be an unhandled error dialog shown
    ; after the window had already closed, and the app said "saved" anyway.
    SaveError := ""
    try {
        IniWrite(SavedDelay, IniFile, "Settings", "Delay")
        IniWrite(SavedMax, IniFile, "Settings", "MaxDelay")
        IniWrite(SavedHk, IniFile, "Settings", "Hotkey")
        IniWrite(SavedSound, IniFile, "Settings", "Sounds")
        IniWrite(SavedSpeak, IniFile, "Settings", "Speak")
        IniWrite(SavedTrim, IniFile, "Settings", "TrimSpaces")
        IniWrite(SavedRand, IniFile, "Settings", "UseRandom")
        IniWrite(SavedAdmin, IniFile, "Settings", "RunAsAdmin")
        IniWrite(SavedWipe, IniFile, "Settings", "SecureWipe")
        IniWrite(SavedSmart, IniFile, "Settings", "SmartPunct")
        ManageStartup(SavedStart)
    } catch as err {
        SaveError := err.Message
    }

    MyGui.Destroy()

    if (SaveError != "") {
        Log("Settings applied but not saved: " . SaveError)
        Tone("error")
        MsgBox(Lang["Msg_SaveFailed"], AppName, 16)
    } else {
        Tone("done")
        Log("Settings saved: delay=" . TypingDelay . " random=" . UseRandom . " smart=" . SmartPunct . " wipe=" . SecureWipe . " speak=" . SpeakStatus)
    }

    if (SavedAdmin and SavedStart) {
        MsgBox(Lang["Msg_AdminStartupWarn"], AppName, 48)
    } else if (SavedAdmin and !A_IsAdmin) {
        MsgBox(Lang["Msg_RestartAdmin"], AppName, 64)
    }
}

; ==============================================================================
;  Hotkeys, startup, settings file
; ==============================================================================
UpdateHotkey(NewHk, ShowError := True) {
    Global UserHotkey, Lang, AppName
    if (NewHk = "") {
        if (ShowError) {
            Tone("error")
            MsgBox(Lang["Msg_InvalidHk"], AppName, 16)
        }
        return False
    }
    try {
        if (UserHotkey != "" and UserHotkey != NewHk) {
            try Hotkey(UserHotkey, "Off")
        }
        Hotkey(NewHk, InjectClipboard, "On")
        UserHotkey := NewHk
        Log("Hotkey registered: " . NewHk)
        return True
    } catch as err {
        Log("Hotkey registration failed for " . NewHk . ": " . err.Message)
        ; Put the previous chord back so the app keeps working.
        if (UserHotkey != "" and UserHotkey != NewHk) {
            try Hotkey(UserHotkey, InjectClipboard, "On")
        }
        if (ShowError) {
            Tone("error")
            MsgBox(Lang["Msg_HkFail"] . "`n(" . NewHk . ")", "Hotkey Error", 16)
        }
        return False
    }
}

CheckStartup() {
    Global AppName
    try {
        RegRead("HKCU\Software\Microsoft\Windows\CurrentVersion\Run", AppName)
        return 1
    } catch {
        return 0
    }
}

ManageStartup(ShouldStart) {
    Global AppName
    RegKey := "HKCU\Software\Microsoft\Windows\CurrentVersion\Run"
    if (ShouldStart) {
        RegWrite("`"" . A_ScriptFullPath . "`"", "REG_SZ", RegKey, AppName)
    } else {
        try {
            RegDelete(RegKey, AppName)
        }
    }
}

; A corrupted settings.ini used to throw inside the typing loop and open a
; dialog in the middle of a run. Every value is checked here instead.
ReadNumber(key, default, minValue, maxValue) {
    Global IniFile
    raw := IniRead(IniFile, "Settings", key, default)
    if (!IsInteger(raw)) {
        Log("settings.ini: " . key . "=" . raw . " is not a number, using " . default)
        return default
    }
    value := Integer(raw)
    if (value < minValue) {
        Log("settings.ini: " . key . "=" . value . " is below " . minValue . ", using " . minValue)
        return minValue
    }
    if (value > maxValue) {
        Log("settings.ini: " . key . "=" . value . " is above " . maxValue . ", using " . maxValue)
        return maxValue
    }
    return value
}

ReadFlag(key, default) {
    Global IniFile
    raw := IniRead(IniFile, "Settings", key, default)
    if (raw = "0" or raw = "1")
        return Integer(raw)
    Log("settings.ini: " . key . "=" . raw . " is not 0 or 1, using " . default)
    return default
}

LoadSettings() {
    Global
    CurrentLang := IniRead(IniFile, "Settings", "Language", "EN")
    if (CurrentLang != "AR" and CurrentLang != "EN") {
        Log("settings.ini: Language=" . CurrentLang . " is not EN or AR, using EN")
        CurrentLang := "EN"
    }
    TypingDelay := ReadNumber("Delay", 50, 0, 2000)
    MaxDelay := ReadNumber("MaxDelay", 150, 0, 5000)
    if (MaxDelay < TypingDelay)
        MaxDelay := TypingDelay
    UserHotkey := IniRead(IniFile, "Settings", "Hotkey", "^+v")
    if (UserHotkey = "") {
        Log("settings.ini: Hotkey is empty, using ^+v")
        UserHotkey := "^+v"
    }
    PlaySounds := ReadFlag("Sounds", 1)
    SpeakStatus := ReadFlag("Speak", 1)
    TrimSpaces := ReadFlag("TrimSpaces", 0)
    UseRandom := ReadFlag("UseRandom", 0)
    RunAsAdmin := ReadFlag("RunAsAdmin", 0)
    SecureWipe := ReadFlag("SecureWipe", 0)
    SmartPunct := ReadFlag("SmartPunct", 0)
    AutoStart := CheckStartup()
}

; ==============================================================================
;  Language
; ==============================================================================
SetupLanguage() {
    Global Lang, CurrentLang
    Lang := Map()
    if (CurrentLang = "AR") {
        Lang["Tray_TypeNow"] := "كتابة الحافظة الآن"
        Lang["Tray_Settings"] := "الإعدادات"
        Lang["Tray_Pause"] := "إيقاف مؤقت / متابعة"
        Lang["Tray_Log"] := "افتح ملف السجل"
        Lang["Tray_Status"] := "الحالة: "
        Lang["Tray_Exit"] := "خروج"
        Lang["Gui_Title"] := "الإعدادات"
        Lang["Gui_Lang"] := "لغة الواجهة / Language:"
        Lang["Gui_Delay"] := "سرعة الكتابة الأساسية (مللي ثانية):"
        Lang["Gui_MaxDelay"] := "أقصى تأخير للكتابة العشوائية (مللي ثانية):"
        Lang["Gui_Hotkey"] := "اختصار لوحة المفاتيح:"
        Lang["Gui_Random"] := "تفعيل الكتابة العشوائية (توقيت غير منتظم)"
        Lang["Gui_Smart"] := "توقف قصير عند علامات الترقيم يحاكي الكتابة البشرية (Smart Punctuation)"
        Lang["Gui_Trim"] := "حذف المسافات الزائدة من الأطراف"
        Lang["Gui_Wipe"] := "مسح الحافظة أمنياً بعد الانتهاء (Secure Wipe)"
        Lang["Gui_Admin"] := "تشغيل كمسؤول (للكتابة داخل البرامج المحمية)"
        Lang["Gui_Startup"] := "التشغيل مع بدء Windows (Registry)"
        Lang["Gui_Sound"] := "تفعيل الأصوات"
        Lang["Gui_Speak"] := "الإعلان الصوتي عند البداية والانتهاء"
        Lang["Btn_Save"] := "حف&ظ"
        Lang["Btn_Cancel"] := "إل&غاء"
        Lang["Msg_InvalidHk"] := "الرجاء اختيار اختصار صحيح!"
        Lang["Msg_InvalidDelay"] := "يجب أن تكون السرعة رقمًا بين 0 و2000 مللي ثانية."
        Lang["Msg_SaveFailed"] := "تم تطبيق الإعدادات لكن تعذر حفظها على القرص، لذا ستعود إلى قيمها السابقة بعد إعادة التشغيل. راجع ملف السجل."
        Lang["Msg_HkFail"] := "فشل تفعيل الاختصار! محجوز لبرنامج آخر."
        Lang["Msg_AdminFail"] := "فشل التشغيل كمسؤول. سيعمل البرنامج بصلاحيات عادية ولن يتمكن من الكتابة داخل البرامج المحمية."
        Lang["Msg_RestartAdmin"] := "تم حفظ الإعدادات. يرجى إعادة تشغيل البرنامج لتطبيق صلاحيات المسؤول."
        Lang["Msg_AdminStartupWarn"] := "تحذير: تفعيل التشغيل كمسؤول مع التشغيل التلقائي سيؤدي إلى ظهور نافذة تأكيد الصلاحيات (UAC) في كل مرة تبدأ فيها تشغيل Windows."
        Lang["Msg_Empty"] := "الحافظة فارغة."
        Lang["Msg_Start"] := "جارٍ كتابة {1} حرفًا في {2}"
        Lang["Msg_Done"] := "تم"
        Lang["Msg_Stopped"] := "تم الإيقاف"
        Lang["Msg_Failed"] := "توقفت الكتابة بسبب خطأ. راجع ملف السجل من قائمة البرنامج."
        Lang["Status_Ready"] := "جاهز"
        Lang["Status_Typing"] := "جارٍ الكتابة"
        Lang["Status_Paused"] := "متوقف مؤقتًا"
        Lang["Status_Stopped"] := "خطأ"
    } else {
        Lang["Tray_TypeNow"] := "Type Clipboard Now"
        Lang["Tray_Settings"] := "Settings"
        Lang["Tray_Pause"] := "Pause / Resume"
        Lang["Tray_Log"] := "Open log file"
        Lang["Tray_Status"] := "Status: "
        Lang["Tray_Exit"] := "Exit"
        Lang["Gui_Title"] := "Settings"
        Lang["Gui_Lang"] := "Interface Language:"
        Lang["Gui_Delay"] := "Base Typing Delay (ms):"
        Lang["Gui_MaxDelay"] := "Max Delay (For Randomized Typing):"
        Lang["Gui_Hotkey"] := "Keyboard Shortcut:"
        Lang["Gui_Random"] := "Enable Randomized Typing (Uneven Timing)"
        Lang["Gui_Smart"] := "Smart Punctuation Delay (Human-like pauses)"
        Lang["Gui_Trim"] := "Trim Leading/Trailing Whitespace"
        Lang["Gui_Wipe"] := "Secure Wipe (Clear clipboard after typing)"
        Lang["Gui_Admin"] := "Run as Admin (To type inside elevated apps)"
        Lang["Gui_Startup"] := "Start with Windows (Registry)"
        Lang["Gui_Sound"] := "Enable Sounds"
        Lang["Gui_Speak"] := "Announce start and finish with speech"
        Lang["Btn_Save"] := "&Save"
        Lang["Btn_Cancel"] := "&Cancel"
        Lang["Msg_InvalidHk"] := "Please set a valid hotkey!"
        Lang["Msg_InvalidDelay"] := "The delays must be numbers between 0 and 2000 milliseconds."
        Lang["Msg_SaveFailed"] := "The settings were applied but could not be written to disk, so they will be back to the old ones after a restart. See the log file."
        Lang["Msg_HkFail"] := "Failed to register hotkey! Used by another app."
        Lang["Msg_AdminFail"] := "Failed to elevate. ClipType will run normally but won't type inside Admin-level windows."
        Lang["Msg_RestartAdmin"] := "Settings saved. Please restart the app to apply Admin privileges."
        Lang["Msg_AdminStartupWarn"] := "Warning: Enabling Run as Admin with Windows Startup will trigger a UAC prompt every time you boot your PC."
        Lang["Msg_Empty"] := "The clipboard is empty."
        Lang["Msg_Start"] := "Typing {1} characters into {2}"
        Lang["Msg_Done"] := "Done"
        Lang["Msg_Stopped"] := "Stopped"
        Lang["Msg_Failed"] := "Typing stopped because of an error. See the log file from the tray menu."
        Lang["Status_Ready"] := "Ready"
        Lang["Status_Typing"] := "Typing"
        Lang["Status_Paused"] := "Paused"
        Lang["Status_Stopped"] := "Error"
    }
}

; ==============================================================================
;  Start
; ==============================================================================
try {
    LoadSettings()
    SetupLanguage()

    if (RunAsAdmin and !A_IsAdmin) {
        try {
            Run("*RunAs `"" . A_ScriptFullPath . "`"")
            ExitApp()
        } catch {
            Log("Elevation failed")
            MsgBox(Lang["Msg_AdminFail"], AppName, 48)
            RunAsAdmin := 0
        }
    }

    InitTrayMenu()

    ; A hotkey that Windows refuses used to fail silently: the tray icon sat
    ; there looking fine and typing never happened. Say so, and open settings.
    if (!UpdateHotkey(UserHotkey, True)) {
        SetTrayState("stopped")
        Tone("error")
        ShowGui()
    }

    ; The tray menu is the only other way in, so give the window its own chord.
    try {
        Hotkey(SettingsHotkey, ShowGui, "On")
    } catch as err {
        Log("Settings hotkey " . SettingsHotkey . " unavailable: " . err.Message)
    }

    Log("Started " . AppName . " " . Version . " (compiled: " . A_IsCompiled . ", admin: " . A_IsAdmin . ")")
} catch as err {
    Log("Critical startup error: " . err.Message)
    MsgBox("Critical Startup Error:`n" . err.Message . "`n`nLog: " . LogFile, AppName, 16)
    ExitApp()
}
