param([string]$ScratchRoot=([IO.Path]::GetTempPath()))
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
. (Join-Path (Split-Path $PSScriptRoot) 'BloatBEGONE.ps1')
function Assert($Condition,[string]$Message){if(-not $Condition){throw "FAIL: $Message"}}
function MustThrow([scriptblock]$Action,[string]$Message){$caught=$false;try{& $Action|Out-Null}catch{$caught=$true};Assert $caught $Message}
function Test-BBAdministrator {$false}
Assert (Test-BBNeedsElevation Menu) 'Menu requests standard UAC.'
Assert (-not (Test-BBNeedsElevation Audit)) 'Audit never elevates.'
Assert (-not (Test-BBNeedsElevation Apply -Preview)) 'WhatIf never elevates.'
MustThrow {Assert-BBAccount 'S-1-0-0'} 'Different UAC account must be rejected.'
$root=Join-Path $ScratchRoot ("BloatBEGONE-entry-'"+[guid]::NewGuid().ToString('N'))
[IO.Directory]::CreateDirectory($root)|Out-Null
try{
    $path=Join-Path $root "child '[probe].ps1"
    $result=Join-Path $root "result '[test].json"
    [IO.File]::WriteAllText($path,'[CmdletBinding(SupportsShouldProcess=$true)]param($Mode,[switch]$NoAnimation,$StatePath,$AdvancedOptions,$ExpectedSid,[switch]$Elevated) @{Mode=$Mode;NoAnimation=[bool]$NoAnimation;AdvancedOptions=$AdvancedOptions;ExpectedSid=$ExpectedSid;Elevated=[bool]$Elevated;Preview=[bool]$WhatIfPreference;Confirm=[string]$ConfirmPreference}|ConvertTo-Json|Set-Content -LiteralPath $StatePath -WhatIf:$false; exit 7')
    $options=@{Mode='Apply';NoAnimation=[Management.Automation.SwitchParameter]$true;StatePath=$result;AdvancedOptions='MSTeams,Microsoft.GamingApp';ExpectedSid='data-only';Elevated=$true;WhatIf=$true;Confirm=[Management.Automation.SwitchParameter]$false}
    $encoded=New-BBElevationCommand $path $options
    $exe=if($PSVersionTable.PSEdition -eq 'Desktop'){Join-Path $PSHOME 'powershell.exe'}else{Join-Path $PSHOME 'pwsh.exe'}
    & $exe -NoProfile -ExecutionPolicy Bypass -OutputFormat Text -EncodedCommand $encoded
    Assert ($LASTEXITCODE -eq 7) 'Encoded UAC transport preserves child exit status.'
    $actual=Get-Content -LiteralPath $result -Raw|ConvertFrom-Json
    Assert ($actual.NoAnimation -and $actual.Elevated -and $actual.Preview -and $actual.Confirm -eq 'None' -and $actual.ExpectedSid -eq 'data-only') 'Switches and original SID survive encoded transport.'
    function Start-Process {param($FilePath,$ArgumentList,$Verb,$WorkingDirectory,[switch]$Wait,[switch]$PassThru);Assert ($Verb -eq 'RunAs' -and $Wait -and $PassThru) 'UAC uses RunAs and waits.';[pscustomobject]@{ExitCode=9}}
    Assert ((Start-BBElevated $path $options) -eq 9) 'UAC exit code is returned.'
    function Start-Process {throw (New-Object ComponentModel.Win32Exception(1223))}
    Assert ((Start-BBElevated $path $options -WarningAction SilentlyContinue) -eq 1223) 'Canceled UAC returns 1223.'
    $frames=@(Get-BBIntroFrames)
    Assert ($frames.Count -ge 60) 'Eye retains smooth animation.'
    function Get-BBPackages {@()}
    function Get-BBOneDriveInstallations {@()}
    function Read-BBChoice {'Escape'}
    $selected=Select-BBAdvanced
    Assert ($null -eq $selected) 'Escape cancels optional system features even when no Advanced apps are installed.'
    Write-Host 'PASS: UAC choice/transport/cancel, same-account guard, animation and empty Advanced menu.'
}finally{[IO.Directory]::Delete($root,$true)}
