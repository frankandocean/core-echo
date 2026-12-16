# One-shot verification harness for the Core Echo prototype.
# Usage (execution policy blocks unsigned scripts by default):
#   powershell -NoProfile -ExecutionPolicy Bypass -File .\verify.ps1
#
# Checks:
#   1) --selftest  : combat / overflow / screen clear / cards / dash / elite / pause freeze
#   2) --testmeta  : shard purchase -> save -> reload, cost growth, affordability
#   3) windowed run: --quit-after 180 must exit 0 (catches startup crashes)
#   4) save.json must not exist afterwards (tests must not pollute the player save)

$root = "D:\DSH CODE\core-echo"
$godot = $env:GODOT_EXE
if (-not $godot) { $godot = "D:\DSH CODE\tools\godot\Godot4.exe" }

$fail = 0
function Report($label, $ok, $detail) {
	if ($ok) { "PASS  $label  $detail" } else { "FAIL  $label  $detail"; $script:fail = 1 }
}

$out1 = Join-Path $env:TEMP "core_echo_selftest.txt"
$err1 = Join-Path $env:TEMP "core_echo_selftest.err"
$p = Start-Process -FilePath $godot -ArgumentList '--headless','--path',"`"$root`"",'--','--selftest' -PassThru -RedirectStandardOutput $out1 -RedirectStandardError $err1
$p.WaitForExit(180000) | Out-Null
$selftest = (Select-String -Path $out1 -Pattern "^SELFTEST " | Select-Object -Last 1).Line
$metrics = (Select-String -Path $out1 -Pattern "^SELFTEST kills=" | Select-Object -Last 1).Line
Report "selftest" ($selftest -match "SELFTEST PASS") $metrics

$out2 = Join-Path $env:TEMP "core_echo_metatest.txt"
$err2 = Join-Path $env:TEMP "core_echo_metatest.err"
$q = Start-Process -FilePath $godot -ArgumentList '--headless','--path',"`"$root`"",'--','--testmeta' -PassThru -RedirectStandardOutput $out2 -RedirectStandardError $err2
$q.WaitForExit(120000) | Out-Null
$metatest = (Select-String -Path $out2 -Pattern "^METATEST " | Select-Object -Last 1).Line
$meta_metrics = (Select-String -Path $out2 -Pattern "^METATEST buy=" | Select-Object -Last 1).Line
Report "metatest" ($metatest -match "METATEST PASS") $meta_metrics

$r = Start-Process -FilePath $godot -ArgumentList '--path',"`"$root`"",'--quit-after','180' -PassThru
$r.WaitForExit(180000) | Out-Null
Report "windowed" ($r.ExitCode -eq 0) "exit=$($r.ExitCode)"

$errors = @()
foreach ($f in @($err1, $err2)) {
	if (Test-Path $f) {
		$errors += Select-String -Path $f -Pattern "SCRIPT ERROR|Parse Error|invalid unicode"
	}
}
Report "no_script_errors" ($errors.Count -eq 0) "matches=$($errors.Count)"
if ($errors.Count -gt 0) { $errors | Select-Object -First 8 | ForEach-Object { "  " + $_.Line } }

$save = Join-Path $root "save.json"
Report "save_untouched" (-not (Test-Path $save)) "save.json exists=$(Test-Path $save)"

Remove-Item $out1, $err1, $out2, $err2 -Force -ErrorAction SilentlyContinue
if ($fail -eq 0) { "ALL CHECKS PASSED" } else { "SOME CHECKS FAILED" }
exit $fail
