<#
.SYNOPSIS
  Read-only inventory of an AI-tool config directory before a Windows reinstall.
.DESCRIPTION
  Produces a text report: top-level items with sizes, user-authored content,
  sensitive-file locations (file names and line numbers only, never values),
  and the current drive map. Never writes inside ConfigDir.
.EXAMPLE
  powershell -File inventory_config.ps1 -ConfigDir 'C:\Users\tonglu\.codex' -ReportPath 'E:\backup\inventory.txt'
#>
param(
    [Parameter(Mandatory = $true)][string]$ConfigDir,
    [string]$ReportPath
)

$ErrorActionPreference = 'Stop'
if (-not (Test-Path -LiteralPath $ConfigDir -PathType Container)) {
    throw "ConfigDir not found: $ConfigDir"
}
if (-not $ReportPath) {
    $stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
    $leaf = Split-Path $ConfigDir -Leaf
    $ReportPath = Join-Path ([System.IO.Path]::GetTempPath()) "inventory-$leaf-$stamp.txt"
}

$lines = New-Object System.Collections.Generic.List[string]
function Add-Line([string]$s) { $lines.Add($s) }

Add-Line "INVENTORY (read-only)  generated: $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')"
Add-Line "ConfigDir : $ConfigDir"
Add-Line "Machine   : $env:COMPUTERNAME   User: $env:USERNAME"
Add-Line ""
Add-Line "=== Drives on this machine ==="
foreach ($d in (Get-PSDrive -PSProvider FileSystem)) {
    Add-Line ("{0}:  used={1:N1} GB  free={2:N1} GB" -f $d.Name, ($d.Used / 1GB), ($d.Free / 1GB))
}
Add-Line ""
Add-Line "=== Top-level items ==="
foreach ($i in (Get-ChildItem -LiteralPath $ConfigDir -Force)) {
    if ($i.PSIsContainer) {
        $size = (Get-ChildItem -LiteralPath $i.FullName -Recurse -Force -File -ErrorAction SilentlyContinue | Measure-Object Length -Sum).Sum
        if (-not $size) { $size = 0 }
        Add-Line ("[DIR ] {0}  {1:N1} KB  files={2}  mtime={3}" -f $i.Name, ($size / 1KB), (Get-ChildItem -LiteralPath $i.FullName -Recurse -Force -File -ErrorAction SilentlyContinue | Measure-Object).Count, $i.LastWriteTime.ToString('yyyy-MM-dd'))
    } else {
        Add-Line ("[FILE] {0}  {1:N1} KB  mtime={2}" -f $i.Name, ($i.Length / 1KB), $i.LastWriteTime.ToString('yyyy-MM-dd'))
    }
}

Add-Line ""
Add-Line "=== User-authored content (migration candidates) ==="
foreach ($name in @('skills', 'memories', 'rules', 'automations', 'plans', 'attachments', 'AGENTS.md', 'config.toml', 'SOUL.md', 'IDENTITY.md', 'USER.md', 'MEMORY.md', 'settings.json', 'mcp.json')) {
    $p = Join-Path $ConfigDir $name
    if (Test-Path -LiteralPath $p) {
        if ((Get-Item -LiteralPath $p).PSIsContainer) {
            $files = Get-ChildItem -LiteralPath $p -Recurse -Force -File -ErrorAction SilentlyContinue
            Add-Line ("{0}  files={1}" -f $name, ($files | Measure-Object).Count)
        } else {
            Add-Line ("{0}  {1:N1} KB" -f $name, ((Get-Item -LiteralPath $p).Length / 1KB))
        }
    }
}

Add-Line ""
Add-Line "=== Sensitive files present (names only) ==="
$sensitiveNames = @('auth.json', '.env', 'cap_sid', 'credentials.json', 'token.json', '*.key', '*.pem')
foreach ($pat in $sensitiveNames) {
    foreach ($f in (Get-ChildItem -LiteralPath $ConfigDir -Force -File -Filter $pat -ErrorAction SilentlyContinue)) {
        Add-Line ("FILE  {0}  ({1:N1} KB) -- do NOT copy wholesale" -f $f.Name, ($f.Length / 1KB))
    }
}
foreach ($f in (Get-ChildItem -LiteralPath $ConfigDir -Recurse -Force -File -Include *.toml, *.env, *.json -ErrorAction SilentlyContinue)) {
    if ($f.Length -gt 2MB) { continue }
    $n = 0
    foreach ($line in [System.IO.File]::ReadLines($f.FullName)) {
        $n++
        if ($line -match '(?i)(auth_token|api_key|apikey|secret|password|bearer)\s*[:=]') {
            Add-Line ("LINE  {0}:{1}  matches credential-like key (value redacted)" -f $f.FullName.Substring($ConfigDir.Length + 1), $n)
        }
    }
}

Add-Line ""
Add-Line "=== Next ==="
Add-Line "1. Record the drive map above; drive letters usually change after reinstall."
Add-Line "2. Run backup_config.ps1 to an external drive, then verify the manifest."
Add-Line "3. Keep this report with the backup; it is the input for post-reinstall path mapping."

$utf8 = New-Object System.Text.UTF8Encoding($false)
[System.IO.File]::WriteAllText($ReportPath, ($lines -join "`r`n") + "`r`n", $utf8)
Write-Output "Report written: $ReportPath"
