$ErrorActionPreference = "Continue"
$png = "C:\Users\28446\Documents\Craft Anything\todaycn\app\shots\out.png"
$src = "C:\Users\28446\Documents\Craft Anything\todaycn\app\src\main.rs"
$dll = "C:\Users\28446\Documents\Craft Anything\todaycn\app\target\release\today.exe"
foreach ($p in @($png, $src, $dll)) {
  if (Test-Path $p) {
    $i = Get-Item $p
    "OK   " + $i.LastWriteTime.ToString("yyyy-MM-dd HH:mm:ss") + "  " + $i.Length + "  " + $p
  } else {
    "MISS " + $p
  }
}
