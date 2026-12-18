$p = 'C:\Users\28446\Documents\Craft Anything\todaycn\app\target'
if (Test-Path $p) {
    $s = (Get-ChildItem -Recurse -Force $p | Measure-Object -Property Length -Sum).Sum
    Remove-Item -Recurse -Force $p -ErrorAction SilentlyContinue
    $gone = -not (Test-Path $p)
    "target_bytes_before=$s"
    "target_exists_after=$gone"
} else {
    "target_absent_already"
}
