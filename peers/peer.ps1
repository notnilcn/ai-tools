# SPDX-License-Identifier: GPL-3.0-only
# Windows PowerShell wrapper for peer.sh. Locates Git Bash explicitly so
# callers never hit C:\Windows\System32\bash.exe (WSL stub), and forwards
# pipeline input cleanly for `run NAME --stdin`.

$ErrorActionPreference = 'Stop'

$candidates = @(
  "$env:ProgramFiles\Git\bin\bash.exe",
  "$env:ProgramFiles\Git\usr\bin\bash.exe",
  "${env:ProgramFiles(x86)}\Git\bin\bash.exe",
  "$env:LocalAppData\Programs\Git\bin\bash.exe"
)

$gitBash = $candidates | Where-Object { $_ -and (Test-Path -LiteralPath $_) } | Select-Object -First 1
if (-not $gitBash) {
  Write-Error "peer.ps1: Git Bash not found in standard install paths"
  exit 2
}

$peerSh = Join-Path $PSScriptRoot 'peer.sh'
$hasStdin = ($args -contains '--stdin')
if ($hasStdin) {
  $lines = @($input)
  $text = ($lines -join "`n") + "`n"
  $text | & $gitBash $peerSh @args
} else {
  "" | & $gitBash $peerSh @args
}
exit $LASTEXITCODE
