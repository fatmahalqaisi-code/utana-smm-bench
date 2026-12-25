# Run all 45 local journeys with PowerShell 7, or pass -Cases '1/jobs/,24/01/'.
# Requires Chrome, Node.js, Lean via elan and the Blindly4 Windows build.
param([string]$Cases = $env:CASE, [switch]$All, [switch]$CheckOnly)
$ErrorActionPreference = 'Stop'
$previous = @{}
foreach ($name in 'CASE','LEAN_PATH','ELAN_TOOLCHAIN','CHROME_BIN','BLINDLY4_BIN') {
    $previous[$name] = [Environment]::GetEnvironmentVariable($name)
}
$build = Join-Path ([IO.Path]::GetTempPath()) ('simkedin-' + [Guid]::NewGuid().ToString('N'))
$suite = Split-Path -Parent $PSScriptRoot
Push-Location $suite
try {
    foreach ($command in 'pwsh.exe','node.exe','lean.exe','curl.exe') {
        Get-Command $command -ErrorAction Stop | Out-Null
    }
    if (!$env:CHROME_BIN) {
        $env:CHROME_BIN = Join-Path $env:ProgramFiles 'Google\Chrome\Application\chrome.exe'
    }
    if (!$env:BLINDLY4_BIN) {
        $env:BLINDLY4_BIN = Join-Path $suite '..\blindly4\.build\windows\blindly4.exe'
    }
    if (!(Test-Path -LiteralPath $env:BLINDLY4_BIN -PathType Leaf)) {
        throw 'Build the Blindly4 submodule with ..\blindly4\windows\build.ps1 or set BLINDLY4_BIN.'
    }
    if (!(Test-Path -LiteralPath $env:CHROME_BIN -PathType Leaf)) {
        throw 'Set CHROME_BIN to your Chrome executable.'
    }
    if (!$env:ELAN_TOOLCHAIN) {
        $env:ELAN_TOOLCHAIN = (Get-Content -Raw ../blindly4/spec/lean-toolchain).Trim()
    }
    $env:CASE = if ($All) { $null } else { $Cases }
    $env:LEAN_PATH = (New-Item -ItemType Directory -Path $build).FullName
    lean -o "$build\core.olean" core.lean
    if ($LASTEXITCODE) { throw 'Could not compile core.lean' }
    lean --root=windows -o "$build\platform.olean" windows/platform.lean
    if ($LASTEXITCODE) { throw 'Could not compile windows/platform.lean' }
    lean -o "$build\preps.olean" preps.lean
    if ($LASTEXITCODE) { throw 'Could not compile preps.lean' }
    if ($CheckOnly) { lean tests.lean } else { lean --run tests.lean }
    if ($LASTEXITCODE) { throw 'SimKedin suite failed' }
} finally {
    Pop-Location
    foreach ($entry in $previous.GetEnumerator()) {
        [Environment]::SetEnvironmentVariable($entry.Key, $entry.Value, 'Process')
    }
    if ((Split-Path -Parent $build).TrimEnd('\') -eq ([IO.Path]::GetTempPath()).TrimEnd('\') -and
        (Split-Path -Leaf $build) -match '^simkedin-[a-f0-9]{32}$' -and (Test-Path -LiteralPath $build)) {
        Remove-Item -LiteralPath $build -Recurse -Force
    }
}
