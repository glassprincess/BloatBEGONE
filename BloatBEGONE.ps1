#Requires -Version 5.1
<#
.SYNOPSIS
Removes selected optional Windows apps for the current account.
.DESCRIPTION
Settings and app inventory are saved before changes. Snapshots do not contain
app packages or user data. Restore reports apps that need reinstalling.
#>
[CmdletBinding(SupportsShouldProcess=$true,ConfirmImpact='Medium')]
param(
    [ValidateSet('Menu','Apply','Audit','Backup','Restore')][string]$Mode='Menu',
    [string]$AdvancedOptions='',
    [switch]$NoAnimation,
    [string]$StatePath=(Join-Path ([Environment]::GetFolderPath('LocalApplicationData')) 'BloatBEGONE\state.json'),
    [Parameter(DontShow=$true)][switch]$Elevated,
    [Parameter(DontShow=$true)][string]$ExpectedSid=''
)
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'

function Get-BBCatalog {
    $rows=@'
Normal|Microsoft.BingNews|News
Normal|Microsoft.BingFinance|Finance (legacy)
Normal|Microsoft.BingSports|Sports (legacy)
Normal|Microsoft.BingTravel|Travel (legacy)
Normal|Microsoft.BingFoodAndDrink|Food and Drink (legacy)
Normal|Microsoft.BingHealthAndFitness|Health and Fitness (legacy)
Normal|Microsoft.Getstarted|Windows Tips
Normal|Microsoft.WindowsFeedbackHub|Feedback Hub
Normal|Microsoft.MicrosoftOfficeHub|Microsoft 365 app hub (not desktop Office)
Normal|Microsoft.MicrosoftSolitaireCollection|Solitaire Collection
Advanced|Clipchamp.Clipchamp|Clipchamp video editor
Advanced|Microsoft.BingWeather|Weather
Advanced|Microsoft.OutlookForWindows|New Outlook (local mail/cache may be lost)
Advanced|MicrosoftTeams|Teams personal (legacy)
Advanced|MSTeams|Teams (including work/school)
Advanced|Microsoft.Todos|Microsoft To Do
Advanced|Microsoft.People|People and contacts
Advanced|Microsoft.SkypeApp|Skype (legacy)
Advanced|Microsoft.3DBuilder|3D Builder
Advanced|Microsoft.Microsoft3DViewer|3D Viewer
Advanced|Microsoft.Print3D|Print 3D
Advanced|Microsoft.MixedReality.Portal|Mixed Reality Portal (VR support UI)
Advanced|Microsoft.PowerAutomateDesktop|Power Automate Desktop (automation flows)
Advanced|Microsoft.Windows.DevHome|Dev Home
Advanced|Microsoft.WindowsMaps|Maps (offline maps UI)
Advanced|Microsoft.YourPhone|Phone Link (phone integration)
Advanced|Microsoft.XboxApp|Xbox Console Companion (legacy)
Advanced|Microsoft.GamingApp|Xbox app (Game Pass library UI)
Advanced|Microsoft.XboxGamingOverlay|Xbox Game Bar (Win+G and capture)
Advanced|Microsoft.ZuneVideo|Movies and TV
Advanced|Microsoft.Copilot|Copilot standalone app
Advanced|Microsoft.549981C3F5F10|Cortana (legacy)
'@
    foreach($line in $rows.Split("`n")){
        $parts=$line.Trim().Split('|')
        [pscustomobject]@{Id=$parts[1];Kind='Appx';Name=$parts[1];Label=$parts[2];Group=$parts[0];Path=''}
    }
    $cdm='HKCU\Software\Microsoft\Windows\CurrentVersion\ContentDeliveryManager'
    foreach($name in @('SilentInstalledAppsEnabled','SystemPaneSuggestionsEnabled','SubscribedContent-338388Enabled')){
        [pscustomobject]@{Id='preference.'+$name;Kind='Registry';Name=$name;Label=$name;Group='Normal';Path=$cdm}
    }
    [pscustomobject]@{Id='preference.ShowSyncProviderNotifications';Kind='Registry';Name='ShowSyncProviderNotifications';Label='Explorer provider suggestions';Group='Normal';Path='HKCU\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced'}
}

function Get-BBSelection {
    param([string]$AdvancedOptions='')
    $catalog=@(Get-BBCatalog)
    $ids=@($AdvancedOptions.Split(',')|ForEach-Object {$_.Trim()}|Where-Object {$_}|Select-Object -Unique)
    foreach($id in $ids){if($id -notin @($catalog|Where-Object Group -eq Advanced|ForEach-Object Id)){throw "Unknown Advanced app ID: $id"}}
    $catalog|Where-Object {$_.Group -eq 'Normal' -or $_.Id -in $ids}
}

