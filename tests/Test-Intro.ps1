param([string]$ScratchRoot=([IO.Path]::GetTempPath()))
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
. (Join-Path (Split-Path $PSScriptRoot) 'BloatBEGONE.ps1')
function Assert($Condition,[string]$Message){if(-not $Condition){throw "FAIL: $Message"}}
$small=Get-BBIntroLayout -Columns 80 -Rows 25
$large=Get-BBIntroLayout -Columns 125 -Rows 40
Assert ($small.Width -eq 73 -and $small.Height -eq 23) 'Default consoles use compact Predator.'
Assert ($large.Width -eq 121 -and $large.Height -eq 37) 'Large consoles use the approved full-resolution Predator v2.'
Assert ($null -eq (Get-BBIntroLayout -Columns 70 -Rows 25)) 'Too narrow consoles skip animation.'
Assert ($null -eq (Get-BBIntroLayout -Columns 125 -Rows 24)) 'Too short consoles skip animation.'
Assert (-not (Test-BBCanAnimate -NoAnimation)) 'NoAnimation skips all rendering.'
foreach($width in @(121,73)){
    $frames=@(Get-BBIntroFrames -Columns $width)
    $height=if($width -eq 121){37}else{23}
    Assert ($frames.Count -eq 160 -and ($frames|Measure-Object DurationMs -Sum).Sum -eq 3200) '160 frames at 20ms retain the approved 3.2s timeline.'
    Assert ($frames[0].Text -ceq $frames[-1].Text) 'Eye opens and closes to the same pose.'
    Assert (@($frames.Text|Select-Object -Unique).Count -ge 90) 'Compact and full layouts preserve actual motion.'
    foreach($frame in $frames){
        $rows=$frame.Text.Split("`n")
        Assert ($rows.Count -eq $height) 'Frame height matches selected viewport.'
        foreach($row in $rows){Assert ($row.Length -eq $width -and $row -notmatch '[^ -~]') 'Frame is fixed-width printable ASCII.'}
    }
    if($width -eq 121){
        $sha=[Security.Cryptography.SHA256]::Create()
        try{$hash=[BitConverter]::ToString($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes(($frames.Text -join "`n")))).Replace('-','')}finally{$sha.Dispose()}
        Assert ($hash -ceq '7DA7AA83DACD09F060365C551D4CEBC0895FF0D455D4DA384F4193908F05307E') 'Full-size animation must match the selected Predator v2 preview exactly.'
    }
}
Write-Host 'PASS: Predator v2 exact frames, compact viewport, timing, ASCII, motion and animation guards.'
