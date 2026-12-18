# DEF-06 原版 composer 精确采样：输入框/按钮几何（R11 复刻基准）
$ErrorActionPreference = "Stop"
Add-Type -AssemblyName System.Drawing
$bmp = [System.Drawing.Bitmap]::FromFile("C:\Users\28446\Documents\Craft Anything\todaycn\app\def6-verify\E-030-original-home.png")
Write-Host "orig=$($bmp.Width)x$($bmp.Height)  (窗口客户区，rail≈0..595)"
# 1) 底部区域逐行（y 640..807 step 13）在 x=60 处采样，看 composer 起始 y
Write-Host "--- column x=60, y 620..807 ---"
for($y=620;$y -lt 808;$y+=13){ $c=$bmp.GetPixel(60,$y); Write-Host ("y={0} #{1:X2}{2:X2}{3:X2}" -f $y,$c.R,$c.G,$c.B) }
# 2) 输入框行（找白色 #FBFBFA 带）水平扫描 x 10..595
Write-Host "--- dialogue box row probe y=740 (find #FBFBFA span) ---"
$seg=@(); $prev=$null;$start=-1
for($x=10;$x -lt 595;$x++){ $c=$bmp.GetPixel($x,740); $k=("{0:X2}{1:X2}{2:X2}" -f $c.R,$c.G,$c.B); if($k -ne $prev){ if($start -ge 0){$seg+="$start-$($x-1):$prev"}; $prev=$k;$start=$x } }
$seg+="595:$prev"
Write-Host ("y=740 x10..595 : {0}" -f ($seg -join ' | '))
# 3) 找按钮：底部区域蓝色系（±30）或绿色系
$minBx=9999;$maxBx=-1;$minBy=9999;$maxBy=-1;$cnt=0; $which=""
for($y=650;$y -lt $bmp.Height;$y++){ for($x=400;$x -lt 595;$x++){
    $c=$bmp.GetPixel($x,$y)
    $isBlue=([Math]::Abs($c.B-255) -le 45 -and $c.B -gt $c.R + 60)
    $isTeal=($c.G -gt $c.R -and $c.B -gt $c.R -and $c.G -lt 230)
    if($isBlue -or $isTeal){
        $cnt++; if($x -lt $minBx){$minBx=$x}; if($x -gt $maxBx){$maxBx=$x}; if($y -lt $minBy){$minBy=$y}; if($y -gt $maxBy){$maxBy=$y}
        if($isBlue){$which="blue"}else{$which=$which+"teal"}
    }
}}
if($cnt -gt 0){ Write-Host "BTN bbox x[$minBx..$maxBx] y[$minBy..$maxBy] cnt=$cnt ($which) w=$($maxBx-$minBx+1) h=$($maxBy-$minBy+1)" } else { Write-Host "BTN NOT FOUND x400..595" }
$bmp.Dispose()