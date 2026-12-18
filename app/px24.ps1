Add-Type -AssemblyName System.Drawing
$in  = 'C:\Users\28446\tmp_out.png'
$out = 'C:\Users\28446\Documents\Craft Anything\todaycn\app\shots\px24.txt'
$lines = New-Object System.Collections.Generic.List[string]
if (-not (Test-Path $in)) {
  $lines.Add("MISSING: $in")
  [System.IO.File]::WriteAllLines($out, $lines)
  Write-Output "DONE"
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
$lines.Add("SIZE ${w}x${h}  stride=$stride")

# ---- 7 点背景自测 ----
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
  $x = $p[0]; $y = $p[1]
  $i = $y * $stride + $x * 4
  $b = [int]$bytes[$i]; $g = [int]$bytes[$i+1]; $r = [int]$bytes[$i+2]
  $er = $p[2]; $eg = $p[3]; $eb = $p[4]
  $dr = [math]::Abs($r - $er); $dg = [math]::Abs($g - $eg); $db = [math]::Abs($b - $eb)
  $dm = $dr; if ($dg -gt $dm) { $dm = $dg }; if ($db -gt $dm) { $dm = $db }
  $sumd = $sumd + $dm
  if ($dm -gt $maxd) { $maxd = $dm }
  $verdict = "FAIL"
  if ($dm -le 30) { $verdict = "PASS"; $passes = $passes + 1 }
  $act = "#{0:x2}{1:x2}{2:x2}" -f $r,$g,$b
  $exp = "#{0:x2}{1:x2}{2:x2}" -f $er,$eg,$eb
  $lines.Add(("({0},{1})  act={2}  exp={3}  dR={4} dG={5} dB={6}  dmax={7}  {8}") -f $x,$y,$act,$exp,$dr,$dg,$db,$dm,$verdict)
}
$lines.Add(("P7_PASS={0}/7  P7_MAXDELTA={1}  P7_MEAN={2}") -f $passes,$maxd,[math]::Round($sumd/7,1))

# ---- P0 回归点 ----
$i0 = 70 * $stride + 200 * 4
$b0 = [int]$bytes[$i0]; $g0 = [int]$bytes[$i0+1]; $r0 = [int]$bytes[$i0+2]
$lines.Add("--- P0 REGRESSION ---")
$lines.Add(("(200,70)  act=#{0:x2}{1:x2}{2:x2}  target=#d2dce6  dmax={3}") -f $r0,$g0,$b0,([math]::Max([math]::Abs($r0-0xd2),[math]::Max([math]::Abs($g0-0xdc),[math]::Abs($b0-0xe6)))))

# ---- 全图亮度直方：亮部 >235 / 暗部 <120 / #090909 ----
$bright = 0; $dark = 0; $pure9 = 0; $total = 0
for ($y = 0; $y -lt $h; $y++) {
  $row = $y * $stride
  for ($x = 0; $x -lt $w; $x++) {
    $i = $row + $x * 4
    $b = [int]$bytes[$i]; $g = [int]$bytes[$i+1]; $r = [int]$bytes[$i+2]
    $v = 299 * $r + 587 * $g + 114 * $b
    $l = [int][math]::Floor($v / 1000)
    if ($l -gt 235) { $bright++ }
    if ($l -lt 120) { $dark++ }
    if ($r -eq 9 -and $g -eq 9 -and $b -eq 9) { $pure9++ }
    $total++
  }
}
$lines.Add("--- HISTOGRAM ---")
$lines.Add(("TOTAL={0}  BRIGHT_GT235={1} ({2}%)  DARK_LT120={3} ({4}%)  #090909={5}") -f $total,$bright,[math]::Round(100.0*$bright/$total,2),$dark,[math]::Round(100.0*$dark/$total,2),$pure9)

# ---- 分隔带取样：x=586..620 @ y=300 ----
$lines.Add("--- SEPARATOR ROW y=300, x=580..624 ---")
$sb = New-Object System.Text.StringBuilder
for ($x = 580; $x -le 624; $x++) {
  $i = 300 * $stride + $x * 4
  [void]$sb.Append(("#{0:x2}{1:x2}{2:x2} " -f [int]$bytes[$i+2],[int]$bytes[$i+1],[int]$bytes[$i]))
}
$lines.Add($sb.ToString())

[System.IO.File]::WriteAllLines($out, $lines)
Write-Output "DONE"