function Get-BBDependencyIndex {
    param([object[]]$Packages)
    $index=@{}
    foreach($pkg in $Packages){
        foreach($dependency in @($pkg.Dependencies)){
            if($null -eq $dependency){continue}
            $full=[string]$dependency.PackageFullName
            if(-not $index.ContainsKey($full)){$index[$full]=New-Object 'Collections.Generic.List[string]'}
            if(-not $index[$full].Contains([string]$pkg.Name)){$index[$full].Add([string]$pkg.Name)}
        }
    }
    return $index
}
function Invoke-BBAppx {
    param([ValidateSet('Query','Remove')][string]$Action='Query',[string]$Name='')
    if($Action -eq 'Remove' -and $Name -notin @(Get-BBCatalog|Where-Object Kind -eq Appx|ForEach-Object Name)){throw 'App is not in the removal catalog.'}
    $payload=@{Action=$Action;Name=$Name;Sid=[Security.Principal.WindowsIdentity]::GetCurrent().User.Value}|ConvertTo-Json -Compress
    $data=[Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes($payload))
    # Appx is native to Windows PowerShell; PS7 uses the same fixed child adapter.
    $code=@'
$ErrorActionPreference='Stop'
$ProgressPreference='SilentlyContinue'
try {
    function Get-BBDependencyIndex { __INDEX_BODY__ }
    $p=[Text.Encoding]::UTF8.GetString([Convert]::FromBase64String('__DATA__'))|ConvertFrom-Json
    if([Security.Principal.WindowsIdentity]::GetCurrent().User.Value -cne $p.Sid){throw 'Appx account changed.'}
    Import-Module Appx -ErrorAction Stop
    $all=@(Get-AppxPackage -PackageTypeFilter Main,Bundle -ErrorAction Stop)
    $dependents=Get-BBDependencyIndex $all
    if($p.Action -eq 'Remove'){
        $targets=@($all|Where-Object Name -eq $p.Name)
        $bundles=@($targets|Where-Object IsBundle)
        if($bundles.Count){$targets=$bundles}
        foreach($pkg in $targets){
            $required=@(if($dependents.ContainsKey($pkg.PackageFullName)){$dependents[$pkg.PackageFullName]|Where-Object {$_ -ne $pkg.Name}})
            if($pkg.IsFramework -or $pkg.NonRemovable -or $pkg.IsResourcePackage -or $required.Count -gt 0 -or [string]$pkg.SignatureKind -notin @('Store','System')){throw 'Protected app or dependency; removal refused.'}
            Remove-AppxPackage -Package $pkg.PackageFullName -ErrorAction Stop
        }
        $result=@()
    } else {
        $result=@(foreach($pkg in $all){
            $required=@(if($dependents.ContainsKey($pkg.PackageFullName)){$dependents[$pkg.PackageFullName]|Where-Object {$_ -ne $pkg.Name}})
            [pscustomobject]@{Name=$pkg.Name;PackageFullName=$pkg.PackageFullName;Version=[string]$pkg.Version;IsFramework=[bool]$pkg.IsFramework;NonRemovable=[bool]$pkg.NonRemovable;IsResourcePackage=[bool]$pkg.IsResourcePackage;SignatureKind=[string]$pkg.SignatureKind;RequiredBy=$required}
        })
    }
    $json=ConvertTo-Json -InputObject $result -Depth 5 -Compress
    [Console]::Out.WriteLine('BBJSON:'+ [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes($json)))
    exit 0
} catch { [Console]::Error.WriteLine($_.Exception.Message); exit 1 }
'@
    $code=$code.Replace('__INDEX_BODY__',${function:Get-BBDependencyIndex}.ToString())
    $encoded=[Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($code.Replace('__DATA__',$data)))
    $exe=Join-Path $env:WINDIR 'System32\WindowsPowerShell\v1.0\powershell.exe'
    $lines=@(& $exe -NoProfile -ExecutionPolicy Bypass -EncodedCommand $encoded)
    if($LASTEXITCODE -ne 0){throw "Appx $Action failed (exit $LASTEXITCODE). No absent-app assumption was made."}
    $output=@($lines|Where-Object {$_ -is [string] -and $_.StartsWith('BBJSON:')})
    if($output.Count -ne 1){throw 'Invalid Appx adapter response.'}
    $json=[Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($output[0].Substring(7)))
    @($json|ConvertFrom-Json)
}
function Get-BBPackages { @(Invoke-BBAppx -Action Query) }
function Remove-BBPackage {param([string]$Name);Invoke-BBAppx -Action Remove -Name $Name|Out-Null}

