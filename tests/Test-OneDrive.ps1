param([string]$ScratchRoot=([IO.Path]::GetTempPath()))
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
. (Join-Path (Split-Path $PSScriptRoot) 'BloatBEGONE.ps1')
function Assert($Condition,[string]$Message){if(-not $Condition){throw "FAIL: $Message"}}
function MustThrow([scriptblock]$Action,[string]$Message){$caught=$false;try{& $Action|Out-Null}catch{$caught=$true};Assert $caught $Message}
$op=@(Get-BBCatalog|Where-Object Id -eq 'app.OneDrive')
Assert ($op.Count -eq 1 -and $op[0].Kind -eq 'OneDrive' -and $op[0].Group -eq 'Advanced') 'OneDrive must be a separate Advanced removal, not an Appx wildcard.'
Assert (@(Get-BBSelection|Where-Object Id -eq 'app.OneDrive').Count -eq 0) 'Normal preserves OneDrive.'
$op=$op[0]
$base=[IO.Path]::GetFullPath($ScratchRoot).TrimEnd('\')
$root=Join-Path $base ('BloatBEGONE-OneDrive-'+[guid]::NewGuid().ToString('N'))
[IO.Directory]::CreateDirectory($root)|Out-Null
try{
    $script:userRoot=Join-Path $root 'Local/Microsoft/OneDrive'
    $script:machineRoot=Join-Path $root 'Program Files/Microsoft OneDrive'
    $script:machine86Root=Join-Path $root 'Program Files (x86)/Microsoft OneDrive'
    $script:calls=@();$script:removeFiles=$true;$script:exitCode=0;$script:sigStatus='Valid';$script:original='OneDriveSetup.exe';$script:publisher='CN=Microsoft Corporation, O=Microsoft Corporation, C=US'
    function Get-BBOneDriveRoots {
        [pscustomobject]@{Scope='User';Root=$script:userRoot}
        [pscustomobject]@{Scope='Machine';Root=$script:machineRoot}
        [pscustomobject]@{Scope='Machine';Root=$script:machine86Root}
    }
    function Read-BBRegistry {param($Path,$Name);[pscustomobject]@{Exists=$false}}
    function Get-BBOneDriveBinaryIdentity {param($Path);[pscustomobject]@{Status=$script:sigStatus;Subject=$script:publisher;OriginalFilename=$script:original}}
    function Get-BBPackages {@()}
    function Start-Process {
        param($FilePath,$ArgumentList,$WindowStyle,[switch]$Wait,[switch]$PassThru)
        Assert ($WindowStyle -eq 'Hidden' -and $Wait -and $PassThru) 'Uninstaller is hidden and waited for.'
        if($script:journal){Assert (Test-Path -LiteralPath $script:journal) 'App inventory must be saved before uninstall.'}
        $script:calls+=@([pscustomobject]@{File=$FilePath;Args=@($ArgumentList)})
        if($script:removeFiles){
            $installRoot=if($FilePath.StartsWith($script:userRoot,[StringComparison]::OrdinalIgnoreCase)){$script:userRoot}elseif($FilePath.StartsWith($script:machine86Root,[StringComparison]::OrdinalIgnoreCase)){$script:machine86Root}else{$script:machineRoot}
            $client=Join-Path $installRoot 'OneDrive.exe'
            if([IO.File]::Exists($client)){[IO.File]::Delete($client)}
        }
        [pscustomobject]@{ExitCode=$script:exitCode}
    }
    function MakeInstall([string]$Path){
        [IO.Directory]::CreateDirectory((Join-Path $Path '26.001.0001.0001'))|Out-Null
        [IO.File]::WriteAllText((Join-Path $Path 'OneDrive.exe'),'fixture')
        [IO.File]::WriteAllText((Join-Path $Path '26.001.0001.0001/OneDriveSetup.exe'),'fixture')
    }
    $script:journal=Join-Path $root 'state.json'
    $args=@{Operations=@($op);StatePath=$script:journal;UserSid='test-user';MachineId='test-machine'}
    $rows=@(Invoke-BBEngine @args -Mode Apply)
    Assert ($rows[0].Status -eq 'AlreadyAbsent' -and $script:calls.Count -eq 0 -and -not (Test-Path $script:journal)) 'Absent OneDrive must not launch an installer or create a snapshot.'
    [IO.Directory]::CreateDirectory((Join-Path $script:userRoot '26.001.0001.0001'))|Out-Null
    [IO.File]::WriteAllText((Join-Path $script:userRoot '26.001.0001.0001/OneDriveSetup.exe'),'stub')
    Assert (@(Get-BBOneDriveInstallations).Count -eq 0) 'A leftover setup executable alone is not an installed sync client.'
    function Read-BBRegistry {param($Path,$Name);if($Path -eq 'HKCU\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\OneDriveSetup.exe' -and $Name -eq 'DisplayName'){[pscustomobject]@{Exists=$true;Value='Microsoft OneDrive'}}else{[pscustomobject]@{Exists=$false}}}
    Assert (@(Get-BBOneDriveInstallations).Count -eq 1) 'A registered client is detected even if OneDrive.exe is missing.'
    [IO.Directory]::CreateDirectory((Join-Path $script:machine86Root '26.001.0001.0001'))|Out-Null
    [IO.File]::WriteAllText((Join-Path $script:machine86Root '26.001.0001.0001/OneDriveSetup.exe'),'x86 setup')
    function Read-BBRegistry {param($Path,$Name);if($Path -eq 'HKLM\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\OneDriveSetup.exe' -and $Name -eq 'DisplayName'){[pscustomobject]@{Exists=$true;Value='Microsoft OneDrive'}}else{[pscustomobject]@{Exists=$false}}}
    $registered=@(Get-BBOneDriveInstallations)
    Assert ($registered.Count -eq 1 -and $registered[0].Root -eq $script:machine86Root) 'Registry-only x86 machine installation selects its available known setup root.'
    function Read-BBRegistry {param($Path,$Name);[pscustomobject]@{Exists=$false}}
    MakeInstall $script:userRoot
    $cloudFiles=Join-Path $root 'OneDrive - Personal'
    [IO.Directory]::CreateDirectory($cloudFiles)|Out-Null
    $sentinel=Join-Path $cloudFiles 'keep-me.txt';[IO.File]::WriteAllText($sentinel,'personal files')
    $state=Read-BBState $op @()
    Assert ($state.Installed -and $state.Scopes[0] -eq 'User') 'Detect a per-user sync client.'
    $rows=@(Invoke-BBEngine @args -Mode Apply -Preview)
    Assert ($rows[0].Status -eq 'WouldChange' -and $script:calls.Count -eq 0 -and -not (Test-Path $script:journal)) 'WhatIf never runs the uninstaller or writes a backup.'
    $script:sigStatus='NotSigned'
    MustThrow {Remove-BBOneDrive} 'Unsigned uninstaller cannot run.'
    Assert ($script:calls.Count -eq 0) 'Signature rejection occurs before launch.'
    $script:sigStatus='Valid';$script:original='cmd.exe'
    MustThrow {Remove-BBOneDrive} 'Another signed Microsoft executable cannot impersonate OneDriveSetup.'
    $script:original='OneDriveSetup.exe';$script:publisher='CN=Other Publisher, O=Other Publisher'
    MustThrow {Remove-BBOneDrive} 'A valid signature from another publisher is rejected.'
    $script:publisher='CN=Microsoft Corporation, O=Microsoft Corporation, C=US'
    [IO.File]::WriteAllText((Join-Path $root 'OneDriveSetup.exe'),'outside installation')
    MustThrow {Assert-BBOneDriveSetup (Join-Path $root 'OneDriveSetup.exe') $script:userRoot} 'Uninstall path must be inside an allowed installation root.'
    $rows=@(Invoke-BBEngine @args -Mode Apply)
    Assert ($rows[0].Status -eq 'Removed' -and $script:calls.Count -eq 1 -and ($script:calls[0].Args -join ' ') -eq '/uninstall') 'Per-user uninstall is invoked once with fixed arguments and verified.'
    Assert ([IO.File]::ReadAllText($sentinel) -eq 'personal files') 'Personal file folders are preserved.'
    $backup=Read-BBBackup $script:journal test-user test-machine
    Assert ($backup.Entries[0].Before.Installed -and -not $backup.Entries[0].After.Installed) 'Backup stores actual installation presence before/after, not a fake data backup.'
    $rows=@(Invoke-BBEngine @args -Mode Apply)
    Assert ($rows[0].Status -eq 'AlreadyAbsent' -and $script:calls.Count -eq 1) 'Repeat uninstall is a no-op.'
    $rows=@(Invoke-BBEngine @args -Mode Restore)
    Assert ($rows[0].Status -eq 'ReinstallRequired' -and $rows[0].Detail -match 'microsoft.com' -and $script:calls.Count -eq 1) 'Restore gives official reinstall guidance and does not execute saved paths.'
    MakeInstall $script:userRoot;MakeInstall $script:machineRoot
    $script:journal=Join-Path $root 'both-scopes.json';$args.StatePath=$script:journal
    $rows=@(Invoke-BBEngine @args -Mode Apply)
    Assert ($rows[0].Status -eq 'Removed' -and @($script:calls|Where-Object {$_.Args -contains '/allusers'}).Count -eq 1) 'Machine installation uses /allusers, separate from user uninstall.'
    MakeInstall $script:userRoot
    $script:removeFiles=$false
    $script:journal=Join-Path $root 'no-effect.json';$args.StatePath=$script:journal
    $rows=@(Invoke-BBEngine @args -Mode Apply)
    Assert ($rows[0].Status -eq 'Error') 'Exit zero without actual removal is not success.'
    $script:exitCode=5
    $rows=@(Invoke-BBEngine @args -Mode Apply)
    Assert ($rows[0].Status -eq 'Error') 'Nonzero uninstall exit remains an error.'
    $bad=Read-BBBackup $script:journal test-user test-machine
    $bad.Entries[0].Before.Scopes=@('arbitrary-command')
    $badPath=Join-Path $root 'bad.json';Save-BBBackup $bad $badPath -CreateOnly
    MustThrow {Read-BBBackup $badPath test-user test-machine} 'Invalid saved installation scopes are rejected.'
    Write-Host 'PASS: OneDrive scope/detection, absent/WhatIf/idempotence, journal, signed setup, fixed arguments, verification and manual restore.'
}finally{
    if([IO.Path]::GetDirectoryName([IO.Path]::GetFullPath($root)) -ne $base){throw 'Unsafe OneDrive fixture cleanup.'}
    [IO.Directory]::Delete($root,$true)
}
