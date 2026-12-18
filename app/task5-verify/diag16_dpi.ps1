# TASK-05 诊断 v16：DPI 检查 + notepad 不点击直接键盘注入（决定性键盘验证）
param(
    [string]$OutDir = "C:\Users\28446\Documents\Craft Anything\todaycn\app\task5-verify"
)
$ErrorActionPreference = "Stop"
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8
New-Item -ItemType Directory -Force -Path $OutDir | Out-Null
Add-Type -AssemblyName System.Drawing
Add-Type -AssemblyName System.Windows.Forms

# DPI 检查
Write-Output "primary_bounds=$([System.Windows.Forms.Screen]::PrimaryScreen.Bounds)"
Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
public class T5Dpi {
    [DllImport("user32.dll")] public static extern uint GetDpiForSystem();
    [DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
}
'@
Write-Output "dpi_system=$([T5Dpi]::GetDpiForSystem())"
[void][T5Dpi]::SetProcessDPIAware()
Write-Output "dpi_after_aware=$([T5Dpi]::GetDpiForSystem())"

Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
public class T5K {
    [StructLayout(LayoutKind.Sequential)] public struct KEYBDINPUT { public ushort wVk; public ushort wScan; public uint dwFlags; public uint time; public UIntPtr dwExtraInfo; }
    [StructLayout(LayoutKind.Sequential)] public struct INPUT { public uint type; public KEYBDINPUT ki; }
    [DllImport("user32.dll")] public static extern uint SendInput(uint n, INPUT[] ins, int size);
    [DllImport("user32.dll")] public static extern uint MapVirtualKey(uint c, uint t);
    [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr h);
    [DllImport("user32.dll")] public static extern bool BringWindowToTop(IntPtr h);
    [DllImport("user32.dll")] public static extern bool SetActiveWindow(IntPtr h);
    [DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
    [DllImport("user32.dll")] public static extern bool AttachThreadInput(uint a, uint b, bool attach);
    [DllImport("kernel32.dll")] public static extern uint GetCurrentThreadId();
    [DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(IntPtr h, out uint pid);
    public static uint GetWindowThreadId(IntPtr h) { uint pid; GetWindowThreadProcessId(h, out pid); return pid; }
    public static bool ForceForeground(IntPtr h) {
        uint myT = GetCurrentThreadId(); uint tgtT = GetWindowThreadId(h);
        AttachThreadInput(myT, tgtT, true);
        bool ok = SetForegroundWindow(h);
        BringWindowToTop(h); SetActiveWindow(h);
        AttachThreadInput(myT, tgtT, false);
        return ok;
    }
    public static void KeyVk(uint vk) {
        INPUT[] d = new INPUT[1]; d[0].type = 1; d[0].ki.wVk = (ushort)vk;
        d[0].ki.wScan = (ushort)MapVirtualKey(vk, 0); d[0].ki.dwFlags = 0;
        SendInput(1, d, Marshal.SizeOf(typeof(INPUT)));
        INPUT[] u = new INPUT[1]; u[0].type = 1; u[0].ki.wVk = (ushort)vk;
        u[0].ki.wScan = (ushort)MapVirtualKey(vk, 0); u[0].ki.dwFlags = 2;
        SendInput(1, u, Marshal.SizeOf(typeof(INPUT)));
        System.Threading.Thread.Sleep(40);
    }
}
'@

# notepad：不点击，直接前台 + 打字
$np = Start-Process notepad.exe -PassThru
Start-Sleep -Seconds 3
$np.Refresh()
$hwnd = $np.MainWindowHandle
$fgWait = $false
for ($i = 0; $i -lt 20; $i++) {
    [void][T5K]::ForceForeground($hwnd)
    Start-Sleep -Milliseconds 300
    if ([T5K]::GetForegroundWindow() -eq $hwnd) { $fgWait = $true; break }
}
Write-Output "notepad_fg=$fgWait"
Start-Sleep -Milliseconds 800
foreach ($c in "keyboard-works-42".ToCharArray()) {
    $vk = [uint](([int][char]::ToUpper($c)) - 55) # hack placeholder, replaced below
}
# 直接用 VK 码发送（大写字母 ASCII 就是 VK 值，数字同理）
$map = @{}
foreach ($ch in "keyboard-works-42".ToCharArray()) {
    if ($ch -eq '-') { $vk = 0xBD }
    elseif ($ch -ge '0' -and $ch -le '9') { $vk = [uint][int]$ch }
    else { $vk = [uint][int][char]::ToUpper($ch) }
    [T5K]::KeyVk($vk)
}
Start-Sleep -Milliseconds 1000

$r = New-Object System.Drawing.Rectangle(0,0,0,0)
Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
public class T5R {
    [StructLayout(LayoutKind.Sequential)] public struct RECT { public int L, T, R, B; }
    [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr h, out RECT r);
}
'@
$rr = New-Object T5R+RECT
[void][T5R]::GetWindowRect($hwnd, [ref]$rr)
$stamp = Get-Date -Format "HHmmss"
$shot = Join-Path $OutDir "task5_diag16_notepad_$stamp.png"
$bmp = New-Object System.Drawing.Bitmap(($rr.R-$rr.L), ($rr.B-$rr.T))
$g = [System.Drawing.Graphics]::FromImage($bmp)
$g.CopyFromScreen($rr.L, $rr.T, 0, 0, (New-Object System.Drawing.Size(($rr.R-$rr.L), ($rr.B-$rr.T))))
$g.Dispose(); $bmp.Save($shot, [System.Drawing.Imaging.ImageFormat]::Png); $bmp.Dispose()
Write-Output "shot=$shot rect=($($rr.L),$($rr.T),$($rr.R),$($rr.B))"
Stop-Process -Id $np.Id -Force -ErrorAction SilentlyContinue
exit 0