function Test-BBPackageProtected {
    param($Package)
    return $Package.IsFramework -or $Package.NonRemovable -or $Package.IsResourcePackage -or @($Package.RequiredBy).Count -gt 0 -or $Package.SignatureKind -notin @('Store','System') -or $Package.Name -notin @(Get-BBCatalog|Where-Object Kind -eq Appx|ForEach-Object Name)
}
function Read-BBState {
    param($Operation,[object[]]$Packages)
    if($Operation.Kind -eq 'Registry'){return Read-BBRegistry $Operation.Path $Operation.Name}
    $found=@($Packages|Where-Object Name -eq $Operation.Name)
    [pscustomobject]@{Installed=($found.Count -gt 0);Versions=@($found|ForEach-Object Version|Select-Object -Unique)}
}
function Get-BBDesiredState {
    param($Operation)
    if($Operation.Kind -eq 'Registry'){return [pscustomobject]@{Exists=$true;Type='DWord';Value=0}}
    [pscustomobject]@{Installed=$false;Versions=@()}
}
function Test-BBStateEqual {
    param($Operation,$Left,$Right)
    if($Operation.Kind -eq 'Appx'){return $Left.Installed -eq $Right.Installed}
    if($Left.Exists -ne $Right.Exists){return $false}
    if(-not $Left.Exists){return $true}
    return $Left.Type -eq $Right.Type -and (ConvertTo-Json -InputObject $Left.Value -Compress) -ceq (ConvertTo-Json -InputObject $Right.Value -Compress)
}
function Test-BBSavedState {
    param($Operation,$State)
    if($null -eq $State){throw 'Missing saved state.'}
    if($Operation.Kind -eq 'Appx'){
        if($State.Installed -isnot [bool]){throw 'Invalid saved app state.'}
        return
    }
    if($State.Exists -isnot [bool]){throw 'Invalid saved preference.'}
    if(-not $State.Exists){return}
    if($State.Type -notin @('DWord','QWord','String','ExpandString','MultiString','Binary','None') -or $null -eq $State.PSObject.Properties['Value']){throw 'Invalid saved registry type/value.'}
    switch($State.Type){
        'DWord' {$null=[int]$State.Value}
        'QWord' {$null=[long]$State.Value}
        'Binary' {$null=[byte[]]$State.Value}
        'None' {$null=[byte[]]$State.Value}
    }
}
function Read-BBBackup {
    param([string]$Path,[string]$UserSid,[string]$MachineId)
    if(-not [IO.File]::Exists([IO.Path]::GetFullPath($Path))){return $null}
    if((Get-Item -LiteralPath $Path).Length -gt 2097152){throw 'Backup exceeds 2 MiB.'}
    $backup=[IO.File]::ReadAllText([IO.Path]::GetFullPath($Path))|ConvertFrom-Json
    if($backup.Schema -ne 1 -or $backup.Project -cne 'BloatBEGONE' -or $backup.UserSid -cne $UserSid -or $backup.MachineId -cne $MachineId){throw 'Backup belongs to another project, account, machine or schema.'}
    $allowed=@{};foreach($op in @(Get-BBCatalog)){$allowed[$op.Id]=$op}
    $seen=@{}
    foreach($entry in @($backup.Entries)){
        if(-not $allowed.ContainsKey($entry.Id) -or $seen.ContainsKey($entry.Id)){throw 'Unknown or duplicate backup operation.'}
        $seen[$entry.Id]=$true
        Test-BBSavedState $allowed[$entry.Id] $entry.Before
        if($null -ne $entry.After){Test-BBSavedState $allowed[$entry.Id] $entry.After}
    }
    return $backup
}
function New-BBBackup {
    param([string]$UserSid,[string]$MachineId)
    [pscustomobject]@{Schema=1;Project='BloatBEGONE';Version='1.0.2';CreatedUtc=[DateTime]::UtcNow.ToString('o');UserSid=$UserSid;MachineId=$MachineId;Entries=@()}
}
function Invoke-BBEngine {
    param([object[]]$Operations,[ValidateSet('Apply','Audit','Restore')][string]$Mode,[string]$StatePath,[string]$UserSid,[string]$MachineId,[switch]$Preview)
    $backup=$null
    if($Mode -ne 'Audit'){
        $backup=Read-BBBackup $StatePath $UserSid $MachineId
        if($Mode -eq 'Restore' -and $null -eq $backup){throw 'Backup does not exist.'}
        if($null -eq $backup){$backup=New-BBBackup $UserSid $MachineId}
    }
    if($Mode -eq 'Restore'){$Operations=@(Get-BBCatalog|Where-Object Id -in @($backup.Entries|ForEach-Object Id))}
    $packages=@(Get-BBPackages)
    foreach($op in $Operations){
        $status='Error';$detail='';$current=$null
        try{
            $current=Read-BBState $op $packages
            $desired=Get-BBDesiredState $op
            $entry=if($null -ne $backup){@($backup.Entries|Where-Object Id -eq $op.Id)|Select-Object -First 1}else{$null}
            if($Mode -eq 'Restore'){
                $desired=$entry.Before
                if(Test-BBStateEqual $op $current $desired){$status='AlreadyRestored'}
                elseif($op.Kind -eq 'Appx'){
                    if($desired.Installed){$status='ReinstallRequired';$detail='Reinstall from Microsoft Store: https://apps.microsoft.com/search?query='+[Uri]::EscapeDataString($op.Name)+'. Snapshot contains no app data.'}
                    else{$status='Conflict';$detail='App was installed after backup; it is preserved.'}
                }
                elseif($null -ne $entry.After -and -not (Test-BBStateEqual $op $current $entry.After)){$status='Conflict';$detail='Preference changed after this snapshot; preserved.'}
                elseif($null -eq $entry.After){$status='Conflict';$detail='No recorded result of Apply for this preference; current value is preserved.'}
                elseif($Preview){$status='WouldRestore'}
                else{Write-BBRegistry $op.Path $op.Name $desired;$actual=Read-BBRegistry $op.Path $op.Name;if(-not (Test-BBStateEqual $op $actual $desired)){throw 'Verification after restore failed.'};$status='Restored'}
            } elseif(Test-BBStateEqual $op $current $desired){$status=if($op.Kind -eq 'Appx'){'AlreadyAbsent'}else{'AlreadySet'}}
            elseif($op.Kind -eq 'Appx' -and @($packages|Where-Object {$_.Name -eq $op.Name -and (Test-BBPackageProtected $_)}).Count -gt 0){$status='Protected';$detail='Non-removable, framework, unsigned package or dependency; skipped.'}
            elseif($Mode -eq 'Audit'){$status=if($op.Kind -eq 'Appx'){'Installed'}else{'NotSet'}}
            elseif($Preview){$status='WouldChange'}
            else{
                if($null -eq $entry){
                    Test-BBSavedState $op $current
                    $entry=[pscustomobject]@{Id=$op.Id;Before=$current;After=$null}
                    $backup.Entries=@($backup.Entries)+@($entry)
                }
                Save-BBBackup $backup $StatePath
                try{
                    if($op.Kind -eq 'Appx'){Remove-BBPackage $op.Name;$packages=@(Get-BBPackages)}else{Write-BBRegistry $op.Path $op.Name $desired}
                    $actual=Read-BBState $op $packages
                    if(-not (Test-BBStateEqual $op $actual $desired)){throw 'Verification after change failed.'}
                    $status=if($op.Kind -eq 'Appx'){'Removed'}else{'Changed'}
                }finally{
                    try{if($op.Kind -eq 'Appx'){$packages=@(Get-BBPackages)};$entry.After=Read-BBState $op $packages}catch{$entry.After=$null}
                    Save-BBBackup $backup $StatePath
                }
            }
        }catch{$status='Error';$detail=$_.Exception.Message}
        [pscustomobject]@{Id=$op.Id;Group=$op.Group;App=$op.Label;Status=$status;Detail=$detail}
    }
}

