# TASK-05 诊断 v11：notepad 截图真值实验（前台 -> 物理点击 -> 键盘 -> 截图）
param(
    [string]$OutDir = "C:\Users\28446\Documents\Craft Anything\todaycn\app\task5-verify"
)
$ErrorActionPreference = "Stop"
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8
New-Item -ItemType Directory -Force -Path $OutDir | Out-Null
Add-Type -AssemblyName System.Drawing

Add-Type -TypeDefinition @'
using System;
using System.Text;
using System.Runtime.InteropServices;
public class T5W32 {
    [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr h, out RECT r);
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
    [DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(IntPtr h, out uint pid);
    [StructLayout(LayoutKind.Sequential)] public struct RECT { public int L, T, R, B; }
    public static uint GetWindowThreadId(IntPtr h) { uint pid; GetWindowThreadProcessId(h, out pid); return pid; }
    public static void Click(int x, int y) {
        SetCursorPos(x, y); System.Threading.Thread.Sleep(150);
        mouse_event(0x0002, 0, 0, 0, UIntPtr.Zero);
        System.Threading.Thread.Sleep(80);
        mouse_event(0x0004, 0, 0, 0, UIntPtr.Zero);
        System.Threading.Thread.Sleep(250);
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

function Save-RectToFile($l, $t, $r, $b, $path, $scale) {
    $w = $r - $l; $h = $b - $t
    if ($w -le 0 -or $h -le 0) { Write-Output "BAD_RECT"; return }
    $bmp = New-Object System.Drawing.Bitmap($w, $h)
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.CopyFromScreen($l, $t, 0, 0, (New-Object System.Drawing.Size($w, $h)))
    $g.Dispose()
    $out = [System.Drawing.Bitmap]::new([int]($w * $scale), [int]($h * $scale))
    $g2 = [System.Drawing.Graphics]::FromImage($out)
    $g2.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::NearestNeighbor
    $g2.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::Half
    $g2.DrawImage($bmp, 0, 0, $out.Width, $out.Height)
    $g2.Dispose(); $bmp.Dispose()
    $out.Save($path, [System.Drawing.Imaging.ImageFormat]::Png)
    $out.Dispose()
}

# 启动 notepad
$np = Start-Process notepad.exe -PassThru
Start-Sleep -Seconds 3
$np.Refresh()
$hwnd = $np.MainWindowHandle
if ($hwnd -eq [IntPtr]::Zero) { throw "NOTEPAD_NO_WINDOW" }
$fgOk = $false
for ($i = 0; $i -lt 25; $i++) {
    [void][T5W32]::ForceForeground($hwnd)
    Start-Sleep -Milliseconds 300
    if ([T5W32]::GetForegroundWindow() -eq $hwnd) { $fgOk = $true; break }
}
Write-Output "notepad_fg=$fgOk"
$r = New-Object T5W32+RECT
[void][T5W32]::GetWindowRect($hwnd, [ref]$r)
$stamp = Get-Date -Format "HHmmss"

# 基线截图（未输入）
Save-RectToFile $r.L $r.T $r.R $r.B (Join-Path $OutDir "task5_notepad_blank_$stamp.png") 1

# 物理点击编辑区（取窗口中心偏上）
$cx = [int](($r.L + $r.R)/2); $cy = [int](($r.T + $r.B)/2) - 20
[T5W32]::Click($cx, $cy)
Start-Sleep -Milliseconds 400

# keybd_event VK 输入字母 zebra123（VK 码 = 大写 ASCII）
function Send-Vk([uint32]$vk) {
    [T5W32]::KeyVk($vk)
}
Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
public class T5K {
    [StructLayout(LayoutKind.Sequential)] public struct KEYBDINPUT { public ushort wVk; public ushort wScan; public uint dwFlags; public uint time; public UIntPtr dwExtraInfo; }
    [StructLayout(LayoutKind.Sequential)] public struct INPUT { public uint type; public KEYBDINPUT ki; }
    [DllImport("user32.dll")] public static extern uint SendInput(uint n, INPUT[] ins, int size);
    [DllImport("user32.dll")] public static extern uint MapVirtualKey(uint c, uint t);
    public static void KeyVk(uint vk) {
        INPUT[] d = new INPUT[1]; d[0].type = 1; d[0].ki.wVk = (ushort)vk;
        d[0].ki.wScan = (ushort)MapVirtualKey(vk, 0); d[0].ki.dwFlags = 0;
        SendInput(1, d, Marshal.SizeOf(typeof(INPUT)));
        INPUT[] u = new INPUT[1]; u[0].type = 1; u[0].ki.wVk = (ushort)vk;
        u[0].ki.wScan = (ushort)MapVirtualKey(vk, 0); u[0].ki.dwFlags = 2;
        SendInput(1, u, Marshal.SizeOf(typeof(INPUT)));
        System.Threading.Thread.Sleep(40);
    }
    public static void ShiftUp() { KeyVk(0x10); }
}
'@
foreach ($c in "zebra123".ToCharArray()) {
    $vk = [uint32][int][char]::ToUpper($c)
    [T5K]::KeyVk($vk)
}
Start-Sleep -Milliseconds 1000

# 键入后截图
Save-RectToFile $r.L $r.T $r.R $r.B (Join-Path $OutDir "task5_notepad_typed_$stamp.png") 1
Write-Output "shots_saved blank/typed"

Stop-Process -Id $np.Id -Force -ErrorAction SilentlyContinue
exit 0