$ErrorActionPreference = "Continue"
$root = "C:\Users\28446\Documents\Craft Anything\todaycn\app"
$log = "C:\Users\28446\Documents\Craft Anything\todaycn\shut42.log"
$tgt = Join-Path $root "target"
$out = New-Object System.Collections.ArrayList
if (Test-Path -LiteralPath $tgt) {
  $sz = 0
  Get-ChildItem -LiteralPath $tgt -Recurse -File -Force -ErrorAction SilentlyContinue | ForEach-Object { $sz = $sz + $_.Length }
  [void]$out.Add("target bytes before=" + $sz)
  Remove-Item -LiteralPath $tgt -Recurse -Force -ErrorAction SilentlyContinue
  $still = Test-Path -LiteralPath $tgt
  [void]$out.Add("target still exists=" + $still)
} else {
  [void]$out.Add("target not present")
}
[void]$out.Add("--- root dirs left ---")
Get-ChildItem -LiteralPath $root -Directory -Force | ForEach-Object { [void]$out.Add($_.Name) }
[void]$out.Add("--- root .cargo ---")
if (Test-Path -LiteralPath (Join-Path $root ".cargo")) {
  Get-ChildItem -LiteralPath (Join-Path $root ".cargo") -Recurse -Force | ForEach-Object { [void]$out.Add($_.Name) }
}
[void]$out.Add("=== END ===")
$out | Out-File -FilePath $log -Encoding utf8 -Width 400
