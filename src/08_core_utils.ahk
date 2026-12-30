; ═══ CORE UTILITIES ═══════════════════════════════════════════════════════════
; Shared runtime helpers: notifications, session monitoring, double-tap,
; shell execution, and path normalization.

; ── Notification ToolTip Manager ──
; Uses a dedicated, reusable function object to clear tooltips without timer collision.
Notify(msg, durationMs := 2000) {
    static clearFn := () => ToolTip()
    SetTimer(clearFn, 0)  ; Cancel any pending clear
    ToolTip(msg)
    if durationMs > 0
        SetTimer(clearFn, -Abs(durationMs))
}

; ── Workstation Session Monitor (Win+L / Secure Desktop) ──
; Event-driven: Windows raises WM_WTSSESSION_CHANGE (0x2B1) on lock/unlock.
; Polling WTSConnectState is unreliable (often stays WTSActive on Win+L).
SessionLocked := false
SessionLockCallbacks := []

IsSessionLockedNow() {
    ; Check the actual input desktop first: on Win+L / secure logon / UAC,
    ; OpenInputDesktop either fails or returns a desktop other than "Default".
    ; Unlike !WinExist("A"), this does NOT false-positive right after reboot
    ; when no app window has focus yet.
    hDesk := DllCall("user32.dll\OpenInputDesktop", "UInt", 0, "Int", 0, "UInt", 0x0100, "Ptr")
    if !hDesk
        return true
    buf := Buffer(512, 0)
    needed := 0
    ok := DllCall("user32.dll\GetUserObjectInformationW", "Ptr", hDesk, "Int", 2, "Ptr", buf.Ptr, "UInt", buf.Size, "UInt*", &needed)
    DllCall("user32.dll\CloseDesktop", "Ptr", hDesk)
    if (!ok || StrGet(buf.Ptr, "UTF-16") != "Default")
        return true

    try {
        hwnd := WinExist("A")
        return hwnd ? (WinGetProcessName("ahk_id " hwnd) = "LockApp.exe") : false
    } catch {
        return false
    }
}

RegisterSessionMonitor() {
    global SessionLocked
    if !DllCall("wtsapi32.dll\WTSRegisterSessionNotificationEx"
        , "Ptr", 0, "Ptr", A_ScriptHwnd, "UInt", 1)   ; NOTIFY_FOR_ALL_SESSIONS
        return false
    OnMessage(0x02B1, WM_WTSSESSION_CHANGE)
    ; Sync in case the script started while already locked.
    SessionLocked := IsSessionLockedNow()
    return true
}

WM_WTSSESSION_CHANGE(wParam, lParam, msg, hwnd) {
    global SessionLocked, SessionLockCallbacks
    if (wParam = 0x7)        ; WTS_SESSION_LOCK
        SessionLocked := true
    else if (wParam = 0x8)   ; WTS_SESSION_UNLOCK
        SessionLocked := false
    else
        return

    for cb in SessionLockCallbacks {
        try cb(SessionLocked)
    }
}

if !RegisterSessionMonitor()
    Notify("Session monitor failed to register", 3000)

; ── Double-Tap State Machine ──
; Pending taps per key (keyName -> last press tick) + last key that engaged DoubleTap.
DoubleTapTaps    := Map()
DoubleTapLastKey := ""

DoubleTap(keyName, action, window := 400) {
    global DoubleTapTaps, DoubleTapLastKey
    if (DoubleTapLastKey != keyName) {
        DoubleTapTaps.Clear()
        DoubleTapLastKey := keyName
    }
    if DoubleTapTaps.Has(keyName) && (A_TickCount - DoubleTapTaps[keyName]) <= window {
        DoubleTapTaps.Delete(keyName)
        action()
        return
    }
    DoubleTapTaps[keyName] := A_TickCount
}

; ── Shell Execution (De-elevation) ──
; Run a program at user (non-elevated) integrity level via the desktop shell.
; Source: AutoHotkeyUX/inc/ShellRun.ahk (Lexikos), AHK v2 port.
ShellRun(filePath, arguments?, directory?, operation?, show?) {
    static VT_UI4 := 0x13, SWC_DESKTOP := ComValue(VT_UI4, 0x8)
    ComObject("Shell.Application").Windows.Item(SWC_DESKTOP).Document.Application
        .ShellExecute(filePath, arguments?, directory?, operation?, show?)
}

; ── Path Normalization Helpers ──
; Expand a leading "~" (pwsh-style home) to the user profile directory.
; Accepts "~/path", "~\" or bare "~". Other input is returned unchanged.
ExpandTilde(path) {
    if path = "~"
        return EnvGet("USERPROFILE")
    if RegExMatch(path, '^~[\\/]')
        return StrReplace(EnvGet("USERPROFILE") . SubStr(path, 2), "/", "\")
    return path
}

; Resolve the newest release-style Blender install under BLENDER_ROOT.
; Runs once during startup via APP_BLENDER, so the directory scan is cached.
ResolveBlenderPath() {
    if !DirExist(BLENDER_ROOT)
        return ""

    entries := ""
    loop Files, BLENDER_ROOT . "\Blender *", "D" {
        exe := A_LoopFileFullPath . "\blender.exe"
        if !FileExist(exe)
            continue
        if !RegExMatch(A_LoopFileName, 'i)^Blender\s+(\d+)\.(\d+)\s*$', &m)
            continue
        entries .= Format("{1:05d}.{2:05d}`t", Integer(m[1]), Integer(m[2])) . exe . "`n"
    }

    if entries = ""
        return ""

    top := StrSplit(Sort(entries, "R"), "`n")[1]
    return StrSplit(top, "`t")[2]
}

; Extract and sanitize a file or directory path from the clipboard.
; Strips leading/trailing whitespace, quotes, file:/// scheme, expands tildes,
; and normalizes slashes to Windows backslashes.
GetClipboardPath(&outPath) {
    raw := Trim(A_Clipboard, " `t`r`n")
    raw := Trim(raw, "`"'")
    if RegExMatch(raw, '^file:///')
        raw := StrReplace(SubStr(raw, 9), "/", "\")
    raw := ExpandTilde(raw)
    raw := StrReplace(raw, "/", "\")
    outPath := raw
    return outPath != ""
}
