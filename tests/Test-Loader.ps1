param([string]$ScratchRoot=([IO.Path]::GetTempPath()))
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
. (Join-Path (Split-Path $PSScriptRoot) 'Get-BloatBEGONE.ps1')
function Assert($Condition,[string]$Message){if(-not $Condition){throw "FAIL: $Message"}}
$root=Join-Path $ScratchRoot ('BloatBEGONE-loader-'+[guid]::NewGuid().ToString('N'))
[IO.Directory]::CreateDirectory($root)|Out-Null
try{
    $path=Join-Path $root 'payload.ps1'
    $script:payload='[CmdletBinding(SupportsShouldProcess=$true)]param($Mode,[switch]$NoAnimation,$AdvancedOptions,$StatePath) if($StatePath){[IO.File]::WriteAllText($StatePath,[string]$ConfirmPreference)}; exit 7'
    [IO.File]::WriteAllText($path,$script:payload)
    $hash=(Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash
    $options=@{Mode='Audit';NoAnimation=$true;AdvancedOptions='';StatePath='';Preview=$false}
    Assert ((Start-BBPayload $path $options) -eq 7) 'Loader preserves child exit status.'
    $confirmOptions=$options.Clone()
    $confirmOptions.Confirm=$true
    $confirmOptions.StatePath=Join-Path $root 'confirm.txt'
    $null=Start-BBPayload $path $confirmOptions
    Assert ([IO.File]::ReadAllText($confirmOptions.StatePath) -eq 'Low') 'Explicit Confirm true reaches child.'
    $confirmOptions.Confirm=$false
    $null=Start-BBPayload $path $confirmOptions
    Assert ([IO.File]::ReadAllText($confirmOptions.StatePath) -eq 'None') 'Explicit Confirm false reaches child.'
    function Receive-BBPayload {param($Uri,$Path);Assert ($Uri -like 'https://raw.githubusercontent.com/glassprincess/BloatBEGONE/v1.0.0/*') 'Pinned release URL.';[IO.File]::WriteAllText($Path,$script:payload)}
    $script:launched=0
    function Start-BBPayload {param($Path,$Options);$script:launched++;return 7}
    Assert ((Invoke-BBLoader -ExpectedHash $hash -Options $options -TempRoot $root) -eq 7) 'Verified download executes and returns child status.'
    Assert ($script:launched -eq 1) 'Only verified payload runs.'
    $caught=$false
    try{Invoke-BBLoader -ExpectedHash ('0'*64) -Options $options -TempRoot $root|Out-Null}catch{$caught=$true}
    Assert ($caught -and $script:launched -eq 1) 'Hash mismatch never executes downloaded code.'
    Assert (@(Get-ChildItem -LiteralPath $root -Directory).Count -eq 0) 'Download cleanup runs on success and mismatch.'
    $main=Join-Path (Split-Path $PSScriptRoot) 'BloatBEGONE.ps1'
    Assert (Test-BBPayloadHash $main $script:BBExpectedHash) 'Published loader pins this exact source.'
    Write-Host 'PASS: pinned loader, child exit, hash rejection and cleanup.'
}finally{[IO.Directory]::Delete($root,$true)}
