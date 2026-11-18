<#
.SYNOPSIS
  Rewrite stale absolute paths inside migrated config/memory files after a reinstall.
.DESCRIPTION
  Reads a JSON mapping file, generates slash / backslash / escaped-backslash variants
  for every old path, replaces case-insensitively across text files, backs up the
  target first, then verifies that zero old-path hits remain.
  Supports -DryRun to preview counts without writing anything.
.EXAMPLE
  powershell -File rewrite_paths.ps1 -TargetDir 'C:\Users\ASUS\.codex\memories' -MappingFile '.\path-mapping.json'
  powershell -File rewrite_paths.ps1 -TargetDir '...' -MappingFile '...' -DryRun
#>
param(
    [Parameter(Mandatory = $true)][string]$TargetDir,
    [Parameter(Mandatory = $true)][string]$MappingFile,
    [switch]$DryRun,
    [switch]$NoBackup,
    [switch]$AllowMissingNewPaths,
    [string]$Extensions = '.md,.toml,.json,.txt,.jsonl,.yaml,.yml'
)

$ErrorActionPreference = 'Stop'
if (-not (Test-Path -LiteralPath $TargetDir -PathType Container)) { throw "TargetDir not found: $TargetDir" }
if (-not (Test-Path -LiteralPath $MappingFile)) { throw "MappingFile not found: $MappingFile" }

$raw = [System.IO.File]::ReadAllText($MappingFile) | ConvertFrom-Json
if ($raw.map) { $map = $raw.map } else { $map = $raw }
if (-not $map) { throw 'MappingFile must be an array of {old,new} or an object with a "map" array' }

# Validate that every new root actually exists on this machine.
$missing = New-Object System.Collections.Generic.List[string]
foreach ($e in $map) {
    $parts = ($e.new -replace '/', '\') -split '\\'
    $root = if ($parts.Count -ge 2) { $parts[0] + '\' + $parts[1] } else { $parts[0] }
    if (-not (Test-Path -LiteralPath $root)) { $missing.Add("$($e.new)  (checked $root)") }
}
if ($missing.Count -gt 0 -and -not $AllowMissingNewPaths) {
    throw "New paths do not exist on this machine; fix the mapping or pass -AllowMissingNewPaths:`r`n" + ($missing -join "`r`n")
}

# Build case-insensitive patterns covering \, / and \\ (Markdown-escaped) forms.
$pairs = New-Object System.Collections.Generic.List[object]
foreach ($e in $map) {
    $variants = New-Object System.Collections.Generic.HashSet[string]
    foreach ($s in @($e.old, ($e.old -replace '\\', '/'), ($e.old -replace '\\', '\\'))) { [void]$variants.Add($s) }
    foreach ($v in $variants) {
        # Match the same separator style in the output; escape $ in the replacement.
        $sep = if ($v -match '/') { '/' } elseif ($v -match '\\\\') { '\\' } else { '\' }
        $newOut = $e.new -replace '\\', $sep
        $pairs.Add([pscustomobject]@{
            Pattern = [regex]::Escape($v)
            Replacement = $newOut.Replace('$', '$$')
            Label = "$v  ->  $newOut"
        })
    }
}

$exts = $Extensions.Split(',') | ForEach-Object { $_.Trim().ToLower() }
$files = Get-ChildItem -LiteralPath $TargetDir -Recurse -Force -File -ErrorAction SilentlyContinue |
    Where-Object { $exts -contains $_.Extension.ToLower() -and $_.FullName -notmatch '(?i)\.bak-|\\\.git\\' }

$report = New-Object System.Collections.Generic.List[string]
$report.Add("REWRITE PATHS  $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')  mode=$(if ($DryRun) { 'DRYRUN' } else { 'WRITE' })")
$report.Add("TargetDir: $TargetDir")
$report.Add("Mappings:")
foreach ($p in $pairs) { $report.Add("  " + $p.Label) }
if ($missing.Count -gt 0) { $report.Add("WARN missing new roots (allowed): " + ($missing -join '; ')) }
$report.Add("")

if (-not $DryRun -and -not $NoBackup) {
    $stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
    $bak = $TargetDir.TrimEnd('\') + ".bak-$stamp"
    Copy-Item -LiteralPath $TargetDir -Destination $bak -Recurse -Force
    $report.Add("Backup: $bak")
}

$changed = 0
$hitsTotal = 0
foreach ($f in $files) {
    $text = [System.IO.File]::ReadAllText($f.FullName)
    $new = $text
    $hits = 0
    foreach ($p in $pairs) {
        $n = ([regex]::Matches($new, $p.Pattern, [System.Text.RegularExpressions.RegexOptions]::IgnoreCase)).Count
        if ($n -gt 0) {
            $new = [regex]::Replace($new, $p.Pattern, $p.Replacement, [System.Text.RegularExpressions.RegexOptions]::IgnoreCase)
            $hits += $n
        }
    }
    if ($hits -gt 0) {
        $changed++
        $hitsTotal += $hits
        $report.Add(("{0}  replacements={1}" -f $f.FullName.Substring($TargetDir.Length + 1), $hits))
        if (-not $DryRun) {
            $utf8 = New-Object System.Text.UTF8Encoding($false)
            [System.IO.File]::WriteAllText($f.FullName, $new, $utf8)
        }
    }
}
$report.Add("")
$report.Add("Files scanned: $($files.Count); changed: $changed; replacements: $hitsTotal")

# Verify: count any remaining old-path tokens.
if (-not $DryRun) {
    $left = 0
    $leftFiles = New-Object System.Collections.Generic.List[string]
    foreach ($f in $files) {
        $t = [System.IO.File]::ReadAllText($f.FullName)
        $n = 0
        foreach ($e in $map) {
            $n += ([regex]::Matches($t, [regex]::Escape($e.old), [System.Text.RegularExpressions.RegexOptions]::IgnoreCase)).Count
        }
        if ($n -gt 0) { $left += $n; $leftFiles.Add($f.Name + " x$n") }
    }
    $report.Add("VERIFY remaining old-path hits: $left")
    if ($left -gt 0) { $report.Add("  " + ($leftFiles -join '; ')) }
}

$utf8b = New-Object System.Text.UTF8Encoding($false)
$repPath = Join-Path ([System.IO.Path]::GetTempPath()) ("rewrite-paths-" + (Get-Date -Format 'yyyyMMdd-HHmmss') + '.txt')
[System.IO.File]::WriteAllText($repPath, ($report -join "`r`n") + "`r`n", $utf8b)
$report | ForEach-Object { Write-Output $_ }
Write-Output "REPORT: $repPath"