function Get-BBIdentity {
    $identity=[Security.Principal.WindowsIdentity]::GetCurrent()
    try{$sid=$identity.User.Value}finally{$identity.Dispose()}
    $machine=Read-BBRegistry 'HKLM\SOFTWARE\Microsoft\Cryptography' 'MachineGuid'
    if(-not $machine.Exists){throw 'Cannot identify this Windows installation.'}
    [pscustomobject]@{UserSid=$sid;MachineId=[string]$machine.Value}
}
function Assert-BBAccount {
    param([string]$ExpectedSid)
    if($ExpectedSid -and [Security.Principal.WindowsIdentity]::GetCurrent().User.Value -cne $ExpectedSid){throw 'UAC switched accounts. Run from the intended user account; no changes were made.'}
}
function Invoke-BloatBEGONE {
    [CmdletBinding(SupportsShouldProcess=$true)]
    param([string]$Mode,[string]$AdvancedOptions='',[string]$StatePath,[switch]$NoAnimation,[string]$ExpectedSid='')
    if($env:OS -ne 'Windows_NT' -or -not [Environment]::Is64BitProcess){throw 'Use 64-bit PowerShell on Windows 10/11.'}
    Assert-BBAccount $ExpectedSid
    $identity=Get-BBIdentity
    $ops=@(Get-BBSelection $AdvancedOptions)
    $preview=[bool]$WhatIfPreference
    if($Mode -ne 'Audit' -and -not $preview -and -not (Test-BBAdministrator)){throw 'Administrator rights are required.'}
    $mutex=New-Object Threading.Mutex($false,('Local\BloatBEGONE.'+$identity.UserSid))
    $locked=$false
    try{
        try{$locked=$mutex.WaitOne(0)}catch [Threading.AbandonedMutexException]{$locked=$true}
        if(-not $locked){throw 'Another BloatBEGONE operation is running.'}
        if($Mode -eq 'Backup'){
            if($PSCmdlet.ShouldProcess($StatePath,'Save settings and app inventory (no app data)')){
                $b=New-BBBackup $identity.UserSid $identity.MachineId
                $packages=@(Get-BBPackages)
                $b.Entries=@(foreach($op in @(Get-BBCatalog)){
                    $state=Read-BBState $op $packages;Test-BBSavedState $op $state
                    [pscustomobject]@{Id=$op.Id;Before=$state;After=$null}
                })
                Save-BBBackup $b $StatePath -CreateOnly
                Write-Host "Snapshot: $StatePath"
                Write-Host 'Contains settings and app inventory. App packages and user data are not included.'
            }
            return 0
        }
        if($Mode -eq 'Audit'){$ops=@(Get-BBCatalog)}
        if($Mode -ne 'Audit' -and -not $preview -and -not $PSCmdlet.ShouldProcess($Mode,'Process selected Windows apps/preferences')){return 0}
        $results=@(Invoke-BBEngine -Operations $ops -Mode $Mode -StatePath $StatePath -UserSid $identity.UserSid -MachineId $identity.MachineId -Preview:$preview)
        foreach($group in @('Normal','Advanced')){
            Write-Host "`n[$($group.ToUpperInvariant())]" -ForegroundColor White
            $results|Where-Object Group -eq $group|Format-Table App,Status -AutoSize -Wrap|Out-Host
        }
        foreach($r in @($results|Where-Object {$_.Detail})){Write-Host "$($r.Id): $($r.Detail)" -ForegroundColor DarkGray}
        Write-Host 'Advanced Installed/NotSet entries are optional. Preference status is a local value check.'
        if($Mode -ne 'Audit' -and -not $preview){
            $dir=[IO.Path]::GetDirectoryName([IO.Path]::GetFullPath($StatePath))
            [IO.Directory]::CreateDirectory($dir)|Out-Null
            $report=Join-Path $dir ('results-'+[DateTime]::Now.ToString('yyyyMMdd-HHmmss-fffffff')+'.json')
            [IO.File]::WriteAllText($report,(ConvertTo-Json -InputObject $results -Depth 7),(New-Object Text.UTF8Encoding($false)))
            Write-Host "Results: $report"
            if([IO.File]::Exists([IO.Path]::GetFullPath($StatePath))){Write-Host "Snapshot: $StatePath"}
        }
        if(@($results|Where-Object Status -eq Error).Count){return 1}
        if(@($results|Where-Object Status -in @('Conflict','ReinstallRequired')).Count){return 2}
        return 0
    }finally{if($locked){$mutex.ReleaseMutex()};$mutex.Dispose()}
}

