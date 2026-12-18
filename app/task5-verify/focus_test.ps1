# TASK-05 焦点验证：确认主窗口前台 + 输入框点击是否真正获得焦点（R08）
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
public class F {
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
    [DllImport("user32.dll")] public static extern bool IsIconic(IntPtr h);
    [DllImport("user32.dll")] public static extern bool IsWindowVisible(IntPtr h);
    public static int SW = 1920, SH = 1080;
    public static void Move(int x, int y) {
        IN[] m = new IN[1]; m[0].type = 0;
        m[0].mi.dx = x * 65535 / SW; m[0].mi.dy = y * 65535 / SH; m[0].mi.dwFlags = 0x8000;
        SendInput(1, m, Marshal.SizeOf(typeof(IN)));
    }
    public static void Down() { IN[] m = new IN[1]; m[0].type = 0; m[0].mi.dwFlags = 0x0002; SendInput(1, m, Marshal.SizeOf(typeof(IN))); }
    public static void Up()   { IN[] m = new IN[1]; m[0].type = 0; m[0].mi.dwFlags = 0x0004; SendInput(1, m, Marshal.SizeOf(typeof(IN))); }
    public static void Click(int x, int y) { Move(x,y); System.Threading.Thread.Sleep(120); Down(); System.Threading.Thread.Sleep(60); Up(); System.Threading.Thread.Sleep(150); }
    public static void Key(char c) {
        IN[] k = new IN[2];
        k[0].type = 1; k[0].ki.wScan = (ushort)c; k[0].ki.dwFlags = 0x0004;
        k[1].type = 1; k[1].ki.wScan = (ushort)c; k[1].ki.dwFlags = 0x0006;
        SendInput(2, k, Marshal.SizeOf(typeof(IN)));
    }
    public static void Enter() {
        IN[] k = new IN[2];
        k[0].type = 1; k[0].ki.wVk = 0x0D; k[0].ki.dwFlags = 0;
        k[1].type = 1; k[1].ki.wVk = 0x0D; k[1].ki.dwFlags = 2;
        SendInput(2, k, Marshal.SizeOf(typeof(IN)));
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
[F]::SetProcessDPIAware() | Out-Null
$sw = [System.Windows.Forms.Screen]::PrimaryScreen.Bounds.Width
$sh = [System.Windows.Forms.Screen]::PrimaryScreen.Bounds.Height
[F]::SW = $sw; [F]::SH = $sh

# 复用现有实例
$p = Get-Process -Name todaycn -ErrorAction SilentlyContinue | Select-Object -First 1
if (-not $p) { throw "NO_INSTANCE" }
$p.Refresh()
$hwnd = [F]::FindToday([uint32]$p.Id)
Write-Output "PID=$($p.Id) HWND=$hwnd iconic=$([F]::IsIconic($hwnd)) visible=$([F]::IsWindowVisible($hwnd))"

[F]::ShowWindow($hwnd, 9) | Out-Null   # SW_RESTORE
Start-Sleep -Milliseconds 300
[F]::SetForegroundWindow($hwnd) | Out-Null
Start-Sleep -Milliseconds 500
$fg = [F]::GetForegroundWindow()
Write-Output "FORE=$fg (want $hwnd) MATCH=$($fg -eq $hwnd)"

$r = New-Object RC
[F]::GetWindowRect($hwnd, [ref]$r) | Out-Null
Write-Output "RECT=$($r.L),$($r.T),$($r.R),$($r.B)"

# 打印第一个激活窗口标题（看看谁抢了前台）
$t2 = (Get-Process | Where-Object { $_.MainWindowHandle -eq $fg -and $_.MainWindowTitle } | Select-Object -First 1)
if ($t2) { Write-Output "FORE_TITLE='$($t2.MainWindowTitle)'" }

# 点击输入框 client(150,757) 并输入 ASCII "ping"，再截图对比
$pt = New-Object PT; $pt.X = 150; $pt.Y = 757
[F]::ClientToScreen($hwnd, [ref]$pt) | Out-Null
Write-Output "INPUT_AT=$($pt.X),$($pt.Y)"
[F]::Click($pt.X, $pt.Y)
Start-Sleep -Milliseconds 400
foreach ($c in "ping".ToCharArray()) { [F]::Key($c); Start-Sleep -Milliseconds 40 }
Start-Sleep -Milliseconds 500

# 截图输入框行区域（client x100..380, y735..785）前后对比
function Crop-Typed([string]$path) {
    $rect = New-Object RC
    [F]::GetWindowRect($hwnd, [ref]$rect) | Out-Null
    $bmp = New-Object System.Drawing.Bitmap(300, 60)
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.CopyFromScreen($rect.L + 8 + 100, $rect.T + 31 + 735, 0, 0, (New-Object System.Drawing.Size(300, 60)))
    $g.Dispose()
    $bmp.Save($path, [System.Drawing.Imaging.ImageFormat]::Png)
    $bmp.Dispose()
}
Crop-Typed "C:\Users\28446\Documents\Craft Anything\todaycn\app\task5-verify\focus_input_crop.png"
Write-Output "CROPPED focus_input_crop.png"