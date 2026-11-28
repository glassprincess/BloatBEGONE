#Requires -Version 5.1
param([Parameter(Mandatory=$true)][string]$OutputDirectory)
$ErrorActionPreference='Stop'
$root=Split-Path $PSScriptRoot
$output=[IO.Path]::GetFullPath($OutputDirectory)
if($output -ieq $root -or $output.StartsWith($root+[IO.Path]::DirectorySeparatorChar,[StringComparison]::OrdinalIgnoreCase)){throw 'Build outside the source repository.'}
$changes=@(git -C $root status --porcelain)
if($LASTEXITCODE -ne 0 -or $changes.Count){throw 'Commit the tested sources before building a release.'}
[IO.Directory]::CreateDirectory($output)|Out-Null
$files=@('BloatBEGONE.ps1','Get-BloatBEGONE.ps1','BloatBEGONE-v1.0.1.zip','SHA256SUMS.txt')
foreach($name in $files){if(Test-Path -LiteralPath (Join-Path $output $name)){throw "Release file already exists: $name"}}
foreach($name in $files[0..1]){[IO.File]::Copy((Join-Path $root $name),(Join-Path $output $name))}
$archive=Join-Path $output $files[2]
git -C $root archive --format=zip "--output=$archive" HEAD
if($LASTEXITCODE -ne 0){throw 'git archive failed.'}
$lines=foreach($name in $files[0..2]){(Get-FileHash -LiteralPath (Join-Path $output $name) -Algorithm SHA256).Hash.ToLowerInvariant()+'  '+$name}
[IO.File]::WriteAllLines((Join-Path $output 'SHA256SUMS.txt'),$lines,(New-Object Text.UTF8Encoding($false)))
Write-Host "Release assets: $output"
