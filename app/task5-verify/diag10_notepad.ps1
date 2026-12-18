# TASK-05 诊断 v10：notepad 决定性键盘对照（Win32 GetWindowText，非 UIA）
param(
    [string]$OutDir = "C:\Users\28446\Documents\Craft Anything\todaycn\app\task5-verify"
)
$ErrorActionPreference = "Stop"
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8
New-Item -ItemType Directory -Force -Path $OutDir | Out-Null

Add-Type -TypeDefinition @'
using System;
using System.Text;
using System.Runtime.InteropServices;
public class T5W32 {
    public delegate bool EnumProc(IntPtr h, IntPtr l);
    [DllImport("user32.dll")] public static extern bool EnumWindows(EnumProc cb, IntPtr l);
    [DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(IntPtr h, out uint pid);
    [DllImport("user32.dll", CharSet=CharSet.Unicode)] public static extern int GetWindowText(IntPtr h, StringBuilder sb, int max);
    [DllImport("user32.dll")] public static extern bool EnumChildWindows(IntPtr parent, EnumProc cb, IntPtr l);
    [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr h);
    [DllImport("user32.dll")] public static extern bool BringWindowToTop(IntPtr h);
    [DllImport("user32.dll")] public static extern bool SetActiveWindow(IntPtr h);
    [DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
    [DllImport("user32.dll")] public static extern bool SetCursorPos(int x, int y);
    [DllImport("user32.dll")] public static extern void mouse_event(uint f, uint dx, uint dy, uint d, UIntPtr e);
    [DllImport("user32.dll")] public static extern void keybd_event(byte vk, byte scan, uint flags, UIntPtr extra);
    [DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
    [DllImport("user32.dll")] public static extern bool AttachThreadInput(uint a, uint b, bool attach);
    [DllImport("kernel32.dll")] public static extern uint GetCurrentThreadId();
    [DllImport("user32.dll")] public static extern uint SendInput(uint n, INPUT[] ins, int size);
    [DllImport("user32.dll")] public static extern uint MapVirtualKey(uint c, uint t);
    [StructLayout(LayoutKind.Sequential)] public struct KEYBDINPUT { public ushort wVk; public ushort wScan; public uint dwFlags; public uint time; public UIntPtr dwExtraInfo; }
    [StructLayout(LayoutKind.Sequential)] public struct INPUT { public uint type; public KEYBDINPUT ki; }
    public static uint GetWindowThreadId(IntPtr h) { uint pid; GetWindowThreadProcessId(h, out pid); return pid; }
    public static void Click(int x, int y) {
        SetCursorPos(x, y); System.Threading.Thread.Sleep(150);
        mouse_event(0x0002, 0, 0, 0, UIntPtr.Zero);
        System.Threading.Thread.Sleep(80);
        mouse_event(0x0004, 0, 0, 0, UIntPtr.Zero);
        System.Threading.Thread.Sleep(250);
    }
    public static void AltTap() {
        keybd_event(0x12, 0, 0, UIntPtr.Zero); System.Threading.Thread.Sleep(60);
        keybd_event(0x12, 0, 2, UIntPtr.Zero); System.Threading.Thread.Sleep(200);
    }
    public static void KeyVk(uint vk) {
        INPUT[] d = new INPUT[1]; d[0].type = 1; d[0].ki.wVk = (ushort)vk;
        d[0].ki.wScan = (ushort)MapVirtualKey(vk, 0); d[0].ki.dwFlags = 0;
        SendInput(1, d, Marshal.SizeOf(typeof(INPUT)));
        INPUT[] u = new INPUT[1]; u[0].type = 1; u[0].ki.wVk = (ushort)vk;
        u[0].ki.wScan = (ushort)MapVirtualKey(vk, 0); u[0].ki.dwFlags = 2;
        SendInput(1, u, Marshal.SizeOf(typeof(INPUT)));
        System.Threading.Thread.Sleep(30);
    }
    public static void TypeAsciiViaVk(string s) {
        // shift handling for uppercase letters
        foreach (char c in s) {
            bool upper = char.IsUpper(c);
            if (upper) KeyVk(0x10); // shift down
            KeyVk((uint)char.ToUpper(c));
            if (upper) KeyVk(0x10); // shift up
        }
    }
    public static bool ForceForeground(IntPtr h) {
        uint myT = GetCurrentThreadId(); uint tgtT = GetWindowThreadId(h);
        AttachThreadInput(myT, tgtT, true);
        bool ok = SetForegroundWindow(h);
        BringWindowToTop(h); SetActiveWindow(h);
        AttachThreadInput(myT, tgtT, false);
        return ok;
    }
}
'@
[T5W32]::SetProcessDPIAware() | Out-Null

# 1) 启动 notepad
$np = Start-Process notepad.exe -PassThru
Start-Sleep -Seconds 3
$np.Refresh()
$hwnd = $np.MainWindowHandle
if ($hwnd -eq [IntPtr]::Zero) { throw "NOTEPAD_NO_WINDOW" }

# 2) 前台确认（Alt + 循环）
[T5W32]::AltTap()
$fgOk = $false
for ($i = 0; $i -lt 25; $i++) {
    [void][T5W32]::ForceForeground($hwnd)
    Start-Sleep -Milliseconds 300
    if ([T5W32]::GetForegroundWindow() -eq $hwnd) { $fgOk = $true; break }
}
Write-Output "notepad_fg=$fgOk fg=$([T5W32]::GetForegroundWindow()) hwnd=$hwnd"

# 3) 原生 Edit 子控件文本
function Get-EditText([IntPtr]$parent) {
    $script:found = ""
    $cb = [T5W32+EnumProc]{ param($h, $l)
        $sb = New-Object System.Text.StringBuilder 512
        [void][T5W32]::GetWindowText($h, $sb, 512)
        if ($sb.Length -gt 0) { $script:found = $sb.ToString() }
        return $true
    }
    [void][T5W32]::EnumChildWindows($parent, $cb, [IntPtr]::Zero)
    return $script:found
}
Write-Output "edit_before='$(Get-EditText $hwnd)'"

# 4) 直接发送 "hello" 通过两种路径
# 路径 1：keybd_event VK 扫描码（不经 IME）—— 字母的 VK 码 = 大写 ASCII
foreach ($c in "hello".ToCharArray()) {
    $vk = [uint][int][char]::ToUpper($c)
    [T5W32]::KeyVk($vk)
}
Start-Sleep -Milliseconds 800
Write-Output "edit_after_vk='$(Get-EditText $hwnd)'"

# 5) 追加路径 2：unicode scan（KEYEVENTF_UNICODE）
Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
public class T5U {
    [StructLayout(LayoutKind.Sequential)] public struct KEYBDINPUT { public ushort wVk; public ushort wScan; public uint dwFlags; public uint time; public UIntPtr dwExtraInfo; }
    [StructLayout(LayoutKind.Sequential)] public struct INPUT { public uint type; public KEYBDINPUT ki; }
    [DllImport("user32.dll")] public static extern uint SendInput(uint n, INPUT[] ins, int size);
    public static void TypeUnicode(string s) {
        foreach (char c in s) {
            INPUT[] d = new INPUT[1]; d[0].type = 1; d[0].ki.wVk = 0; d[0].ki.wScan = (ushort)c; d[0].ki.dwFlags = 4;
            SendInput(1, d, Marshal.SizeOf(typeof(INPUT)));
            INPUT[] u = new INPUT[1]; u[0].type = 1; u[0].ki.wVk = 0; u[0].ki.wScan = (ushort)c; u[0].ki.dwFlags = 6;
            SendInput(1, u, Marshal.SizeOf(typeof(INPUT)));
            System.Threading.Thread.Sleep(30);
        }
    }
}
'@
[T5U]::TypeUnicode("-uni")
Start-Sleep -Milliseconds 800
Write-Output "edit_after_unicode='$(Get-EditText $hwnd)'"

Stop-Process -Id $np.Id -Force -ErrorAction SilentlyContinue
exit 0