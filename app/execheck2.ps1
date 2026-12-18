$ErrorActionPreference = 'Stop'
$p = "C:\Users\28446\Documents\Craft Anything\todaycn\app\target\release\todaycn.exe"
if (Test-Path -LiteralPath $p) {
    $f = Get-Item -LiteralPath $p
    "PATH: $($f.FullName)"
    "EXISTS: True"
    "Length: $($f.Length)"
    "LastWriteTime: $($f.LastWriteTime)"
    $v = $f.VersionInfo
    "FileVersion: $($v.FileVersion)"
    "ProductVersion: $($v.ProductVersion)"
    "ProductName: $($v.ProductName)"
    "FileDescription: $($v.FileDescription)"
} else {
    "PATH: $p"
    "EXISTS: False"
}