function Read-BBChoice {
    if(Test-BBInteractive){return [Console]::ReadKey($true).Key.ToString()}
    $answer=Read-Host '[y/n]';if($answer -eq 'y'){return 'Enter'};return 'Backspace'
}
function Select-BBAdvanced {
    $installed=@(Get-BBPackages)
    $installedNames=@($installed|ForEach-Object Name)
    $selected=@()
    foreach($app in @(Get-BBCatalog|Where-Object {$_.Group -eq 'Advanced' -and $_.Name -in $installedNames})){
        Write-Host "`nRemove $($app.Label)? [ENTER yes / BACKSPACE no / ESC cancel]"
        do{$key=Read-BBChoice}while($key -notin @('Enter','Backspace','Escape'))
        if($key -eq 'Escape'){return $null}
        if($key -eq 'Enter'){$selected+=@($app.Id)}
    }
    return [pscustomobject]@{AdvancedOptions=($selected -join ',')}
}
function Get-BBBanner {
    param([int]$Columns=120)
    $banner=@'
 ▄▀▀█▄▄   ▄▀▀▀▀▄    ▄▀▀▀▀▄   ▄▀▀█▄   ▄▀▀▀█▀▀▄  ▄▀▀█▄▄   ▄▀▀█▄▄▄▄  ▄▀▀▀▀▄    ▄▀▀▀▀▄   ▄▀▀▄ ▀▄  ▄▀▀█▄▄▄▄
▐ ▄▀   █ █    █    █      █ ▐ ▄▀ ▀▄ █    █  ▐ ▐ ▄▀   █ ▐  ▄▀   ▐ █         █      █ █  █ █ █ ▐  ▄▀   ▐
  █▄▄▄▀  ▐    █    █      █   █▄▄▄█ ▐   █       █▄▄▄▀    █▄▄▄▄▄  █    ▀▄▄  █      █ ▐  █  ▀█   █▄▄▄▄▄
  █   █      █     ▀▄    ▄▀  ▄▀   █    █        █   █    █    ▌  █     █ █ ▀▄    ▄▀   █   █    █    ▌
 ▄▀▄▄▄▀    ▄▀▄▄▄▄▄▄▀ ▀▀▀▀   █   ▄▀   ▄▀        ▄▀▄▄▄▀   ▄▀▄▄▄▄   ▐▀▄▄▄▄▀ ▐   ▀▀▀▀   ▄▀   █    ▄▀▄▄▄▄
█    ▐     █                ▐   ▐   █         █    ▐    █    ▐   ▐                  █    ▐    █    ▐
▐          ▐                        ▐         ▐         ▐                           ▐         ▐
'@
    $width=($banner.Split("`n")|ForEach-Object Length|Measure-Object -Maximum).Maximum
    if($Columns -lt $width){return 'BloatBEGONE'}
    return $banner
}

function Start-BBMenu {
    param([string]$StatePath,[switch]$NoAnimation,[string]$ExpectedSid='')
    Assert-BBAccount $ExpectedSid
    if(-not (Test-BBInteractive)){throw 'Menu requires an interactive terminal. Use -Mode Audit, Apply, Backup or Restore.'}
    Show-BBIntro -NoAnimation:$NoAnimation
    while($true){
        Clear-Host
        $columns=80
        try{$columns=[Console]::WindowWidth}catch{}
        Write-Host (Get-BBBanner -Columns $columns) -ForegroundColor White
        Write-Host "`n  1  Start BloatBEGONE script`n  2  Check status`n  3  Create backup`n  4  Restore backup`n  0  Exit`n"
        $choice=Read-Host 'Select'
        if($choice -eq '0'){return 0}
        try{
            switch($choice){
                '1' {
                    $profile=Read-Host '1 Normal / 2 [ADVANCED] / 0 Cancel'
                    if($profile -notin @('1','2')){continue}
                    $advanced=''
                    if($profile -eq '2'){$selection=Select-BBAdvanced;if($null -eq $selection){continue};$advanced=$selection.AdvancedOptions}
                    $present=@(Get-BBPackages)
                    $presentNames=@($present|ForEach-Object Name)
                    $selected=@(Get-BBSelection $advanced|Where-Object {$_.Kind -eq 'Appx' -and $_.Name -in $presentNames})
                    Write-Host "`nApps selected for this account:"
                    $selected|Format-Table Label,Group -AutoSize|Out-Host
                    Write-Host 'Also applies 4 advertising preferences. App data is NOT backed up.'
                    if((Read-Host 'Type REMOVE to start') -cne 'REMOVE'){continue}
                    $null=Invoke-BloatBEGONE -Mode Apply -AdvancedOptions $advanced -StatePath $StatePath -ExpectedSid $ExpectedSid
                }
                '2' {$null=Invoke-BloatBEGONE -Mode Audit -StatePath $StatePath -ExpectedSid $ExpectedSid}
                '3' {$dir=[IO.Path]::GetDirectoryName([IO.Path]::GetFullPath($StatePath));$snapshot=Join-Path $dir ('backup-'+[DateTime]::Now.ToString('yyyyMMdd-HHmmss')+'-'+[guid]::NewGuid().ToString('N').Substring(0,6)+'.json');$null=Invoke-BloatBEGONE -Mode Backup -StatePath $snapshot -ExpectedSid $ExpectedSid;$StatePath=$snapshot;Write-Host 'This snapshot will be used for the next run in this menu.'}
                '4' {
                    $dir=[IO.Path]::GetDirectoryName([IO.Path]::GetFullPath($StatePath))
                    if(Test-Path -LiteralPath $dir){Get-ChildItem -LiteralPath $dir -Filter '*.json'|Where-Object Name -NotLike 'results-*'|Select-Object Name,LastWriteTime|Format-Table|Out-Host}
                    $restore=Read-Host "Snapshot path [ENTER: $StatePath]"
                    if(-not $restore){$restore=$StatePath}
                    $null=Invoke-BloatBEGONE -Mode Restore -StatePath $restore -ExpectedSid $ExpectedSid
                }
                default {continue}
            }
        }catch{Write-Host $_.Exception.Message -ForegroundColor Red}
        $null=Read-Host 'ENTER to return'
    }
}

