Add-Type -AssemblyName System.Drawing
$in  = 'C:\Users\28446\tmp_out.png'
$out = 'C:\Users\28446\Documents\Craft Anything\todaycn\app\shots\px25.txt'
$lines = New-Object System.Collections.Generic.List[string]

function H2([int]$v) { return $v.ToString('x2') }
function Hex([int]$r,[int]$g,[int]$b) { return '#' + (H2 $r) + (H2 $g) + (H2 $b) }

if (-not (Test-Path $in)) {
  $lines.Add("MISSING: $in")
  [System.IO.File]::WriteAllLines($out, $lines)
  Write-Output ("WROTE " + $lines.Count + " LINES")
  exit 1
}

$bmp = New-Object System.Drawing.Bitmap($in)
$w = $bmp.Width; $h = $bmp.Height
$rect = New-Object System.Drawing.Rectangle -ArgumentList 0,0,$w,$h
$data = $bmp.LockBits($rect, [System.Drawing.Imaging.ImageLockMode]::ReadOnly, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
$stride = $data.Stride
$bytes = New-Object byte[] ($stride * $h)
[System.Runtime.InteropServices.Marshal]::Copy($data.Scan0, $bytes, 0, $bytes.Length)
$bmp.UnlockBits($data)
$bmp.Dispose()

$lines.Add("IMAGE $in")
$lines.Add("SIZE " + $w + "x" + $h + "  stride=" + $stride)

# ---- 7 point background self-test ----
$pts = @(
  @(605, 40,  0xaf,0xce,0xec),
  @(605, 190, 0xbf,0xd7,0xee),
  @(605, 400, 0xdb,0xe4,0xf2),
  @(605, 700, 0xf8,0xe1,0xca),
  @(900, 40,  0xa8,0xc9,0xe8),
  @(400, 70,  0xde,0xe7,0xee),
  @(200, 10,  0xdd,0xe7,0xee)
)
$lines.Add("--- P7 POINTS ---")
$sumd = 0; $maxd = 0; $passes = 0
foreach ($p in $pts) {
  $x = [int]$p[0]; $y = [int]$p[1]
  $i = $y * $stride + $x * 4
  $b = [int]$bytes[$i]; $g = [int]$bytes[$i+1]; $r = [int]$bytes[$i+2]
  $er = [int]$p[2]; $eg = [int]$p[3]; $eb = [int]$p[4]
  $dr = [math]::Abs($r - $er); $dg = [math]::Abs($g - $eg); $db = [math]::Abs($b - $eb)
  $dm = $dr; if ($dg -gt $dm) { $dm = $dg }; if ($db -gt $dm) { $dm = $db }
  $sumd = $sumd + $dm
  if ($dm -gt $maxd) { $maxd = $dm }
  $verdict = "FAIL"; if ($dm -le 30) { $verdict = "PASS"; $passes = $passes + 1 }
  $act = Hex $r $g $b
  $exp = Hex $er $eg $eb
  $lines.Add("(" + $x + "," + $y + ")  act=" + $act + "  exp=" + $exp + "  dR=" + $dr + " dG=" + $dg + " dB=" + $db + "  dmax=" + $dm + "  " + $verdict)
}
$lines.Add("P7_PASS=" + $passes + "/7  P7_MAXDELTA=" + $maxd + "  P7_MEAN=" + [math]::Round($sumd/7,1))

# ---- P0 regression point (200,70) ----
$lines.Add("--- P0 REGRESSION (200,70) ---")
$i0 = 70 * $stride + 200 * 4
$b0 = [int]$bytes[$i0]; $g0 = [int]$bytes[$i0+1]; $r0 = [int]$bytes[$i0+2]
$d0 = [math]::Max([math]::Abs($r0-0xd2), [math]::Max([math]::Abs($g0-0xdc), [math]::Abs($b0-0xe6)))
$lines.Add("(200,70)  act=" + (Hex $r0 $g0 $b0) + "  target=#d2dce6  dmax=" + $d0 + "  note=was #b8bec0 pre-mix-fix")

# ---- full-image luma histogram ----
$bright = 0; $dark = 0; $pure9 = 0; $total = 0
for ($y = 0; $y -lt $h; $y++) {
  $row = $y * $stride
  for ($x = 0; $x -lt $w; $x++) {
    $i = $row + $x * 4
    $b = [int]$bytes[$i]; $g = [int]$bytes[$i+1]; $r = [int]$bytes[$i+2]
    $l = [int][math]::Floor((299*$r + 587*$g + 114*$b) / 1000)
    if ($l -gt 235) { $bright++ }
    if ($l -lt 120) { $dark++ }
    if (($r -eq 9) -and ($g -eq 9) -and ($b -eq 9)) { $pure9++ }
    $total++
  }
}
$lines.Add("--- HISTOGRAM ---")
$lines.Add("TOTAL=" + $total + "  BRIGHT_GT235=" + $bright + " (" + [math]::Round(100.0*$bright/$total,2) + "%)  DARK_LT120=" + $dark + " (" + [math]::Round(100.0*$dark/$total,2) + "%)  #090909=" + $pure9)

# ---- separator band sampling: multi-row x=580..624 ----
$lines.Add("--- SEPARATOR BAND, x=580..624 at y=40/200/400/600/780 ---")
foreach ($yy in @(40,200,400,600,780)) {
  $sb = New-Object System.Text.StringBuilder
  [void]$sb.Append("y=" + $yy + ": ")
  for ($x = 580; $x -le 624; $x++) {
    $i = $yy * $stride + $x * 4
    [void]$sb.Append((Hex ([int]$bytes[$i+2]) ([int]$bytes[$i+1]) ([int]$bytes[$i])) + " ")
  }
  $lines.Add($sb.ToString())
}

[System.IO.File]::WriteAllLines($out, $lines)
Write-Output ("WROTE " + $lines.Count + " LINES to " + $out)
