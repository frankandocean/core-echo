# One-shot verification harness for the Core Echo prototype.
# Usage (execution policy may block unsigned scripts):
#   powershell -NoProfile -ExecutionPolicy Bypass -File .\verify.ps1 [-GodotPath <path>] [-SkipWindowed]
#
# Godot resolution order: -GodotPath <path>, $env:GODOT_EXE, then godot4/godot on PATH.
#
# Checks:
#   1) --headless --import : build the .godot class cache required for a fresh clone
#   2) --selftest   : combat / overflow / screen clear / cards / dash / elite / pause freeze
#   3) --testmeta   : shard purchase -> save -> reload, cost growth, affordability
#   4) windowed run : --quit-after 180 must exit 0 (catches startup crashes); skip with -SkipWindowed
#   5) no SCRIPT ERROR / Parse Error lines in any run
#   6) save.json is restored to its pre-test contents (tests must not destroy a player save)

[CmdletBinding()]
param(
    [string]$GodotPath = $env:GODOT_EXE,
    [switch]$SkipWindowed
)

$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $MyInvocation.MyCommand.Path
$script:fail = 0

function Resolve-GodotExecutable {
    param([string]$Requested)
    if ($Requested) {
        if (Test-Path -LiteralPath $Requested -PathType Leaf) {
            return (Resolve-Path -LiteralPath $Requested).Path
        }
        throw "GODOT_EXE does not point to a file: $Requested"
    }
    foreach ($name in @("godot4.exe", "godot.exe", "godot4", "godot")) {
        $command = Get-Command $name -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($null -ne $command) { return $command.Source }
    }
    throw "Godot 4 not found. Set GODOT_EXE or add the Godot 4.7.x executable to PATH."
}

try {
    $godot = Resolve-GodotExecutable $GodotPath
} catch {
    Write-Host ("ERROR: " + $_.Exception.Message)
    exit 2
}

function Report-Check {
    param([string]$Label, [bool]$Ok, [string]$Detail)
    if ($Ok) {
        Write-Host ("PASS  {0}  {1}" -f $Label, $Detail)
    } else {
        Write-Host ("FAIL  {0}  {1}" -f $Label, $Detail)
        $script:fail = 1
    }
}

function Invoke-GodotCase {
    param(
        [string]$Label,
        [string[]]$Arguments,
        [int]$TimeoutSeconds = 180
    )
    $parts = @("--path", ('"' + $root + '"'))
    foreach ($argument in $Arguments) {
        if ($argument -match "\s") { $parts += ('"' + $argument + '"') } else { $parts += $argument }
    }
    $startInfo = New-Object System.Diagnostics.ProcessStartInfo
    $startInfo.FileName = $godot
    $startInfo.Arguments = ($parts -join " ")
    $startInfo.WorkingDirectory = $root
    $startInfo.UseShellExecute = $false
    $startInfo.RedirectStandardOutput = $true
    $startInfo.RedirectStandardError = $true
    $startInfo.StandardOutputEncoding = [System.Text.Encoding]::UTF8
    $startInfo.StandardErrorEncoding = [System.Text.Encoding]::UTF8
    $process = New-Object System.Diagnostics.Process
    $process.StartInfo = $startInfo
    $null = $process.Start()
    $stdoutTask = $process.StandardOutput.ReadToEndAsync()
    $stderrTask = $process.StandardError.ReadToEndAsync()
    $finished = $process.WaitForExit($TimeoutSeconds * 1000)
    if (-not $finished) {
        try { $process.Kill() } catch { }
        $process.WaitForExit()
    }
    $stdout = @($stdoutTask.Result -split "\r?\n")
    $stderr = @($stderrTask.Result -split "\r?\n")
    $exitCode = $null
    if ($finished) { $exitCode = $process.ExitCode }
    $process.Dispose()
    return [pscustomobject]@{
        Label = $Label
        TimedOut = (-not $finished)
        ExitCode = $exitCode
        Stdout = $stdout
        Stderr = $stderr
    }
}

function Get-LastMatchingLine {
    param($Result, [string]$Pattern)
    $found = @($Result.Stdout | Where-Object { $_ -match $Pattern })
    if ($found.Count -eq 0) { return "" }
    return [string]$found[$found.Count - 1]
}