# Shared console, registry, atomic snapshot and UAC helpers are included below.

function Open-BBRegistryRoot {
    param([string]$Path)
    $hive = switch ($Path.Split('\')[0]) {
        'HKLM' { [Microsoft.Win32.RegistryHive]::LocalMachine }
        'HKCU' { [Microsoft.Win32.RegistryHive]::CurrentUser }
        default { throw 'Unsupported registry hive.' }
    }
    [Microsoft.Win32.RegistryKey]::OpenBaseKey($hive, [Microsoft.Win32.RegistryView]::Registry64)
}


function Read-BBRegistry {
    param([string]$Path, [string]$Name)
    $root = Open-BBRegistryRoot $Path
    $key = $null
    try {
        $key = $root.OpenSubKey($Path.Substring(5), $false)
        if ($null -eq $key -or $Name -notin $key.GetValueNames()) {
            return [pscustomobject]@{ Exists=$false }
        }
        [pscustomobject]@{
            Exists=$true
            Type=$key.GetValueKind($Name).ToString()
            Value=$key.GetValue($Name, $null, [Microsoft.Win32.RegistryValueOptions]::DoNotExpandEnvironmentNames)
        }
    } finally {
        if ($null -ne $key) { $key.Dispose() }
        $root.Dispose()
    }
}


function Write-BBRegistry {
    param([string]$Path, [string]$Name, $State)
    $root = Open-BBRegistryRoot $Path
    $key = $null
    try {
        if (-not $State.Exists) {
            $key = $root.OpenSubKey($Path.Substring(5), $true)
            if ($null -ne $key) { $key.DeleteValue($Name, $false) }
            return
        }
        $key = $root.CreateSubKey($Path.Substring(5))
        $type = [Microsoft.Win32.RegistryValueKind]([Enum]::Parse([Microsoft.Win32.RegistryValueKind], $State.Type))
        $value = switch ($State.Type) {
            'DWord' { [int]$State.Value }
            'QWord' { [long]$State.Value }
            'Binary' { ,([byte[]]$State.Value) }
            'None' { ,([byte[]]$State.Value) }
            'MultiString' { ,([string[]]$State.Value) }
            default { [string]$State.Value }
        }
        $key.SetValue($Name, $value, $type)
    } finally {
        if ($null -ne $key) { $key.Dispose() }
        $root.Dispose()
    }
}


function Save-BBBackup {
    param($Backup, [string]$Path, [switch]$CreateOnly)
    $full = [IO.Path]::GetFullPath($Path)
    $dir = [IO.Path]::GetDirectoryName($full)
    [IO.Directory]::CreateDirectory($dir) | Out-Null
    $temp = Join-Path $dir ([IO.Path]::GetRandomFileName())
    try {
        [IO.File]::WriteAllText($temp, ($Backup | ConvertTo-Json -Depth 15), (New-Object Text.UTF8Encoding($false)))
        if ($CreateOnly) { [IO.File]::Move($temp, $full) }
        elseif ([IO.File]::Exists($full)) { [IO.File]::Replace($temp, $full, [NullString]::Value) }
        else { [IO.File]::Move($temp, $full) }
    } finally {
        if ([IO.File]::Exists($temp)) { [IO.File]::Delete($temp) }
    }
}


function Test-BBInteractive {
    return -not [Console]::IsInputRedirected -and -not [Console]::IsOutputRedirected -and [Environment]::GetEnvironmentVariable('TERM') -ne 'dumb'
}


function Test-BBAdministrator {
    $identity=[Security.Principal.WindowsIdentity]::GetCurrent()
    try{return ([Security.Principal.WindowsPrincipal]$identity).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)}
    finally{$identity.Dispose()}
}


