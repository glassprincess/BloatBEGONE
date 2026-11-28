param([string]$ScratchRoot=([IO.Path]::GetTempPath()))
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
$main=Join-Path (Split-Path $PSScriptRoot) 'BloatBEGONE.ps1'
if(-not (Test-Path -LiteralPath $main)){throw 'RED: BloatBEGONE engine is not implemented.'}
. $main
function Assert($Condition,[string]$Message){if(-not $Condition){throw "FAIL: $Message"}}
function MustThrow([scriptblock]$Action,[string]$Message){$caught=$false;try{& $Action|Out-Null}catch{$caught=$true};Assert $caught $Message}
$root=Join-Path $ScratchRoot ('BloatBEGONE-tests-'+[guid]::NewGuid().ToString('N'))
[IO.Directory]::CreateDirectory($root)|Out-Null
try{
    $script:packages=@{}
    $script:registry=@{}
    $script:removals=0
    $script:writes=0
    function Get-BBPackages { @($script:packages.Values) }
    function Remove-BBPackage {param($Name);$script:removals++;$script:packages.Remove($Name)}
    function Read-BBRegistry {param($Path,$Name);$key=$Path+'|'+$Name;if($script:registry.ContainsKey($key)){$script:registry[$key]}else{[pscustomobject]@{Exists=$false}}}
    function Write-BBRegistry {param($Path,$Name,$State);$script:writes++;$script:registry[$Path+'|'+$Name]=$State}
    function Package($Name,[bool]$Protected=$false){[pscustomobject]@{Name=$Name;PackageFullName=$Name+'_1.0_x64__8wekyb3d8bbwe';Version='1.0';IsFramework=$Protected;NonRemovable=$false;IsResourcePackage=$false;SignatureKind='Store';RequiredBy=@()}}
    $catalog=@(Get-BBCatalog)
    $script:dependencyReads=0
    $fakePackages=@(foreach($name in @('first','second','third')){
        $p=[pscustomobject]@{Name=$name}
        $p|Add-Member ScriptProperty Dependencies {$script:dependencyReads++;@([pscustomobject]@{PackageFullName='shared-framework'})}
        $p
    })
    $index=Get-BBDependencyIndex $fakePackages
    Assert ($script:dependencyReads -eq 3 -and @($index['shared-framework']).Count -eq 3) 'Dependency indexing reads each package once and retains all consumers.'
    Assert ((Get-BBDependencyIndex @()).Count -eq 0) 'Empty dependency inventory is supported.'
    Assert ($catalog.Count -gt 20) 'Catalog must include normal and optional apps/preferences.'
    Assert (@($catalog.Id|Select-Object -Unique).Count -eq $catalog.Count) 'Catalog IDs are unique.'
    $apps=@($catalog|Where-Object Kind -eq Appx)
    foreach($app in $apps){Assert ($app.Name -notmatch '[*?\[\]]') 'Removal names must be exact.'}
    foreach($protected in @('Microsoft.WindowsStore','Microsoft.DesktopAppInstaller','Microsoft.StorePurchaseApp','Microsoft.GamingServices','Microsoft.XboxIdentityProvider','Microsoft.Windows.Photos','Microsoft.WindowsCalculator')){Assert ($protected -notin $apps.Name) "Preserve $protected"}
    MustThrow {Get-BBSelection -AdvancedOptions 'not-a-feature'} 'Unknown Advanced ID must fail before mutation.'
    $normal=@(Get-BBSelection)
    Assert (@($normal|Where-Object Group -eq Advanced).Count -eq 0) 'Normal excludes every Advanced app.'
    $advanced=$apps|Where-Object Group -eq Advanced|Select-Object -First 1
    Assert (@(Get-BBSelection -AdvancedOptions $advanced.Id|Where-Object Id -eq $advanced.Id).Count -eq 1) 'Explicit Advanced selection is included once.'
    $app=$apps|Where-Object Group -eq Normal|Select-Object -First 1
    $path=Join-Path $root 'baseline.json'
    $r=@(Invoke-BBEngine -Operations @($app) -Mode Apply -StatePath $path -UserSid user -MachineId machine)
    Assert ($r[0].Status -eq 'AlreadyAbsent' -and $script:removals -eq 0 -and -not (Test-Path $path)) 'Absent app is no-op without backup.'
    $script:packages[$app.Name]=Package $app.Name $true
    $r=@(Invoke-BBEngine -Operations @($app) -Mode Apply -StatePath $path -UserSid user -MachineId machine)
    Assert ($r[0].Status -eq 'Protected' -and $script:removals -eq 0) 'Framework cannot be removed.'
    $script:packages[$app.Name]=Package $app.Name
    $script:packages[$app.Name].RequiredBy=@('ordinary.program')
    $r=@(Invoke-BBEngine -Operations @($app) -Mode Apply -StatePath $path -UserSid user -MachineId machine)
    Assert ($r[0].Status -eq 'Protected') 'Dependency must be protected.'
    $script:packages[$app.Name].RequiredBy=@()
    $r=@(Invoke-BBEngine -Operations @($app) -Mode Apply -Preview -StatePath $path -UserSid user -MachineId machine)
    Assert ($r[0].Status -eq 'WouldChange' -and $script:removals -eq 0 -and -not (Test-Path $path)) 'WhatIf does not save a backup or remove apps.'
    $r=@(Invoke-BBEngine -Operations @($app) -Mode Apply -StatePath $path -UserSid user -MachineId machine)
    Assert ($r[0].Status -eq 'Removed' -and $script:removals -eq 1 -and (Test-Path $path)) 'Installed app is backed up, removed and verified.'
    $b=Read-BBBackup $path user machine
    Assert ($b.Entries[0].Before.Installed -and -not $b.Entries[0].After.Installed) 'Journal records before and verified after.'
    $r=@(Invoke-BBEngine -Operations @($app) -Mode Restore -StatePath $path -UserSid user -MachineId machine)
    Assert ($r[0].Status -eq 'ReinstallRequired' -and $script:removals -eq 1) 'App restore supplies guidance, never claims data restored.'
    MustThrow {Read-BBBackup $path stranger machine} 'Foreign user backup rejected.'
    MustThrow {Read-BBBackup $path user other} 'Foreign machine backup rejected.'
    $reg=$catalog|Where-Object Kind -eq Registry|Select-Object -First 1
    $path2=Join-Path $root 'settings.json'
    $r=@(Invoke-BBEngine -Operations @($reg) -Mode Apply -StatePath $path2 -UserSid user -MachineId machine)
    Assert ($r[0].Status -eq 'Changed' -and $script:writes -eq 1) 'Registry setting changed once.'
    $r=@(Invoke-BBEngine -Operations @($reg) -Mode Apply -StatePath $path2 -UserSid user -MachineId machine)
    Assert ($r[0].Status -eq 'AlreadySet' -and $script:writes -eq 1) 'Repeated Apply is idempotent.'
    $key=$reg.Path+'|'+$reg.Name
    $script:registry[$key]=[pscustomobject]@{Exists=$true;Type='DWord';Value=42}
    $r=@(Invoke-BBEngine -Operations @($reg) -Mode Restore -StatePath $path2 -UserSid user -MachineId machine)
    Assert ($r[0].Status -eq 'Conflict' -and $script:writes -eq 1) 'External setting changes survive Restore.'
    $script:registry[$key]=[pscustomobject]@{Exists=$true;Type='DWord';Value=0}
    $r=@(Invoke-BBEngine -Operations @($reg) -Mode Restore -StatePath $path2 -UserSid user -MachineId machine)
    Assert ($r[0].Status -eq 'Restored' -and -not $script:registry[$key].Exists) 'Restore removes a value absent before Apply.'
    $snapshot=New-BBBackup user machine
    $snapshot.Entries=@([pscustomobject]@{Id=$reg.Id;Before=[pscustomobject]@{Exists=$true;Type='DWord';Value=1};After=$null})
    $manual=Join-Path $root 'inventory-only.json'
    Save-BBBackup $snapshot $manual -CreateOnly
    $script:registry[$key]=[pscustomobject]@{Exists=$true;Type='DWord';Value=0}
    $writesBefore=$script:writes
    $r=@(Invoke-BBEngine -Operations @($reg) -Mode Restore -StatePath $manual -UserSid user -MachineId machine)
    Assert ($r[0].Status -eq 'Conflict' -and $script:writes -eq $writesBefore) 'Inventory-only snapshot cannot attribute external DWORD0 to this tool.'
    $bad=Read-BBBackup $path2 user machine
    $bad.Entries[0].Id='Microsoft.WindowsStore'
    Save-BBBackup $bad (Join-Path $root 'bad.json') -CreateOnly
    MustThrow {Read-BBBackup (Join-Path $root 'bad.json') user machine} 'Unknown saved IDs rejected.'
    $bad=Read-BBBackup $path2 user machine
    $bad.Entries=@($bad.Entries[0],$bad.Entries[0])
    Save-BBBackup $bad (Join-Path $root 'duplicate.json') -CreateOnly
    MustThrow {Read-BBBackup (Join-Path $root 'duplicate.json') user machine} 'Duplicate saved IDs rejected.'
    $script:packages[$app.Name]=Package $app.Name
    function Remove-BBPackage {param($Name);$script:removals++}
    $r=@(Invoke-BBEngine -Operations @($app) -Mode Apply -StatePath (Join-Path $root 'failed.json') -UserSid user -MachineId machine)
    Assert ($r[0].Status -eq 'Error') 'Native success without actual removal is an error.'
    Write-Host 'PASS: exact selection, protected/dependency/absent apps, WhatIf, backup validation, idempotence, restore conflicts and removal verification.'
}finally{[IO.Directory]::Delete($root,$true)}
