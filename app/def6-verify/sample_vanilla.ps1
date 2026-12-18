# DEF-06 原版像素采样（R11）：量化原版布局/配色基准
# 采样点按"窗口相对坐标"给出（原版截图 1216x808 已拉取）
$ErrorActionPreference = "Stop"
Add-Type -AssemblyName System.Drawing
$In = "C:\Users\28446\Documents\Craft Anything\todaycn\app\def6-verify\E-030-original-home.png"
$src = [System.Drawing.Bitmap]::FromFile($In)
Write-Host "src=$($src.Width)x$($src.Height)"
function Px([double]$fx,[double]$fy,[string]$label){
    $x=[int]($src.Width*$fx); $y=[int]($src.Height*$fy)
    if($x -lt 0){$x=0}; if($y -lt 0){$y=0}
    if($x -ge $src.Width){$x=$src.Width-1}; if($y -ge $src.Height){$y=$src.Height-1}
    $c=$src.GetPixel($x,$y)
    Write-Host ("{0,-28} ({1,4},{2,4}) -> #{3:X2}{4:X2}{5:X2}" -f $label,$x,$y,$c.R,$c.G,$c.B)
}
# 顶部/渐变天
Px 0.02 0.03 "top-left sky 026,024"
Px 0.50 0.02 "top-center sky 608,016"
Px 0.95 0.05 "top-right sky 1155,040"
Px 0.50 0.10 "mid-band y=081"
Px 0.02 0.12 "left-band y=097"
# 左栏对话区
Px 0.05 0.35 "rail-mid 061,283"
Px 0.28 0.35 "rail-right-edge 340,283"
# 底部 composer 区
Px 0.10 0.91 "composer-bg 122,735"
Px 0.05 0.94 "composer-left 061,759"
Px 0.20 0.94 "composer-input 243,759"
Px 0.28 0.94 "composer-btn-zone 340,759"
Px 0.15 0.93 "composer-mid 182,751"
# 右侧内容区
Px 0.40 0.20 "content-card-top 486,162"
Px 0.60 0.35 "content-mid 730,283"
Px 0.90 0.90 "content-bottom 1094,727"
# 分隔线位置探测：左栏/内容区分界（x 480 附近列采样）
Write-Host "--- divider probe (row y~500): x=365..520 step20 ---"
for($x=365;$x -le 520;$x+=20){
    $c=$src.GetPixel($x,500)
    Write-Host ("x={0,4} -> #{1:X2}{2:X2}{3:X2}" -f $x,$c.R,$c.G,$c.B)
}
$src.Dispose()
Write-Host "DONE"