function Test-BBNeedsElevation {
    param([string]$Mode,[switch]$Preview)
    if($Mode -eq 'Audit' -or $Preview){return $false}
    return -not (Test-BBAdministrator)
}


function New-BBElevationCommand {
    param([string]$Path,[hashtable]$Options)
    $forward=@{}
    foreach($key in $Options.Keys){
        $forward[$key]=if($Options[$key] -is [Management.Automation.SwitchParameter]){[bool]$Options[$key]}else{$Options[$key]}
    }
    $payload=@{Path=[IO.Path]::GetFullPath($Path);Options=$forward} | ConvertTo-Json -Depth 5 -Compress
    $data=[Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes($payload))
    $command=@'
$ErrorActionPreference='Stop'
try {
    $savedProgress=$ProgressPreference
    $ProgressPreference='SilentlyContinue'
    $payload=[Text.Encoding]::UTF8.GetString([Convert]::FromBase64String('__PAYLOAD__')) | ConvertFrom-Json
    $ProgressPreference=$savedProgress
    $options=@{}
    foreach($property in $payload.Options.PSObject.Properties){$options[$property.Name]=$property.Value}
    & $payload.Path @options
    exit $LASTEXITCODE
} catch { Write-Error $_ -ErrorAction Continue; exit 1 }
'@
    [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($command.Replace('__PAYLOAD__',$data)))
}


function Start-BBElevated {
    [CmdletBinding()]
    param([string]$Path,[hashtable]$Options)
    if(-not [IO.File]::Exists([IO.Path]::GetFullPath($Path))){throw 'Cannot elevate: script file is missing.'}
    $exe=if($PSVersionTable.PSEdition -eq 'Desktop'){Join-Path $PSHOME 'powershell.exe'}else{Join-Path $PSHOME 'pwsh.exe'}
    $forward=$Options.Clone()
    $forward.Elevated=$true
    if($forward.ContainsKey('StatePath') -and $forward.StatePath){
        $forward.StatePath=$ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($forward.StatePath)
    }
    $command=New-BBElevationCommand -Path $Path -Options $forward
    $workingDirectory=if((Get-Location).Provider.Name -eq 'FileSystem'){(Get-Location).ProviderPath}else{[Environment]::CurrentDirectory}
    try{
        $process=Start-Process -FilePath $exe -ArgumentList @('-NoProfile','-ExecutionPolicy','Bypass','-OutputFormat','Text','-EncodedCommand',$command) -Verb RunAs -WorkingDirectory $workingDirectory -Wait -PassThru
        return $process.ExitCode
    }catch{
        $cause=$_.Exception
        while($null -ne $cause.InnerException){$cause=$cause.InnerException}
        if($cause -is [ComponentModel.Win32Exception] -and $cause.NativeErrorCode -eq 1223){
            Write-Warning 'Administrator request canceled. No settings were changed.'
            return 1223
        }
        throw
    }
}


function Test-BBCanAnimate {
    param([switch]$NoAnimation)
    if($NoAnimation -or -not (Test-BBInteractive)){return $false}
    try{return [Console]::WindowWidth -ge 77 -and [Console]::WindowHeight -ge 25}catch{return $false}
}


function Get-BBEyeFrame {
    param([double]$Open=1,[double]$PupilX=0,[double]$PupilY=0)
    $texture=' .,:;iloxdkO0KXNWMB@'
    $lines=for($y=0;$y -lt 23;$y++){
        $row=New-Object char[] 73
        for($x=0;$x -lt 73;$x++){
            $row[$x]=' '
            $nx=($x-36)/35.0
            if([math]::Abs($nx) -ge 1){continue}
            if($Open -lt 0.02){
                if($y -eq (11+[int][math]::Round(1.3*$nx*$nx))){$row[$x]=if([math]::Abs($nx) -lt 0.65){':'}else{'.'}}
                continue
            }
            $shape=[math]::Pow(1-$nx*$nx,0.72)
            $tilt=0.45*$nx
            $upper=11+$tilt-7.2*$shape*$Open
            $lower=11+$tilt+5.2*$shape*$Open
            $upperEdge=[math]::Abs($y-$upper)
            $lowerEdge=[math]::Abs($y-$lower)
            if($upperEdge -lt 0.58){$row[$x]=if($upperEdge -lt 0.24){'x'}else{'c'};continue}
            if($lowerEdge -lt 0.5){$row[$x]=if($lowerEdge -lt 0.2){';'}else{'.'};continue}
            if($y -lt $upper){
                $fold=$upper-1.3-0.6*$shape*$Open
                if($Open -gt 0.2 -and [math]::Abs($y-$fold) -lt 0.28 -and [math]::Abs($nx) -lt 0.91){$row[$x]='.'}
                if($Open -gt 0.4 -and $x%7 -eq 0 -and $upper-$y -lt 1.3){$row[$x]=':'}
                continue
            }
            if($y -gt $lower){
                if($Open -gt 0.3 -and [math]::Abs($y-($lower+1.5*$shape)) -lt 0.2){$row[$x]='.'}
                continue
            }
            $ix=($x-36-$PupilX)/12.8
            $iy=($y-11-$PupilY)/6.4
            $radius=[math]::Sqrt($ix*$ix+$iy*$iy)
            $highlight=(($ix+0.25)*($ix+0.25)/0.014+(($iy+0.34)*($iy+0.34))/0.009) -lt 1
            if($highlight){$row[$x]='W';continue}
            if($radius -lt 0.31){continue}
            if($radius -lt 1.03){
                $angle=[math]::Atan2($iy,$ix)
                $fiber=[math]::Abs([math]::Sin(39*$angle+11*$radius+1.7*[math]::Sin(13*$angle)))
                $ring=0.5+0.5*[math]::Cos(44*$radius)
                $shade=7+[int](7*$fiber)+[int](2*$ring)
                if($radius -gt 0.91){$shade=4+[int](4*$fiber)}
                if($radius -lt 0.43){$shade+=1}
                $row[$x]=$texture[[math]::Min($texture.Length-1,$shade)]
            }else{
                $edgeShade=[math]::Min($y-$upper,$lower-$y)
                if($edgeShade -lt 1.1){$row[$x]=':'}
                elseif((($x+3*$y)%9) -eq 0 -or [math]::Abs([math]::Sin($x*0.21+$y*0.8)) -lt 0.08){$row[$x]='.'}
            }
        }
        -join $row
    }
    return $lines -join "`n"
}


