# 精确匹配 C_MUTED(0x86868B=134,134,139) 按钮文字色，y 85..110，输出每列命中计数
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing
$bmp = New-Object System.Drawing.Bitmap('C:\Users\28446\Documents\Craft Anything\todaycn\app\b1-verify\qa-r13\qa_seed_window.png')
$cols = @{}
for ($y = 85; $y -lt 112; $y++) {
  for ($x = 60; $x -lt 380; $x++) {
    $px = $bmp.GetPixel($x, $y)
    if ([math]::Abs($px.R-134) -lt 12 -and [math]::Abs($px.G-134) -lt 12 -and [math]::Abs($px.B-139) -lt 10) {
      if (-not $cols.ContainsKey($x)) { $cols[$x]=0 }
      $cols[$x]++
    }
  }
}
# 紧凑直方图：每列高度符号
$line = ""
for ($x = 60; $x -lt 380; $x++) {
  $c = if ($cols.ContainsKey($x)) { $cols[$x] } else { 0 }
  $sym = if ($c -eq 0) { '.' } elseif ($c -le 3) { ':' } elseif ($c -le 7) { '+' } else { '#' }
  $line += $sym
}
Write-Output "C_MUTED_COLUMNS(x=60..379, y=85..111):"
Write-Output $line
# 分组簇
$xs = ($cols.Keys | Sort-Object)
$cl = @(); $cur = $null
foreach ($x in $xs) {
  if ($null -eq $cur) { $cur = @($x,$x) }
  elseif ($x -le $cur[1]+3) { $cur[1] = $x }
  else { $cl += ,@($cur[0],$cur[1]); $cur = @($x,$x) }
}
if ($cur) { $cl += ,@($cur[0],$cur[1]) }
$i=0
foreach ($c in $cl) {
  $i++
  Write-Output ("MUTED_CLUSTER$i x=$($c[0])..$($c[1]) center=$([math]::Round(($c[0]+$c[1])/2,1))")
}
$bmp.Dispose()