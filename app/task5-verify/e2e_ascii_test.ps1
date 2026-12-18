# TASK-05 前台修复 + ASCII 输入验证（R08，2026-12-11）
# 根因：窗口被最小化 + SetForegroundWindow 受前台锁定（ForegroundLockTimeout），
# 点击/键入全部落入微信等前台窗口。修复：SW_RESTORE + AttachThreadInput 强制前台，
# 先传 ASCII 消息验证链路通，再跑真实中文发送。
Add-Type -AssemblyName System.Drawing
Add-Type -AssemblyName System.Windows.Forms
Add-Type -TypeDefinition @"
using System;
using System.Text;
using System.Runtime.InteropServices;
public struct PT { public int X, Y; }
public struct RC { public int L, T, R, B; }
public struct MI { public int dx, dy; public uint mouseData, dwFlags, time; public UIntPtr dwExtraInfo; }
public struct KI { public ushort wVk, wScan; public uint dwFlags, time; public UIntPtr dwExtraInfo; }
[StructLayout(LayoutKind.Explicit)]
public struct IN {
    [FieldOffset(0)] public uint type;
    [FieldOffset(4)] public MI mi;
    [FieldOffset(4)] public KI ki;
}
public class G {
    public delegate bool EP(IntPtr h, IntPtr l);
    [DllImport("user32.dll")] public static extern bool EnumWindows(EP cb, IntPtr l);
    [DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(IntPtr h, out uint pid);
    [DllImport("user32.dll", CharSet=CharSet.Unicode)] public static extern int GetWindowText(IntPtr h, StringBuilder s, int n);
    [DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
    [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr h);
    [DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
    [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr h, out RC r);
    [DllImport("user32.dll")] public static extern bool ClientToScreen(IntPtr h, ref PT p);
    [DllImport("user32.dll")] public static extern uint SendInput(uint n, IN[] i, int s);
    [DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr h, int c);
    [DllImport("user32.dll")] public static extern bool BringWindowToTop(IntPtr h);
    [DllImport("user32.dll")] public static extern bool AttachThreadInput(uint a, uint b, bool f);
    [DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId2(IntPtr h);
    [DllImport("user32.dll")] public static extern uint GetCurrentThreadId2();
    [DllImport("user32.dll")] public static extern bool PostMessage(IntPtr h, uint m, IntPtr wp, IntPtr lp);
    [DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow2();
    public static int SW = 1920, SH = 1080;
    public static void Move(int x, int y) {
        IN[] m = new IN[1]; m[0].type = 0;
        m[0].mi.dx = x * 65535 / SW; m[0].mi.dy = y * 65535 / SH; m[0].mi.dwFlags = 0x8000;
        SendInput(1, m, Marshal.SizeOf(typeof(IN)));
    }
    public static void Down() { IN[] m = new IN[1]; m[0].type = 0; m[0].mi.dwFlags = 0x0002; SendInput(1, m, Marshal.SizeOf(typeof(IN))); }
    public static void Up()   { IN[] m = new IN[1]; m[0].type = 0; m[0].mi.dwFlags = 0x0004; SendInput(1, m, Marshal.SizeOf(typeof(IN))); }
    public static void Click(int x, int y) { Move(x,y); System.Threading.Thread.Sleep(120); Down(); System.Threading.Thread.Sleep(60); Up(); System.Threading.Thread.Sleep(150); }
    public static void KeyUni(char c) {
        IN[] k = new IN[2];
        k[0].type = 1; k[0].ki.wScan = (ushort)c; k[0].ki.dwFlags = 0x0004;
        k[1].type = 1; k[1].ki.wScan = (ushort)c; k[1].ki.dwFlags = 0x0006;
        SendInput(2, k, Marshal.SizeOf(typeof(IN)));
        System.Threading.Thread.Sleep(10);
    }
    public static void Enter() {
        IN[] k = new IN[2];
        k[0].type = 1; k[0].ki.wVk = 0x0D; k[0].ki.dwFlags = 0;
        k[1].type = 1; k[1].ki.wVk = 0x0D; k[1].ki.dwFlags = 2;
        SendInput(2, k, Marshal.SizeOf(typeof(IN)));
    }
    public static bool Front(IntPtr h) {
        if (!ShowWindow(h, 9)) { }
        System.Threading.Thread.Sleep(200);
        // 前台锁定破解：把当前线程 attach 到目标窗口线程后 SetForegroundWindow
        uint fg = GetWindowThreadProcessId(GetForegroundWindow2(), out _);
        uint tg = GetWindowThreadProcessId2(h);
        uint my = GetCurrentThreadId2();
        if (fg != my) AttachThreadInput(my, fg, true);
        AttachThreadInput(my, tg, true);
        bool ok = SetForegroundWindow(h);
        BringWindowToTop(h);
        AttachThreadInput(my, tg, false);
        if (fg != my) AttachThreadInput(my, fg, false);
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
"@
[G]::SetProcessDPIAware() | Out-Null
$sw = [System.Windows.Forms.Screen]::PrimaryScreen.Bounds.Width
$sh = [System.Windows.Forms.Screen]::PrimaryScreen.Bounds.Height
[G]::SW = $sw; [G]::SH = $sh

# ---- 全清 + 稳启动 ----
$exe = "C:\Users\28446\Documents\Craft Anything\todaycn\app\target\release\todaycn.exe"
$iso = Join-Path $env:TEMP "todaycn-e2e-main"
Get-Process -Name todaycn -ErrorAction SilentlyContinue | Stop-Process -Force
Start-Sleep -Milliseconds 800
$psi = New-Object System.Diagnostics.ProcessStartInfo
$psi.FileName = $exe
$psi.UseShellExecute = $false
$psi.Environment["LOCALAPPDATA"] = $iso
$psi.Environment["TODAY_LAUNCH"] = "e2e05aaa-1111-2222-3333-444455558888"
$p = [System.Diagnostics.Process]::Start($psi)

$hwnd = [IntPtr]::Zero; $rect = New-Object RC
for ($i = 0; $i -lt 80; $i++) {
    Start-Sleep -Milliseconds 250
    if (-not $p.HasExited) { $p.Refresh() }
    $h2 = [G]::FindToday([uint32]$p.Id)
    if ($h2 -ne [IntPtr]::Zero) {
        [G]::GetWindowRect($h2, [ref]$rect) | Out-Null
        $w = $rect.R - $rect.L; $hh = $rect.B - $rect.T
        if ($w -gt 800 -and $hh -gt 600) { $hwnd = $h2; break }
    }
}
if ($hwnd -eq [IntPtr]::Zero) { Write-Output "NO_WINDOW"; if (-not $p.HasExited) { $p.Kill() }; exit 2 }
Write-Output "PID=$($p.Id) HWND=$hwnd RECT=$($rect.L),$($rect.T),$($rect.R),$($rect.B)"

# ---- 强制前台 ----
$ok = [G]::Front($hwnd)
Start-Sleep -Milliseconds 600
$fg = [G]::GetForegroundWindow()
Write-Output "FRONT_RET=$ok FORE=$fg MATCH=$($fg -eq $hwnd)"

# ---- 输入框 ASCII 验证：点击 client(150,757) 输入 "ping" ----
$pt = New-Object PT; $pt.X = 150; $pt.Y = 757
[G]::ClientToScreen($hwnd, [ref]$pt) | Out-Null
Write-Output "INPUT_AT=$($pt.X),$($pt.Y)"
[G]::Click($pt.X, $pt.Y)
Start-Sleep -Milliseconds 400
foreach ($c in "ping".ToCharArray()) { [G]::KeyUni($c) }
Start-Sleep -Milliseconds 600
# 确认前台没跑
Write-Output "FORE_AFTER=$([G]::GetForegroundWindow()) MATCH2=$(([G]::GetForegroundWindow()) -eq $hwnd)"

# 截图输入框区域（client 100,735 → 380,795）
function Crop-Input([string]$path) {
    $r2 = New-Object RC
    [G]::GetWindowRect($hwnd, [ref]$r2) | Out-Null
    $bmp = New-Object System.Drawing.Bitmap(320, 70)
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.CopyFromScreen($r2.L + 8 + 100, $r2.T + 31 + 735, 0, 0, (New-Object System.Drawing.Size(320, 70)))
    $g.Dispose()
    $bmp.Save($path, [System.Drawing.Imaging.ImageFormat]::Png)
    $bmp.Dispose()
}
Crop-Input "C:\Users\28446\Documents\Craft Anything\todaycn\app\task5-verify\ascii_input_crop.png"
Write-Output "CROP ascii_input_crop.png"

# ---- 此时按 Enter 发送（ASCII 验证完整链路） ----
[G]::Enter()
Write-Output "ENTERED $(Get-Date -Format HH:mm:ss.fff)"

# 轮询 sidecar
$sidecar = Join-Path $iso "Today\launch-e2e05aaa-1111-2222-3333-444455558888.json"
function MsgCount {
    if (-not (Test-Path $sidecar)) { return 0 }
    $j = Get-Content $sidecar -Raw -Encoding UTF8 | ConvertFrom-Json
    @($j.messages).Count
}
$before = MsgCount
Write-Output "MSGS_BEFORE=$before"
$deadline = (Get-Date).AddSeconds(150); $after = $before
while ((Get-Date) -lt $deadline) {
    Start-Sleep -Seconds 2
    $after = MsgCount
    if ($after -ge ($before + 2)) { break }
    if ($p.HasExited) { Write-Output "EXITED code=$($p.ExitCode)"; break }
}
Write-Output "MSGS_AFTER=$after DELTA=$($after - $before)"

# 全窗口截图
$r3 = New-Object RC
[G]::GetWindowRect($hwnd, [ref]$r3) | Out-Null
$w = $r3.R - $r3.L; $hh = $r3.B - $r3.T
$bmp = New-Object System.Drawing.Bitmap($w, $hh)
$g = [System.Drawing.Graphics]::FromImage($bmp)
$g.CopyFromScreen($r3.L, $r3.T, 0, 0, (New-Object System.Drawing.Size($w, $hh)))
$g.Dispose()
$bmp.Save("C:\Users\28446\Documents\Craft Anything\todaycn\app\task5-verify\ascii_reply.png", [System.Drawing.Imaging.ImageFormat]::Png)
$bmp.Dispose()
Write-Output "SHOT ascii_reply.png"

if (Test-Path $sidecar) {
    $j = Get-Content $sidecar -Raw -Encoding UTF8 | ConvertFrom-Json
    $n = @($j.messages).Count
    for ($i = [Math]::Max(0, $n - 2); $i -lt $n; $i++) {
        $m = $j.messages[$i]; $t = [string]$m.text
        $pre = if ($t.Length -gt 100) { $t.Substring(0,100) + "…" } else { $t }
        Write-Output ("MSG[$i] from=$($m.from) text=$pre")
    }
}

# 留窗口在跑，后续 v4 中文发送
Write-Output "KEEP_ALIVE_PID=$($p.Id)"