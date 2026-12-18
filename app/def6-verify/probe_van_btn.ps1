# DEF-06 原版输入条右端按钮精确扫描（R11）
$ErrorActionPreference = "Stop"
Add-Type -AssemblyName System.Drawing
$bmp = [System.Drawing.Bitmap]::FromFile('C:\Users\28446\Documents\Craft Anything\todaycn\app\def6-verify\E-030-original-home.png')
Write-Host "orig=$($bmp.Width)x$($bmp.Height)"
# 1) 输入条垂直范围：x=300 列 y 700..808
$seg=@(); $prev=$null;$start=-1
for($y=690;$y -lt 808;$y++){ $c=$bmp.GetPixel(300,$y); $k=("{0:X2}{1:X2}{2:X2}" -f $c.R,$c.G,$c.B); if($k -ne $prev){ if($start -ge 0){$seg+="$start-$($y-1):$prev"}; $prev=$k;$start=$y } }
$seg+="808:$prev"
Write-Host "x=300 y690..807 : $($seg -join ' | ')"
# 2) 右端按钮：多行 y=750/758/766/774, x 480..595，找非 FBFBFA/F1F1F0/F*F*F* 色（即按钮/图标色）
foreach($yy in @(750,758,766,774)){
    $hits=@()
    for($x=480;$x -lt 595;$x++){
        $c=$bmp.GetPixel($x,$yy)
        $r=$c.R;$g=$c.G;$b=$c.B
        # 按钮色判断：饱和度较高（max-min>40）
        $mx=[Math]::Max($r,[Math]::Max($g,$b)); $mn=[Math]::Min($r,[Math]::Min($g,$b))
        if(($mx-$mn) -gt 40 -and $b -gt $r){
            $hits += ("x{0}#{1:X2}{2:X2}{3:X2}" -f $x,$r,$g,$b)
        }
    }
    if($hits.Count -gt 0){ Write-Host "y=$yy colored: $($hits -join ' ')" } else { Write-Host "y=$yy no colored px" }
}
# 3) 输入条内是否还有图标（如 + 或表情）x 480..595 全行扫描 y 740..790 蓝色系 bbox
$minBx=9999;$maxBx=-1;$minBy=9999;$maxBy=-1;$cnt=0
for($y=740;$y -lt 792;$y++){ for($x=480;$x -lt 595;$x++){
    $c=$bmp.GetPixel($x,$y)
    if($c.B -gt $c.R + 40 -and $c.B -gt 150){ $cnt++; if($x -lt $minBx){$minBx=$x}; if($x -gt $maxBx){$maxBx=$x}; if($y -lt $minBy){$minBy=$y}; if($y -gt $maxBy){$maxBy=$y} }
}}
if($cnt -gt 0){ Write-Host "BLUEISH bbox x[$minBx..$maxBx] y[$minBy..$maxBy] cnt=$cnt" } else { Write-Host "no blueish in x480..595,y740..791" }
$bmp.Dispose()