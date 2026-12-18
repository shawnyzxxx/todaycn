# 客户区 y=58..72 精确扫描 MUTED 按钮文字 x 分布
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing
$bmp = New-Object System.Drawing.Bitmap('C:\Users\28446\Documents\Craft Anything\todaycn\app\b1-verify\qa-r13\qa_client_area.png')
$cols = @{}
for ($y = 58; $y -lt 73; $y++) {
  for ($x = 0; $x -lt 380; $x++) {
    $px = $bmp.GetPixel($x, $y)
    if ([math]::Abs($px.R-0x86) -lt 14 -and [math]::Abs($px.G-0x86) -lt 14 -and [math]::Abs($px.B-0x8b) -lt 14) {
      if (-not $cols.ContainsKey($x)) { $cols[$x]=0 }; $cols[$x]++
    }
  }
}
$line = ""
for ($x = 0; $x -lt 380; $x++) {
  $c = if ($cols.ContainsKey($x)) { $cols[$x] } else { 0 }
  $line += if ($c -eq 0) { '.' } elseif ($c -le 3) { ':' } elseif ($c -le 7) { '+' } else { '#' }
}
Write-Output $line
$xs = ($cols.Keys | Sort-Object)
$cl = @(); $cur = $null
foreach ($x in $xs) {
  if ($null -eq $cur) { $cur = @($x,$x) }
  elseif ($x -le $cur[1]+3) { $cur[1] = $x }
  else { $cl += ,@($cur[0],$cur[1]); $cur = @($x,$x) }
}
if ($cur) { $cl += ,@($cur[0],$cur[1]) }
$i=0
foreach ($c in $cl) { $i++; Write-Output ("C$i x=$($c[0])..$($c[1]) center=$([math]::Round(($c[0]+$c[1])/2,1))") }
# 每 y 行 x 命中数用于找中心 y
for ($y = 58; $y -lt 73; $y++) {
  $n = 0
  for ($x = 0; $x -lt 380; $x++) {
    $px = $bmp.GetPixel($x, $y)
    if ([math]::Abs($px.R-0x86) -lt 14 -and [math]::Abs($px.G-0x86) -lt 14 -and [math]::Abs($px.B-0x8b) -lt 14) { $n++ }
  }
  if ($n -gt 0) { Write-Output "Y=$y n=$n" }
}
$bmp.Dispose()