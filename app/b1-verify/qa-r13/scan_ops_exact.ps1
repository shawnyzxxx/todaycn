# 精确扫描操作行 y 93..102 暗像素列分组 —— 读取五按钮文字边界
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing
$bmp = New-Object System.Drawing.Bitmap('C:\Users\28446\Documents\Craft Anything\todaycn\app\b1-verify\qa-r13\qa_seed_window.png')
$cols = @{}
for ($y = 93; $y -lt 103; $y++) {
  for ($x = 60; $x -lt 380; $x++) {
    $px = $bmp.GetPixel($x, $y)
    $lum = 0.299*$px.R + 0.587*$px.G + 0.114*$px.B
    if ($lum -lt 150) { $cols[$x] = $true }
  }
}
# 行渲染 0/1 串
$line = ""
for ($x = 60; $x -lt 380; $x++) { $line += if ($cols.ContainsKey($x)) { '1' } else { '0' } }
Write-Output "BITMAP(x=60..379):"
Write-Output $line
# 分组
$xs = ($cols.Keys | Sort-Object)
$cl = @(); $cur = $null
foreach ($x in $xs) {
  if ($null -eq $cur) { $cur = @($x,$x) }
  elseif ($x -le $cur[1]+2) { $cur[1] = $x }
  else { $cl += ,@($cur[0],$cur[1]); $cur = @($x,$x) }
}
if ($cur) { $cl += ,@($cur[0],$cur[1]) }
$i = 0
foreach ($c in $cl) {
  $i++
  $cx = [math]::Round(($c[0]+$c[1])/2, 1)
  Write-Output ("CLUSTER$i x=$($c[0])..$($c[1]) center=$cx width=$($c[1]-$c[0]+1)")
}
$bmp.Dispose()