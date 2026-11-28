#Requires -Version 5.1
[CmdletBinding(SupportsShouldProcess=$true)]
param(
    [ValidateSet('Menu','Apply','Audit','Backup','Restore')][string]$Mode = 'Menu',
    [switch]$NoAnimation,
    [string]$AdvancedOptions='',
    [string]$StatePath
)
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$script:BBRepository = 'glassprincess/BloatBEGONE'
$script:BBVersion = 'v1.0.0'
$script:BBExpectedHash = '12357E310A2968E2FD97FB372C47BB9B6B963AF1A27CD8A78BFCB0FC64FA362D'

function Test-BBPayloadHash {
    param([string]$Path, [string]$ExpectedHash)
    if ($ExpectedHash -notmatch '^[a-fA-F0-9]{64}$') { throw 'Invalid pinned SHA-256.' }
    return (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash -ieq $ExpectedHash
}

function Receive-BBPayload {
    param([string]$Uri, [string]$Path)
    $previousTls = [Net.ServicePointManager]::SecurityProtocol
    try {
        [Net.ServicePointManager]::SecurityProtocol = $previousTls -bor [Net.SecurityProtocolType]::Tls12
        Invoke-WebRequest -Uri $Uri -OutFile $Path -UseBasicParsing -TimeoutSec 60 -ErrorAction Stop
    } finally { [Net.ServicePointManager]::SecurityProtocol = $previousTls }
}

function Start-BBPayload {
    param([string]$Path, [hashtable]$Options)
    $exe = if ($PSVersionTable.PSEdition -eq 'Desktop') { Join-Path $PSHOME 'powershell.exe' } else { Join-Path $PSHOME 'pwsh.exe' }
    $forward=@{Mode=$Options.Mode}
    foreach($key in @('NoAnimation','AdvancedOptions','StatePath')){
        if($Options.ContainsKey($key) -and $Options[$key]){$forward[$key]=$Options[$key]}
    }
    if($Options.Preview){$forward.WhatIf=$true}
    if($Options.ContainsKey('Confirm')){$forward.Confirm=[bool]$Options.Confirm}
    $payload=@{Path=[IO.Path]::GetFullPath($Path);Options=$forward}|ConvertTo-Json -Compress
    $data=[Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes($payload))
    # JSON carries switch booleans; Windows PowerShell -File cannot bind false switches reliably.
    $wrapper=@'
$ErrorActionPreference='Stop'
try {
    $savedProgress=$ProgressPreference
    $ProgressPreference='SilentlyContinue'
    $payload=[Text.Encoding]::UTF8.GetString([Convert]::FromBase64String('__DATA__'))|ConvertFrom-Json
    $ProgressPreference=$savedProgress
    $options=@{}
    foreach($p in $payload.Options.PSObject.Properties){$options[$p.Name]=$p.Value}
    & $payload.Path @options
    exit $LASTEXITCODE
} catch { Write-Error $_ -ErrorAction Continue; exit 1 }
'@
    $encoded=[Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($wrapper.Replace('__DATA__',$data)))
    $runArgs=@('-NoProfile','-ExecutionPolicy','Bypass','-OutputFormat','Text','-EncodedCommand',$encoded)
    if ($Options.Mode -eq 'Menu' -and -not $Options.Preview) {
        # Keep the child's terminal handles attached for animation and keyboard input.
        $process=Start-Process -FilePath $exe -ArgumentList $runArgs -NoNewWindow -Wait -PassThru
        return $process.ExitCode
    }
    & $exe @runArgs | Out-Host
    return $LASTEXITCODE
}

function Invoke-BBLoader {
    param([string]$ExpectedHash=$script:BBExpectedHash, [hashtable]$Options,
        [string]$TempRoot=([IO.Path]::GetTempPath()))
    if ($script:BBRepository -notmatch '^[A-Za-z0-9-]+/[A-Za-z0-9_.-]+$' -or $script:BBVersion -notmatch '^v[0-9]+\.[0-9]+\.[0-9]+$') { throw 'Loader release is not configured.' }
    $base = [IO.Path]::GetFullPath($TempRoot).TrimEnd('\')
    $dir = Join-Path $base ('BloatBEGONE-download-' + [guid]::NewGuid().ToString('N'))
    [IO.Directory]::CreateDirectory($dir) | Out-Null
    $path = Join-Path $dir 'BloatBEGONE.ps1'
    try {
        $uri = 'https://raw.githubusercontent.com/' + $script:BBRepository + '/' + $script:BBVersion + '/BloatBEGONE.ps1'
        Receive-BBPayload -Uri $uri -Path $path
        if (-not (Test-BBPayloadHash -Path $path -ExpectedHash $ExpectedHash)) { throw 'SHA-256 mismatch. Downloaded code was not executed.' }
        Start-BBPayload -Path $path -Options $Options
    } finally {
        if ([IO.Path]::GetDirectoryName([IO.Path]::GetFullPath($dir)) -ne $base) { throw 'Unsafe download cleanup path.' }
        if ([IO.File]::Exists($path)) { [IO.File]::Delete($path) }
        [IO.Directory]::Delete($dir)
    }
}

if ($MyInvocation.InvocationName -ne '.') {
    $options=@{ Mode=$Mode; StatePath=$StatePath; Preview=[bool]$WhatIfPreference;NoAnimation=[bool]$NoAnimation;AdvancedOptions=$AdvancedOptions }
    if($PSBoundParameters.ContainsKey('Confirm')){$options.Confirm=[bool]$PSBoundParameters.Confirm}
    $global:LASTEXITCODE = Invoke-BBLoader -Options $options
    if ($LASTEXITCODE -ne 0) { throw "BloatBEGONE returned exit code $LASTEXITCODE." }
}
