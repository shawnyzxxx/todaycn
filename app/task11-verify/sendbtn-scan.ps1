# TASK-11 发送按钮像素验证（R08，2026-12-17）
# 沿用 E-030 方法：扫描 C_ACCENT 蓝色圆按钮像素簇，输出 bbox / 宽高比 / 右缘。
# DEF-06 纪律：发送按钮完整圆，右缘 <= 372（rail 右界 380 - 8 右侧 space）。
param(
    [string]$Png = "C:\Users\28446\Documents\Craft Anything\todaycn\app\task11-verify\z0_native.png",
    [string]$Out = "C:\Users\28446\Documents\Craft Anything\todaycn\app\task11-verify\sendbtn_scan.txt"
)
Add-Type -AssemblyName System.Drawing
$bmp = [System.Drawing.Bitmap]::FromFile($Png)
$w = $bmp.Width; $h = $bmp.Height
$minX = 99999; $maxX = -1; $minY = 99999; $maxY = -1; $cnt = 0
for ($y = 0; $y -lt $h; $y++) {
    for ($x = 0; $x -lt $w; $x++) {
        $p = $bmp.GetPixel($x, $y)
        # C_ACCENT 强调蓝（main.rs C_ACCENT），允许轻微抗锯齿偏差
        if ($p.B -gt 200 -and $p.B -gt ($p.R + 60) -and $p.B -gt ($p.G + 40) -and $p.A -gt 128) {
            $cnt++
            if ($x -lt $minX) { $minX = $x }; if ($x -gt $maxX) { $maxX = $x }
            if ($y -lt $minY) { $minY = $y }; if ($y -gt $maxY) { $maxY = $y }
        }
    }
}
$bmp.Dispose()
$bw = $maxX - $minX + 1; $bh = $maxY - $minY + 1
$ratio = if ($bh -gt 0) { [math]::Round($bw / $bh, 3) } else { 0 }
$verdict = if ($cnt -gt 0 -and $ratio -ge 0.95 -and $ratio -le 1.05 -and $maxX -le 372) { "PASS" } else { "FAIL" }
$lines = @(
    "send-btn pixel scan (E-030 method)",
    "png=$Png size=${w}x${h}",
    "accent_blue_cnt=$cnt",
    "bbox x[$minX..$maxX] y[$minY..$maxY] w=$bw h=$bh ratio=$ratio",
    "right_edge=$maxX (criterion <= 372)",
    "verdict=$verdict"
)
Set-Content -Path $Out -Value $lines -Encoding UTF8
$lines | ForEach-Object { Write-Host $_ }