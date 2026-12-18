# DEF-06 修复后像素测量（R07 接管验证，2026-12-11）
# 基于 probe_occl2.ps1 逻辑，路径参数化，目标图 = 修复后 mine-after-tasks.png
$ErrorActionPreference = "Stop"
Add-Type -AssemblyName System.Drawing
$Img = "C:\Users\28446\Documents\Craft Anything\todaycn\app\def6-verify\mine-after-tasks.png"
$bmp = [System.Drawing.Bitmap]::FromFile($Img)
$W = $bmp.Width; $H = $bmp.Height
Write-Host "img=$($W)x$($H)"
# 1) 蓝色发送按钮严格 bbox（#007AFF 容差 12，composer 带 y>0.85h）
$minBx=$W;$maxBx=-1;$minBy=$H;$maxBy=-1;$cnt=0
for ($y=[int]($H*0.85); $y -lt $H; $y++) { for ($x=0;$x -lt $W;$x++){
    $c=$bmp.GetPixel($x,$y)
    if ([Math]::Abs($c.R-0x00) -le 12 -and [Math]::Abs($c.G-0x7A) -le 12 -and [Math]::Abs($c.B-0xFF) -le 12){
        $cnt++; if($x -lt $minBx){$minBx=$x}; if($x -gt $maxBx){$maxBx=$x}
        if($y -lt $minBy){$minBy=$y}; if($y -gt $maxBy){$maxBy=$y}
    }
}}
Write-Host "SEND_BTN strict: cnt=$cnt x[$minBx..$maxBx] y[$minBy..$maxBy] (w=$($maxBx-$minBx+1), h=$($maxBy-$minBy+1))"
# 2) 逐行检查按钮所在 x 区间内是否有被中央面板截断（每行右缘连续性）
$trunc=@(); for($y=$minBy;$y -le $maxBy;$y++){ $mx=-1; for($x=$minBx;$x -le ($maxBx+40);$x++){ $c=$bmp.GetPixel($x,$y); if([Math]::Abs($c.R-0) -le 12 -and [Math]::Abs($c.G-0x7A) -le 12 -and [Math]::Abs($c.B-0xFF) -le 12){ if($x -gt $mx){$mx=$x} } }; if($mx -ge 0 -and $mx -eq $maxBx -and $y -lt $maxBy){ $trunc += "$y" } }
if($trunc.Count -gt 0){ Write-Host "TRUNCATED rows(right=bbox max_x, clipped): count=$($trunc.Count) rows=$($trunc[0])..$($trunc[-1])" } else { Write-Host "TRUNCATED rows: 0 (no hard clip at bbox r_edge)" }
# 3) composer 带三行采样（x 356..430），观察 rail 右缘与中央面板边界
foreach($fy in @(0.90,0.93,0.96)){
    $y=[int]($H*$fy); $line="y=$y : "
    for($x=356;$x -le 430;$x+=3){
        $c=$bmp.GetPixel($x,$y)
        $line += "x$x=#{0:X2}{1:X2}{2:X2} " -f $c.R,$c.G,$c.B
    }
    Write-Host $line
}
# 4) x=380 竖列：白色像素区间（rail 右缘是否被中央面板盖住）
$whiteYs=@(); for($y=0;$y -lt $H;$y++){ $c=$bmp.GetPixel(380,$y); if($c.R -eq 255 -and $c.G -eq 255 -and $c.B -eq 255){$whiteYs+=$y} }
Write-Host "x=380: white y-count=$($whiteYs.Count) range=$($whiteYs[0])..$($whiteYs[-1])"
# 5) 按钮 4x zoom 右缘区域另存参考
$bmp.Dispose()