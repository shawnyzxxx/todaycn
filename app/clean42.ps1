$ErrorActionPreference = "Continue"
$root = "C:\Users\28446\Documents\Craft Anything\todaycn\app"
$log = "C:\Users\28446\Documents\Craft Anything\todaycn\clean42.log"
Set-Location -LiteralPath $root
$out = New-Object System.Collections.ArrayList

$keepShots = @("t_tasks.png","t_memory.png","t_diary.png","t_profilec.png")
$n1 = 0; $b1 = 0
Get-ChildItem -LiteralPath (Join-Path $root "shots") -File -Force | ForEach-Object {
  if (-not ($keepShots -contains $_.Name)) {
    $len = $_.Length
    Remove-Item -LiteralPath $_.FullName -Force -ErrorAction SilentlyContinue
    if (Test-Path -LiteralPath $_.FullName) {
      [void]$out.Add("STILL THERE shots/" + $_.Name)
    } else {
      $n1 = $n1 + 1
      $b1 = $b1 + $len
    }
  }
}
[void]$out.Add("shots deleted=" + $n1 + " bytes=" + $b1)

$keepRoot = @("Cargo.toml","Cargo.lock","MECHANICS.md","mechanics.json","shoot.cmd","clean42.ps1","shut42.ps1")
$n2 = 0; $b2 = 0
Get-ChildItem -LiteralPath $root -File -Force | ForEach-Object {
  if (-not ($keepRoot -contains $_.Name)) {
    $len = $_.Length
    Remove-Item -LiteralPath $_.FullName -Force -ErrorAction SilentlyContinue
    if (Test-Path -LiteralPath $_.FullName) {
      [void]$out.Add("STILL THERE " + $_.Name)
    } else {
      $n2 = $n2 + 1
      $b2 = $b2 + $len
    }
  }
}
[void]$out.Add("root deleted=" + $n2 + " bytes=" + $b2)

[void]$out.Add("--- shots left ---")
Get-ChildItem -LiteralPath (Join-Path $root "shots") -File -Force | ForEach-Object {
  [void]$out.Add($_.Name + " " + $_.Length)
}
[void]$out.Add("--- root files left ---")
Get-ChildItem -LiteralPath $root -File -Force | ForEach-Object {
  [void]$out.Add($_.Name + " " + $_.Length)
}
[void]$out.Add("--- root dirs left ---")
Get-ChildItem -LiteralPath $root -Directory -Force | ForEach-Object {
  [void]$out.Add($_.Name)
}
[void]$out.Add("=== END ===")
$out | Out-File -FilePath $log -Encoding utf8 -Width 400
