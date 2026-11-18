<#
.SYNOPSIS
  Back up the user-authored part of an AI-tool config directory before reinstalling Windows.
.DESCRIPTION
  Copies to an external drive with robocopy, excluding regenerable caches, session
  databases and runtime binaries. Writes a manifest with machine/user/drive map and
  the exclusion list, so the post-reinstall step knows what was preserved.
  Read-only with respect to the source: never moves, renames or deletes anything there.
  Use -Full to copy everything without exclusions.
.EXAMPLE
  powershell -File backup_config.ps1 -ConfigDir 'C:\Users\tonglu\.codex' -BackupRoot 'F:\pre-reinstall-backup'
#>
param(
    [Parameter(Mandatory = $true)][string]$ConfigDir,
    [Parameter(Mandatory = $true)][string]$BackupRoot,
    [string]$Label = (Get-Date -Format 'yyyyMMdd-HHmmss'),
    [string[]]$ExcludeDirs = @('.tmp', 'tmp', 'cache', '.sandbox', '.sandbox-bin', '.sandbox-secrets', 'bin', 'node_repl', 'plugins', 'sessions', 'archived_sessions', 'sqlite', 'visualizations', 'generated_images', 'db-backups', 'thread-writer-locks', 'process_manager', 'rollout-migrations', 'shell_snapshots'),
    [string[]]$ExcludeFiles = @('*.sqlite-wal', '*.sqlite-shm', '*.lock', '*.guard', '*.tmp', 'logs_2.sqlite'),
    [switch]$Full,
    [switch]$WhatIf
)

$ErrorActionPreference = 'Stop'
if (-not (Test-Path -LiteralPath $ConfigDir -PathType Container)) { throw "ConfigDir not found: $ConfigDir" }
if ($ConfigDir -eq $BackupRoot -or $BackupRoot.StartsWith($ConfigDir + '\')) { throw 'BackupRoot must be outside ConfigDir' }

$leaf = Split-Path $ConfigDir -Leaf
$dest = Join-Path $BackupRoot ($Label + '_' + $leaf)
if (-not (Test-Path -LiteralPath $BackupRoot)) { New-Item -ItemType Directory -Path $BackupRoot -Force | Out-Null }

$robArgs = @($ConfigDir, $dest, '/E', '/COPY:DAT', '/DCOPY:DAT', '/R:1', '/W:1', '/NFL', '/NDL', '/NJH', '/NJS', '/NP')
if (-not $Full) {
    foreach ($d in $ExcludeDirs) { $robArgs += '/XD'; $robArgs += (Join-Path $ConfigDir $d) }
    foreach ($f in $ExcludeFiles) { $robArgs += '/XF'; $robArgs += $f }
}
$logPath = Join-Path $BackupRoot ($Label + '_' + $leaf + '_robocopy.log')
$robArgs += '/LOG:' + $logPath

if ($WhatIf) {
    Write-Output "WHATIF  robocopy $($robArgs -join ' ')"
    Write-Output "WHATIF  manifest -> $dest\MANIFEST.md"
    return
}

& robocopy @robArgs | Out-Null
$code = $LASTEXITCODE
if ($code -ge 8) { throw "robocopy failed with exit code $code; see $logPath" }

# Manifest: everything the post-reinstall step needs, without any credential values.
$included = Get-ChildItem -LiteralPath $dest -Force
$mb = (Get-ChildItem -LiteralPath $dest -Recurse -Force -File -ErrorAction SilentlyContinue | Measure-Object Length -Sum).Sum
if (-not $mb) { $mb = 0 }
$m = New-Object System.Collections.Generic.List[string]
$m.Add("# Pre-reinstall backup manifest")
$m.Add("")
$m.Add("- Created: $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')")
$m.Add("- Source: $ConfigDir")
$m.Add("- Backup: $dest")
$m.Add("- Machine / user: $env:COMPUTERNAME / $env:USERNAME")
$m.Add(("- Total: {0:N1} MB" -f ($mb / 1MB)))
$m.Add("- Mode: " + $(if ($Full) { 'FULL (no exclusions)' } else { 'SELECTIVE' }))
$m.Add("")
$m.Add("## Drive map at backup time")
foreach ($d in (Get-PSDrive -PSProvider FileSystem)) { $m.Add(("- {0}:  free {1:N1} GB" -f $d.Name, ($d.Free / 1GB))) }
$m.Add("")
$m.Add("## Preserved top-level items")
foreach ($i in $included) { $m.Add("- " + $i.Name + $(if ($i.PSIsContainer) { '  [dir]' } else { '  [file]' })) }
if (-not $Full) {
    $m.Add("")
    $m.Add("## Excluded (regenerable or runtime data)")
    $m.Add("- Dirs: " + ($ExcludeDirs -join ', '))
    $m.Add("- Files: " + ($ExcludeFiles -join ', '))
}
$m.Add("")
$m.Add("## Post-reinstall notes to fill in")
$m.Add("- New username / user home: ______")
$m.Add("- New drive for old D: data: ______")
$m.Add("- Config keys to merge (not copy wholesale): ______")
$m.Add("- Credentials to re-login instead of copying: auth.json, .env, token sections")
$m.Add("- Verification: compare item counts here with the restored directory")

$utf8 = New-Object System.Text.UTF8Encoding($false)
[System.IO.File]::WriteAllText((Join-Path $dest 'MANIFEST.md'), ($m -join "`r`n") + "`r`n", $utf8)

Write-Output "Backup created: $dest"
Write-Output ("Items: {0}; size: {1:N1} MB; robocopy exit: {2}" -f $included.Count, ($mb / 1MB), $code)
Write-Output "Manifest: $(Join-Path $dest 'MANIFEST.md')"
Write-Output "Robocopy log: $logPath"