function Get-BBIntroFrames {
    for($i=0;$i -lt 18;$i++){
        $open=0.5-0.5*[math]::Cos([math]::PI*$i/17)
        [pscustomobject]@{Text=(Get-BBEyeFrame -Open $open);DurationMs=30}
    }
    for($i=0;$i -lt 36;$i++){
        $phase=2*[math]::PI*(0.5-0.5*[math]::Cos([math]::PI*$i/35))
        [pscustomobject]@{Text=(Get-BBEyeFrame -PupilX (6.5*[math]::Sin($phase)) -PupilY (1.5*([math]::Cos($phase)-1)));DurationMs=30}
    }
    for($i=0;$i -lt 18;$i++){
        $open=0.5+0.5*[math]::Cos([math]::PI*$i/17)
        [pscustomobject]@{Text=(Get-BBEyeFrame -Open $open);DurationMs=30}
    }
}


function Show-BBIntro {
    param([switch]$NoAnimation)
    if(-not (Test-BBCanAnimate -NoAnimation:$NoAnimation)){return}
    $frames=@(Get-BBIntroFrames)
    $visible=[Console]::CursorVisible
    $color=[Console]::ForegroundColor
    try{
        [Console]::Clear()
        [Console]::CursorVisible=$false
        [Console]::ForegroundColor=[ConsoleColor]::Gray
        $left=[math]::Max(0,[int](([Console]::WindowWidth-73)/2))
        $top=[math]::Max(0,[int](([Console]::WindowHeight-23)/2))
        $clock=[Diagnostics.Stopwatch]::StartNew()
        $deadline=0
        foreach($frame in $frames){
            if([Console]::KeyAvailable){$null=[Console]::ReadKey($true);break}
            $lines=$frame.Text.Split("`n")
            for($y=0;$y -lt $lines.Count;$y++){
                [Console]::SetCursorPosition($left,$top+$y)
                [Console]::Write($lines[$y])
            }
            $deadline+=$frame.DurationMs
            $remaining=$deadline-$clock.ElapsedMilliseconds
            if($remaining -gt 0){[Threading.Thread]::Sleep([int]$remaining)}
        }
    }catch{
        # Resizing or closing a terminal must not interrupt the script.
    }finally{
        [Console]::ForegroundColor=$color
        [Console]::CursorVisible=$visible
    }
}


function Start-BBEntry {
    param([string]$Path,[hashtable]$Options,[switch]$Elevated)
    Assert-BBAccount $Options.ExpectedSid
    if(Test-BBNeedsElevation -Mode $Options.Mode -Preview:$Options.WhatIf){
        if($Elevated){throw 'Elevation did not grant administrator rights.'}
        return Start-BBElevated -Path $Path -Options $Options
    }
    if($Options.Mode -eq 'Menu'){return Start-BBMenu -StatePath $Options.StatePath -NoAnimation:$Options.NoAnimation -ExpectedSid $Options.ExpectedSid}
    return Invoke-BloatBEGONE @Options
}
if($MyInvocation.InvocationName -ne '.'){
    try{
        if(-not $ExpectedSid){$ExpectedSid=[Security.Principal.WindowsIdentity]::GetCurrent().User.Value}
        if($Mode -eq 'Menu' -and $WhatIfPreference){$Mode='Apply'}
        if($Mode -eq 'Backup' -and -not $PSBoundParameters.ContainsKey('StatePath')){
            $StatePath=Join-Path ([IO.Path]::GetDirectoryName([IO.Path]::GetFullPath($StatePath))) ('backup-'+[DateTime]::Now.ToString('yyyyMMdd-HHmmss')+'-'+[guid]::NewGuid().ToString('N').Substring(0,6)+'.json')
        }
        $options=@{Mode=$Mode;AdvancedOptions=$AdvancedOptions;NoAnimation=$NoAnimation;StatePath=$StatePath;WhatIf=[bool]$WhatIfPreference;ExpectedSid=$ExpectedSid}
        if($PSBoundParameters.ContainsKey('Confirm')){$options.Confirm=$PSBoundParameters.Confirm}
        exit (Start-BBEntry -Path $PSCommandPath -Options $options -Elevated:$Elevated)
    }catch{Write-Error $_ -ErrorAction Continue;exit 1}
}
