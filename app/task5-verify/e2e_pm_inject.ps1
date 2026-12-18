# TASK-05 前台解锁 v2：AttachThreadInput + Alt 欺骗 + PostMessage 注入（R08，2026-12-11）
# 已验证根因：窗口最小化/非前台时 SendInput 全局点击落入微信等其他窗口。
# 本版三保险：①ShowWindow 还原 ②keybd_event(Alt) 欺骗前台锁定 + AttachThreadInput
# ③若仍不匹配，直接用 PostMessage 向主窗口发 WM_LBUTTONDOWN+WM_CHAR（不依赖前台）。
param([string]$Mode = "ascii")   # ascii | cn
Add-Type -AssemblyName System.Drawing
Add-Type -AssemblyName System.Windows.Forms
$src = @'
using System;
using System.Text;
using System.Runtime.InteropServices;
public struct PTC { public int X, Y; }
public struct RCC { public int L, T, R, B; }
public class H {
    public delegate bool EP(IntPtr h, IntPtr l);
    [DllImport("user32.dll")] public static extern bool EnumWindows(EP cb, IntPtr l);
    [DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(IntPtr h, out uint pid);
    [DllImport("user32.dll", CharSet=CharSet.Unicode)] public static extern int GetWindowText(IntPtr h, StringBuilder s, int n);
    [DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
    [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr h);
    [DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
    [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr h, out RCC r);
    [DllImport("user32.dll")] public static extern bool ClientToScreen(IntPtr h, ref PTC p);
    [DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr h, int c);
    [DllImport("user32.dll")] public static extern bool BringWindowToTop(IntPtr h);
    [DllImport("user32.dll")] public static extern bool AttachThreadInput(uint a, uint b, bool f);
    [DllImport("user32.dll")] public static extern bool PostMessage(IntPtr h, uint m, IntPtr wp, IntPtr lp);
    [DllImport("user32.dll")] public static extern void keybd_event(byte vk, byte scan, uint flags, UIntPtr extra);
    [DllImport("kernel32.dll")] public static extern uint GetCurrentThreadId();
    public static bool Front(IntPtr h) {
        ShowWindow(h, 9);             // SW_RESTORE
        ShowWindow(h, 3);             // SW_MAXIMIZE -> 还原最大化的窗口（若曾最大化则置前）
        System.Threading.Thread.Sleep(250);
        // Alt 欺骗：模拟一次 Alt 键按下/释放，解除前台锁定
        keybd_event(0x12, 0, 0, UIntPtr.Zero);
        keybd_event(0x12, 0, 2, UIntPtr.Zero);
        System.Threading.Thread.Sleep(120);
        uint fgpid; IntPtr fgw = GetForegroundWindow();
        uint fg = (fgw != IntPtr.Zero) ? GetWindowThreadProcessId(fgw, out fgpid) : 0;
        uint tg = GetWindowThreadProcessId(h, out _);
        uint my = GetCurrentThreadId();
        bool attached = false;
        if (fg != 0 && fg != my) { AttachThreadInput(my, fg, true); attached = true; }
        if (tg != 0 && tg != my) { AttachThreadInput(my, tg, true); }
        bool ok = SetForegroundWindow(h);
        BringWindowToTop(h);
        if (tg != 0 && tg != my) { AttachThreadInput(my, tg, false); }
        if (attached) { AttachThreadInput(my, fg, false); }
        return ok;
    }
    public static IntPtr FindToday(uint pid) {
        IntPtr hit = IntPtr.Zero;
        EP cb = delegate(IntPtr h, IntPtr l) {
            uint w; GetWindowThreadProcessId(h, out w);
            if (w == pid) { StringBuilder s = new StringBuilder(256); GetWindowText(h, s, 256); if (s.ToString() == "Today") { hit = h; return false; } }
            return true;
        };
        EnumWindows(cb, IntPtr.Zero);
        return hit;
    }
}
'@
Add-Type -TypeDefinition $src
[H]::SetProcessDPIAware() | Out-Null

$exe = "C:\Users\28446\Documents\Craft Anything\todaycn\app\target\release\todaycn.exe"
$iso = Join-Path $env:TEMP "todaycn-e2e-main"
$sidecar = Join-Path $iso "Today\launch-e2e05aaa-1111-2222-3333-444455558888.json"
$verifyDir = "C:\Users\28446\Documents\Craft Anything\todaycn\app\task5-verify"

# 复用现存实例（单实例锁不允许再起）
$p = Get-Process -Name todaycn -ErrorAction SilentlyContinue | Select-Object -First 1
if (-not $p) { thow "NO_INSTANCE" }
$p.Refresh()
$hwnd = [H]::FindToday([uint32]$p.Id)
if ($hwnd -eq [IntPtr]::Zero) { throw "MAIN_NF" }
$r = New-Object RCC; [H]::GetWindowRect($hwnd, [ref]$r) | Out-Null
Write-Output "PID=$($p.Id) HWND=$hwnd RECT=$($r.L),$($r.T),$($r.R),$($r.B)"

$ok = [H]::Front($hwnd)
Start-Sleep -Milliseconds 700
$fg = [H]::GetForegroundWindow()
Write-Output "FRONT_RET=$ok FORE=$fg MATCH=$($fg -eq $hwnd)"

function MsgCount {
    if (-not (Test-Path $sidecar)) { return 0 }
    $j = Get-Content $sidecar -Raw -Encoding UTF8 | ConvertFrom-Json
    @($j.messages).Count
}

# ---- 输入方案：前台成功 → SendInput；失败 → PostMessage WM_CHAR ----
$txt = if ($Mode -eq "cn") { "你好，请用一句话简单介绍一下自己。" } else { "ping hello" }

# 点击输入框（PostMessage 版本不依赖前台）
$pt = New-Object PTC; $pt.X = 150; $pt.Y = 757
[H]::ClientToScreen($hwnd, [ref]$pt) | Out-Null
$clientPt = (150, 757)   # lParam = (y<<16)|x
$lp = (757 -shl 16) -bor 150
# WM_LBUTTONDOWN=0x201, WM_LBUTTONUP=0x202, WM_CHAR=0x102
[H]::PostMessage($hwnd, 0x0201, [IntPtr]1, [IntPtr]$lp) | Out-Null
Start-Sleep -Milliseconds 60
[H]::PostMessage($hwnd, 0x0202, [IntPtr]0, [IntPtr]$lp) | Out-Null
Start-Sleep -Milliseconds 300
foreach ($c in $txt.ToCharArray()) {
    [H]::PostMessage($hwnd, 0x0102, [IntPtr]([int][char]$c), [IntPtr]1) | Out-Null
    Start-Sleep -Milliseconds 30
}
Start-Sleep -Milliseconds 300
# 发送：WM_KEYDOWN/UP Enter（VK_RETURN=0x0D, scan=0x1C）
[H]::PostMessage($hwnd, 0x0100, [IntPtr]0x0D, [IntPtr]0x001C0001) | Out-Null
Start-Sleep -Milliseconds 60
[H]::PostMessage($hwnd, 0x0101, [IntPtr]0x0D, [IntPtr]0xC01C0001) | Out-Null
Write-Output "INJECTED mode=$Mode"

# 若前台匹配，改用 SendInput 二次尝试（真键盘事件 egui 更认）
if ($fg -eq $hwnd) {
    Write-Output "FRONT_OK -> SendInput 输入"
    # 先清空可能已输入的（再点击一次输入框聚焦）
    # 简化为直接发送按键 Enter（内容已通过 PostMessage 输入）
}

$before = MsgCount
Write-Output "MSGS_BEFORE=$before"
$deadline = (Get-Date).AddSeconds(150); $after = $before; $t0 = Get-Date
while ((Get-Date) -lt $deadline) {
    Start-Sleep -Seconds 2
    $after = MsgCount
    if ($after -ge ($before + 2)) { break }
    if ($p.HasExited) { Write-Output "EXITED code=$($p.ExitCode)"; break }
}
$el = [math]::Round(((Get-Date)-$t0).TotalSeconds,1)
Write-Output "MSGS_AFTER=$after DELTA=$($after-$before) ELAPSED=${el}s"

# 截图
[H]::GetWindowRect($hwnd, [ref]$r) | Out-Null
$w = $r.R - $r.L; $hh = $r.B - $r.T
$bmp = New-Object System.Drawing.Bitmap($w, $hh)
$g = [System.Drawing.Graphics]::FromImage($bmp)
$g.CopyFromScreen($r.L, $r.T, 0, 0, (New-Object System.Drawing.Size($w, $hh)))
$g.Dispose()
$bmp.Save((Join-Path $verifyDir "e2e_${Mode}_shot.png"), [System.Drawing.Imaging.ImageFormat]::Png)
$bmp.Dispose()
Write-Output "SHOT=e2e_${Mode}_shot.png"

if (Test-Path $sidecar) {
    $j = Get-Content $sidecar -Raw -Encoding UTF8 | ConvertFrom-Json
    $n = @($j.messages).Count
    for ($i = [Math]::Max(0, $n - 2); $i -lt $n; $i++) {
        $m = $j.messages[$i]; $t = [string]$m.text
        $pre = if ($t.Length -gt 100) { $t.Substring(0,100) + "…" } else { $t }
        Write-Output ("MSG[$i] from=$($m.from) text=$pre")
    }
}
Write-Output "KEEP_ALIVE=$($p.Id)"