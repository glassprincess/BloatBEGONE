#Requires -Version 5.1
[CmdletBinding()]
param(
    [ValidatePattern('^[A-Za-z0-9-]+/[A-Za-z0-9_.-]+$')][string]$Repository='glassprincess/BloatBEGONE',
    [ValidatePattern('^v[0-9]+\.[0-9]+\.[0-9]+$')][string]$Version='v1.0.0'
)
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot
$hash = (Get-FileHash -LiteralPath (Join-Path $root 'BloatBEGONE.ps1') -Algorithm SHA256).Hash
$template = [IO.File]::ReadAllText((Join-Path $PSScriptRoot 'Loader.template.ps1'))
$content = $template.Replace('__REPOSITORY__',$Repository).Replace('__VERSION__',$Version).Replace('__SHA256__',$hash)
[IO.File]::WriteAllText((Join-Path $root 'Get-BloatBEGONE.ps1'), $content, (New-Object Text.UTF8Encoding($false)))
Write-Host "Built loader for $Repository $Version; script SHA-256: $hash"