function Get-CaseDetail {
    param($Result, [string]$Metrics)
    if ($Result.TimedOut) { return (($Metrics + " timeout").Trim()) }
    return (($Metrics + " exit=" + $Result.ExitCode).Trim())
}

$save = Join-Path $root "save.json"
$saveBefore = $null
$saveBackup = $null
if (Test-Path -LiteralPath $save) {
    $saveBefore = (Get-FileHash -LiteralPath $save -Algorithm SHA256).Hash
    $saveBackup = Join-Path ([IO.Path]::GetTempPath()) ("core_echo_save_backup_{0}.json" -f [Guid]::NewGuid().ToString("N"))
    Copy-Item -LiteralPath $save -Destination $saveBackup -Force
}
$cases = @()

try {
    # A fresh clone has no .godot cache, so Godot cannot resolve the project's
    # class_name scripts (Player, Enemy, ...) until it imports the project once.
    $import = Invoke-GodotCase -Label "import" -Arguments @("--headless", "--import") -TimeoutSeconds 300
    $cases += $import
    $importOk = (-not $import.TimedOut) -and ($import.ExitCode -eq 0)
    Report-Check "import" $importOk (Get-CaseDetail $import "")

    $selftest = Invoke-GodotCase -Label "selftest" -Arguments @("--headless", "--", "--selftest")
    $cases += $selftest
    $selftestLine = Get-LastMatchingLine -Result $selftest -Pattern "^SELFTEST "
    $selftestMetrics = Get-LastMatchingLine -Result $selftest -Pattern "^SELFTEST kills="
    $selftestOk = (-not $selftest.TimedOut) -and ($selftest.ExitCode -eq 0) -and ($selftestLine -match "SELFTEST PASS")
    Report-Check "selftest" $selftestOk (Get-CaseDetail $selftest $selftestMetrics)

    $metatest = Invoke-GodotCase -Label "metatest" -Arguments @("--headless", "--", "--testmeta")
    $cases += $metatest
    $metatestLine = Get-LastMatchingLine -Result $metatest -Pattern "^METATEST "
    $metatestMetrics = Get-LastMatchingLine -Result $metatest -Pattern "^METATEST buy="
    $metatestOk = (-not $metatest.TimedOut) -and ($metatest.ExitCode -eq 0) -and ($metatestLine -match "METATEST PASS")
    Report-Check "metatest" $metatestOk (Get-CaseDetail $metatest $metatestMetrics)

    if (-not $SkipWindowed) {
        $windowed = Invoke-GodotCase -Label "windowed" -Arguments @("--quit-after", "180")
        $cases += $windowed
        $windowedOk = (-not $windowed.TimedOut) -and ($windowed.ExitCode -eq 0)
        Report-Check "windowed" $windowedOk (Get-CaseDetail $windowed "")
    }

    $errors = @()
    foreach ($case in $cases) {
        foreach ($line in @($case.Stdout) + @($case.Stderr)) {
            if ($line -match "SCRIPT ERROR|Parse Error|invalid unicode|Failed to load script") {
                $errors += ($case.Label + ": " + $line)
            }
        }
    }
    Report-Check "no_script_errors" ($errors.Count -eq 0) ("matches=" + $errors.Count)
    if ($errors.Count -gt 0) {
        $errors | Select-Object -First 8 | ForEach-Object { Write-Host ("  " + $_) }
    }
} finally {
    # --testmeta removes save.json before running; always put the player's file back.
    if ($null -ne $saveBackup) {
        if (Test-Path -LiteralPath $save) { Remove-Item -LiteralPath $save -Force }
        Copy-Item -LiteralPath $saveBackup -Destination $save -Force
        Remove-Item -LiteralPath $saveBackup -Force -ErrorAction SilentlyContinue
    }
}

if ($null -ne $saveBefore) {
    $saveAfter = (Get-FileHash -LiteralPath $save -Algorithm SHA256).Hash
    Report-Check "save_untouched" ($saveAfter -eq $saveBefore) "existing save.json restored"
} else {
    Report-Check "save_untouched" (-not (Test-Path -LiteralPath $save)) ("save.json exists=" + (Test-Path -LiteralPath $save))
}

if ($script:fail -eq 0) { Write-Host "ALL CHECKS PASSED" } else { Write-Host "SOME CHECKS FAILED" }
exit $script:fail
