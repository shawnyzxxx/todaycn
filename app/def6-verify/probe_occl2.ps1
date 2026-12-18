# DEF-06 精确遮挡探测 v2：细扫 composer 带（y∈[0.88,1.0]），逐列统计 rail 边 x=380 两侧颜色
$ErrorActionPreference = "Stop"
Add-Type -AssemblyName System.Drawing
$Img = "C:\Users\28446\Documents\Craft Anything\todaycn\app\def6-verify\mine-shot-tasks.png"
$bmp = [System.Drawing.Bitmap]::FromFile($Img)
$W = $bmp.Width; $H = $bmp.Height
Write-Host "img=$($W)x$($H)"
# 1) 蓝色发送按钮精确 bbox（纯蓝 C_ACCENT #007AFF 严阈值 ±12，限制 composer 带 y>0.85h）
$minBx=$W;$maxBx=-1;$minBy=$H;$maxBy=-1;$cnt=0
for ($y=[int]($H*0.85); $y -lt $H; $y++) { for ($x=0;$x -lt $W;$x++){
    $c=$bmp.GetPixel($x,$y)
    if ([Math]::Abs($c.R-0x00) -le 12 -and [Math]::Abs($c.G-0x7A) -le 12 -and [Math]::Abs($c.B-0xFF) -le 12){
        $cnt++; if($x -lt $minBx){$minBx=$x}; if($x -gt $maxBx){$maxBx=$x}
        if($y -lt $minBy){$minBy=$y}; if($y -gt $maxBy){$maxBy=$y}
    }
}}
Write-Host "SEND_BTN strict: cnt=$cnt x[$minBx..$maxBx] y[$minBy..$maxBy] (h=$($maxBy-$minBy+1))"
# 2) composer 带三行采样（y=0.90/0.93/0.96），输出 rail 边界 360..430 每 2px 颜色
foreach($fy in @(0.90,0.93,0.96)){
    $y=[int]($H*$fy); $line="y=$y : "
    for($x=360;$x -le 430;$x+=2){
        $c=$bmp.GetPixel($x,$y)
        $line += "x$x=#{0:X2}{1:X2}{2:X2} " -f $c.R,$c.G,$c.B
    }
    Write-Host $line
}
# 3) 垂直扫描 x=380 列：找出白色(#FFFFFF)像素的 y 区间（rail 右缘是否被内容侵入）
$whiteYs=@(); for($y=0;$y -lt $H;$y++){ $c=$bmp.GetPixel(380,$y); if($c.R -eq 255 -and $c.G -eq 255 -and $c.B -eq 255){$whiteYs+=$y} }
Write-Host "x=380: white pixels y-count=$($whiteYs.Count) range=$($whiteYs[0])..$($whiteYs[-1])"
# 4) 左侧 rail 内按钮左侧 y=0.90 行：x 0..360 颜色段
$y=[int]($H*0.90); $seg=@(); $prev=$null;$start=-1
for($x=0;$x -le 380;$x++){ $c=$bmp.GetPixel($x,$y); $k=("{0:X2}{1:X2}{2:X2}" -f $c.R,$c.G,$c.B)
    if($k -ne $prev){ if($start -ge 0){$seg+="$start-$($x-1):$prev"}; $prev=$k;$start=$x } }
$seg+="$start-380:$prev"
Write-Host "row@y=$y x0..380 : $($seg -join ' | ')"
$bmp.Dispose()