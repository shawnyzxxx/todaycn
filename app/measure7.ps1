Add-Type -AssemblyName System.Drawing
$in  = 'C:\Users\28446\Documents\Craft Anything\todaycn\app\shots\round-6-glass.png'
$out = 'C:\Users\28446\Documents\Craft Anything\todaycn\app\shots\measure7.txt'
if (-not (Test-Path $in)) { [System.IO.File]::WriteAllText($out, "MISSING: $in"); Write-Output "DONE"; exit 1 }
$bmp = New-Object System.Drawing.Bitmap($in)
$w = $bmp.Width; $h = $bmp.Height
$rect = New-Object System.Drawing.Rectangle -ArgumentList 0,0,$w,$h
$data = $bmp.LockBits($rect, [System.Drawing.Imaging.ImageLockMode]::ReadOnly, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
$stride = $data.Stride
$bytes = New-Object byte[] ($stride * $h)
[System.Runtime.InteropServices.Marshal]::Copy($data.Scan0, $bytes, 0, $bytes.Length)
$bmp.UnlockBits($data)
$bmp.Dispose()

$lines = New-Object System.Collections.Generic.List[string]
$lines.Add("IMAGE $in")
$lines.Add("SIZE ${w}x${h}  stride=$stride")

$darkCount = 0
$minx = $w; $maxx = -1; $miny = $h; $maxy = -1
for ($y = 0; $y -lt $h; $y++) {
  $row = $y * $stride
  for ($x = 0; $x -lt $w; $x++) {
    $i = $row + $x * 4
    $v = 299 * $bytes[$i+2] + 587 * $bytes[$i+1] + 114 * $bytes[$i]
    $l = [int][math]::Floor($v / 1000)
    if ($l -lt 16) {
      $darkCount++
      if ($x -lt $minx) { $minx = $x }
      if ($x -gt $maxx) { $maxx = $x }
      if ($y -lt $miny) { $miny = $y }
      if ($y -gt $maxy) { $maxy = $y }
    }
  }
}
$lines.Add("BLACK_LT16 count=$darkCount")
if ($darkCount -gt 0) {
  $lines.Add("BLACK_BBOX x=$minx..$maxx y=$miny..$maxy")
}

$lines.Add("--- ROW y=164  x=740..800  luma ---")
$sb = New-Object System.Text.StringBuilder
for ($x = 740; $x -le 800; $x++) {
  $i = 164 * $stride + $x * 4
  $v = 299 * $bytes[$i+2] + 587 * $bytes[$i+1] + 114 * $bytes[$i]
  [void]$sb.Append(([int][math]::Floor($v / 1000)).ToString().PadLeft(4))
}
$lines.Add($sb.ToString())

$lines.Add("--- ROWS y=160 and y=168, x=760..790  luma ---")
foreach ($yy in 160,168) {
  $sb2 = New-Object System.Text.StringBuilder
  for ($x = 760; $x -le 790; $x++) {
    $i = $yy * $stride + $x * 4
    $v = 299 * $bytes[$i+2] + 587 * $bytes[$i+1] + 114 * $bytes[$i]
    [void]$sb2.Append(([int][math]::Floor($v / 1000)).ToString().PadLeft(4))
  }
  $lines.Add("y=$yy : " + $sb2.ToString())
}

[System.IO.File]::WriteAllLines($out, $lines)
Write-Output "DONE"
