param([string]$ScratchRoot=([IO.Path]::GetTempPath()))
$ErrorActionPreference='Stop'
$root=Split-Path $PSScriptRoot
foreach($file in @(Get-ChildItem -LiteralPath $root -Filter '*.ps1' -Recurse)){
    $tokens=$null;$errors=$null
    $null=[Management.Automation.Language.Parser]::ParseFile($file.FullName,[ref]$tokens,[ref]$errors)
    if($errors.Count){throw ($errors|Out-String)}
}
foreach($test in @('Test-Engine.ps1','Test-Entry.ps1','Test-Loader.ps1','Test-Migrated.ps1','Test-OneDrive.ps1','Test-Intro.ps1')){
    & (Join-Path $PSScriptRoot $test) -ScratchRoot $ScratchRoot
}
Write-Host "PASS: all checks ($($PSVersionTable.PSVersion)). No Windows settings or apps were changed."
