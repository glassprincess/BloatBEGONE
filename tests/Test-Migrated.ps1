param([string]$ScratchRoot=([IO.Path]::GetTempPath()))
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
. (Join-Path (Split-Path $PSScriptRoot) 'BloatBEGONE.ps1')
function Assert($Condition,[string]$Message){if(-not $Condition){throw "FAIL: $Message"}}
$catalog=@(Get-BBCatalog)
Assert (@($catalog.Id|Select-Object -Unique).Count -eq $catalog.Count) 'App and migrated catalogs contain no duplicate targets.'
Assert (@($catalog|Where-Object {$_.Kind -eq 'Appx' -and $_.Name -eq 'Microsoft.Copilot'}).Count -eq 1) 'Copilot removal is not duplicated.'
Assert (@(Get-BBSelection|Where-Object {$_.Kind -in @('Service','Task') -or $_.Id -like 'registry.*'}).Count -eq 0) 'Migrated optional changes never enter Normal.'
$selected=@(Get-BBSelection 'service.SysMain,tweak.Recall,tweak.FirefoxAI')
Assert (@($selected|Where-Object {$_.Group -eq 'Advanced' -and $_.Feature -notin @('service.SysMain','tweak.Recall','tweak.FirefoxAI')}).Count -eq 0) 'Selecting one feature cannot enable another.'
$root=Join-Path $ScratchRoot ('BloatBEGONE-migrated-'+[guid]::NewGuid().ToString('N'))
[IO.Directory]::CreateDirectory($root)|Out-Null
try{
    $script:states=@{};$script:tweakWrites=0;$script:failPartial=$false
    function Get-BBPackages {@()}
    function Read-BBTweakState {param($Operation);if($script:states.ContainsKey($Operation.Id)){$script:states[$Operation.Id]}else{[pscustomobject]@{Exists=$false}}}
    function Write-BBTweakState {
        param($Operation,$State)
        Assert (Test-Path -LiteralPath $script:journal) 'Snapshot must be saved before every mutation.'
        $script:tweakWrites++;$script:states[$Operation.Id]=$State
        if($script:failPartial){throw 'Simulated failure after observable partial change.'}
    }
    $service=$catalog|Where-Object Id -eq service.SysMain
    $reg=$catalog|Where-Object {$_.Name -eq 'DisableAIFeatures'}|Select-Object -First 1
    $string=$catalog|Where-Object {$_.Kind -eq 'Registry' -and $null -ne $_.PSObject.Properties['Type'] -and $_.Type -eq 'String'}|Select-Object -First 1
    $task=$catalog|Where-Object Kind -eq Task
    $ops=@($service,$reg,$string,$task)
    $script:states[$service.Id]=[pscustomobject]@{Exists=$true;Start=2;Running=$true;DelayedExists=$true;Delayed=1}
    $script:states[$task.Id]=[pscustomobject]@{Exists=$true;Enabled=$true}
    $script:journal=Join-Path $root 'settings.json'
    $args=@{Operations=$ops;StatePath=$script:journal;UserSid='scope-user';MachineId='scope-machine'}
    $rows=@(Invoke-BBEngine @args -Mode Apply -Preview)
    Assert ($script:tweakWrites -eq 0 -and -not (Test-Path $script:journal)) 'Migrated WhatIf never writes settings or snapshot.'
    $rows=@(Invoke-BBEngine @args -Mode Apply)
    Assert (@($rows|Where-Object Status -eq Error).Count -eq 0 -and $script:tweakWrites -eq 4) 'Service, task, DWORD and string policy all apply.'
    Assert ($script:states[$service.Id].Start -eq 4 -and -not $script:states[$service.Id].Running -and $script:states[$service.Id].Delayed -eq 1) 'Disabling a service preserves delayed-start metadata.'
    Assert ($script:states[$reg.Id].Value -eq 1 -and $script:states[$string.Id].Type -eq 'String' -and $script:states[$string.Id].Value -eq 'blocked') 'Migrated policies preserve intended types and non-zero values.'
    $null=Invoke-BBEngine @args -Mode Apply
    Assert ($script:tweakWrites -eq 4) 'Migrated settings are idempotent.'
    $rows=@(Invoke-BBEngine @args -Mode Restore)
    Assert (@($rows|Where-Object Status -eq Restored).Count -eq 4 -and $script:states[$service.Id].Start -eq 2 -and $script:states[$service.Id].Running) 'Restore returns service startup/running state, task and typed policies.'
    $null=Invoke-BBEngine @args -Mode Apply
    $script:states[$service.Id]=[pscustomobject]@{Exists=$true;Start=3;Running=$false;DelayedExists=$true;Delayed=1}
    $rows=@(Invoke-BBEngine @args -Mode Restore)
    Assert (@($rows|Where-Object {$_.Id -eq $service.Id -and $_.Status -eq 'Conflict'}).Count -eq 1 -and $script:states[$service.Id].Start -eq 3) 'External service changes survive Restore.'
    $script:journal=Join-Path $root 'partial.json'
    $script:failPartial=$true
    $partial=@{Operations=@($reg);StatePath=$script:journal;UserSid='scope-user';MachineId='scope-machine'}
    $rows=@(Invoke-BBEngine @partial -Mode Apply)
    Assert ($rows[0].Status -eq 'Error') 'Partial adapter failures remain errors.'
    $script:failPartial=$false
    $rows=@(Invoke-BBEngine @partial -Mode Restore)
    Assert ($rows[0].Status -eq 'Restored') 'Observable partial change remains restorable.'
    Write-Host 'PASS: optional migration scope, typed policies, services/tasks, journal, preview, idempotency, conflicts and partial rollback.'
}finally{[IO.Directory]::Delete($root,$true)}
