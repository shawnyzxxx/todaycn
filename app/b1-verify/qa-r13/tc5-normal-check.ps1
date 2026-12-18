# TC5 normal mode verification - check if image renders in normal eframe mode
param(
    [string]$AppExe = "C:\Users\28446\Documents\Craft Anything\todaycn\app\target\release\todaycn.exe"
)

$ErrorActionPreference = 'Continue'
$isoDir = "$env:TEMP\todaycn-tc5-normal"
$dataDir = "$isoDir\Today"
$outDir = "$isoDir\evidence"
Remove-Item -Recurse -Force $isoDir -ErrorAction SilentlyContinue
New-Item -ItemType Directory -Force -Path $outDir, $dataDir, "$dataDir\attachments" | Out-Null

# 创建测试图片
Add-Type -AssemblyName System.Drawing
$testPng = "$dataDir\attachments\paste-test-qa.png"
$bmp = New-Object System.Drawing.Bitmap 80, 60
$g = [System.Drawing.Graphics]::FromImage($bmp)
$g.Clear([System.Drawing.Color]::FromArgb(255, 255, 100, 0))  # #FF6400
$penW = [System.Drawing.Pen]::new([System.Drawing.Color]::White, 4)
$g.DrawLine($penW, 0, 0, 79, 59)
$g.DrawLine($penW, 79, 0, 0, 59)
$penW.Dispose(); $g.Dispose()
$bmp.Save($testPng, [System.Drawing.Imaging.ImageFormat]::Png)
$bmp.Dispose()

# 创建 sidecar
$launchId = "normal-" + (Get-Date -Format 'HHmmss')
$sidecar = @{
    settings = @{ base_url="https://api.openai.com/v1"; api_key=""; model="gpt-4o-mini"; profile_name="我"; agent_name="Shawn" }
    messages = @(
        @{ from="User"; text="QA_NORMAL_TEXT"; like=0 }
        @{ from="User"; text=""; image=@{ path=$testPng; w=80; h=60 }; like=0 }
    )
    tasks=@(); memories=@(); profile_about=""
    window=@{ inner_size=@(1195.0,799.0); outer_pos=@(208.0,208.0) }
}
$sidecar | ConvertTo-Json -Depth 10 | Set-Content "$dataDir\launch-$launchId.json" -Encoding UTF8

$env:LOCALAPPDATA = $isoDir
$env:TODAY_LAUNCH = $launchId

# Start in normal mode, wait for window, screenshot, kill
Write-Output "启动正常模式..."
$proc = Start-Process -FilePath $AppExe -PassThru
Start-Sleep -Seconds 3

# Find + screenshot
Add-Type @'
using System;
using System.Collections.Generic;
using System.Drawing;
using System.Runtime.InteropServices;
using System.Text;
public class NormShot {
    [DllImport("user32.dll")] public static extern bool EnumWindows(EnumWinProc lpEnumFunc, IntPtr lParam);
    [DllImport("user32.dll")] public static extern int GetWindowText(IntPtr hWnd, StringBuilder lpString, int nMaxCount);
    [DllImport("user32.dll")] public static extern int GetWindowTextLength(IntPtr hWnd);
    [DllImport("user32.dll")] public static extern bool IsWindowVisible(IntPtr hWnd);
    [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr hWnd, out RECT lpRect);
    public delegate bool EnumWinProc(IntPtr hWnd, IntPtr lParam);
    [StructLayout(LayoutKind.Sequential)] public struct RECT { public int Left, Top, Right, Bottom; }
    
    public static IntPtr FindToday() {
        IntPtr result = IntPtr.Zero;
        EnumWindows((hWnd, lParam) => {
            int len = GetWindowTextLength(hWnd);
            if (len > 0) {
                var sb = new StringBuilder(len + 1);
                GetWindowText(hWnd, sb, sb.Capacity);
                if (sb.ToString().Contains("Today") && IsWindowVisible(hWnd)) {
                    result = hWnd;
                    return false;
                }
            }
            return true;
        }, IntPtr.Zero);
        return result;
    }
}
'@

$h = [NormShot]::FindToday()
if ($h -ne [IntPtr]::Zero) {
    $rect = New-Object NormShot+RECT
    [NormShot]::GetWindowRect($h, [ref]$rect)
    $w = $rect.Right - $rect.Left; $h2 = $rect.Bottom - $rect.Top
    if ($w -gt 100 -and $h2 -gt 100) {
        $shot = New-Object System.Drawing.Bitmap $w, $h2
        $gShot = [System.Drawing.Graphics]::FromImage($shot)
        $gShot.CopyFromScreen($rect.Left, $rect.Top, 0, 0, (New-Object System.Drawing.Size $w, $h2))
        $gShot.Dispose()
        $shotPath = "$outDir\normal-screenshot.png"
        $shot.Save($shotPath, [System.Drawing.Imaging.ImageFormat]::Png)
        $shot.Dispose()
        Write-Output "正常模式截图: $shotPath ($((Get-Item $shotPath).Length)B ${w}×${h2})"
        
        # 像素分析
        $bmp2 = [System.Drawing.Bitmap]::FromFile($shotPath)
        $orange=0; $blue=0
        for ($y=0; $y -lt $bmp2.Height; $y+=2) {
            for ($x=60; $x -lt 380; $x+=2) {
                $px = $bmp2.GetPixel($x,$y)
                if ($px.R -gt 200 -and $px.G -gt 70 -and $px.G -lt 140 -and $px.B -lt 60) { $orange++ }
                if ($px.R -gt 210 -and $px.R -lt 245 -and $px.G -gt 220 -and $px.G -lt 255 -and $px.B -gt 230) { $blue++ }
            }
        }
        $bmp2.Dispose()
        Write-Output "橙色像素: $orange"
        Write-Output "浅蓝气泡像素: $blue"
        Write-Output "VERDICT: $(if($orange -gt 100){'✅ 正常模式图片渲染成功'}else{'⚠️ 正常模式也未渲染图片'})"
    }
} else {
    Write-Output "⚠️ 未找到 Today 窗口"
}

if (-not $proc.HasExited) { $proc.Kill(); Start-Sleep 1 }
Write-Output "完成"