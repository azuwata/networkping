$base=Split-Path $PSScriptRoot
foreach($m in 'Core','Resources','Ports','Incidents','Events','Adapters'){. "$base\modules\$m.ps1"}
$cfg=Read-Settings
Describe 'Monitor' {
$storePath=Join-Path $TestDrive 'monitor'
Initialize-Storage
$now=Get-Date
$r=New-Range 100 10 @(' 90 102','101 104 *','110 120')
$s=[pscustomobject]@{State='Established';Family=4;Protocol='TCP';LocalPort=105;Owner=7;Created='2026-01-01'}
$u=[pscustomobject]@{State='Endpoint';Family=6;Protocol='UDP';LocalPort=105;Owner=7}
$t=@{7=[pscustomobject]@{ProcessName='Demo';ProcessStartTime='2025-01-01'}}

 It 'U01 defaults' {$cfg.SampleSeconds | Should Be 10}
 It 'U02 malformed JSON' {Set-Content "$TestDrive\bad" '{';{Read-Settings "$TestDrive\bad"} | Should Throw}
 It 'U03 interval validation' {($cfg | ConvertTo-Json -Depth 6) -replace '"SampleSeconds":\s*10','"SampleSeconds":0' | Set-Content "$TestDrive\invalid";{Read-Settings "$TestDrive\invalid"} | Should Throw}
 It 'U04 TCP states' {(Get-Counts @($s,$s)).Established | Should Be 2}
 It 'U05 UDP owners' {(Get-Owners @($s) @($u) $t x @{TCP4=$r;UDP6=$r}).UDP_Total | Should Be 1}
 It 'U06 distinct protocol' {(Get-Owners @($s) @($u) $t x @{TCP4=$r;UDP6=$r}).DynamicLocalPorts | Should Be 2}
 It 'U07 clipped union' {$r.Skip.Count | Should Be 5}
 It 'U08 unique usage' {(Get-PortRow @($s,$s) 4 TCP4 $r x).Usage | Should Be 20}
 It 'U09 PID reuse' {(Get-Owners @($s) @() @{7=@{ProcessStartTime='2026-02-01'}} x @{}).PID | Should Be 0}
 It 'U10 exited owner' {(Get-Owners @($s) @() @{} x @{}).ProcessName | Should Be Unknown}
 It 'U11 warning equality' {(Test-Limit TCP_Total 5000).Level | Should Be Warning}
 It 'U12 critical equality' {(Test-Limit Usage 90).Level | Should Be Critical}
 It 'U13 no alarm' {@(Test-Limit Usage 69).Count | Should Be 0}
 It 'U14 TCP event' {(Test-Event @{ProviderName='Tcpip';EventId=4231}).Level | Should Be Critical}
 It 'U15 UDP event' {(Test-Event @{ProviderName='Tcpip';EventId=4266}).Level | Should Be Critical}
 It 'U16 DNS streak' {$x=@{CheckType='DNS';Success=$false};Test-Check $x;Test-Check $x;(Test-Check $x).Level | Should Be Warning}
 It 'U17 event identity after clear' {(Get-EventKey @{RecordId=1;TimeCreated='a'}) | Should Not Be (Get-EventKey @{RecordId=1;TimeCreated='b'})}
 It 'U18 history expiry' {Add-History @{At=$now.AddMinutes(-6)} $now;Add-History @{At=$now} $now;$history.Count | Should Be 1}
 It 'U19 CSV injection' {(ConvertTo-SafeCell ' =1') | Should Be "' =1"}
 It 'U20 rotation and BOM' {
  $obj=[pscustomobject]@{Timestamp=$now.ToString('o');TCP_Total=2}
  Write-Log samples $obj -now $now.AddDays(-15)
  Write-Log samples $obj
  Set-Content "$storePath\logs\keep.csv" 'safe'
  Update-Storage $now
  @(Get-ChildItem "$storePath\logs").Count | Should Be 2
  [IO.File]::ReadAllBytes((Get-ChildItem "$storePath\logs\*samples*").FullName)[0] | Should Be 239
 }
 It 'U21 JSON state restart' {Save-State test @{Value=1};Save-State test @{Value=2};(Read-State test).Value | Should Be 2}
 It 'U22 storage limit' {$bytes=3GB;{Write-Log app @{a=1} -Json} | Should Throw}
 It 'U23 path escape' {{Write-Log '../a' @{a=1} -Json} | Should Throw}
 It 'U24 adapter change' {(Test-Sample @{} @() @() @(@{Changed=$true})).Reason | Should Match Adapter}
 It 'U25 missing data' {($null -eq (Get-PortRow $null 4 TCP4 $r x).Usage) | Should Be $true}
 It 'U26 permission failure' {Mock Get-NetTCPConnection {throw 'denied'};($null -eq (Get-Sockets TCP)) | Should Be $true}
 It 'U27 HTML and masking' {
  $old=$env:LOCALAPPDATA
  try{
   $env:LOCALAPPDATA=$TestDrive
   $storePath=Join-Path $TestDrive WindowsNetworkMonitor
   Initialize-Storage
   Write-Log checks ([pscustomobject]@{Timestamp=$now.ToString('o');Target='private.example</script>'})
   $out=& "$base\Get-Report.ps1" -Date $now -Mask
   $html=[IO.File]::ReadAllText($out)
   $html | Should Not Match 'private.example'
   $html -match "\['checks','([^']+)'" | Should Be $true
   $utf.GetString([convert]::FromBase64String($Matches[1])) | Should Not Match 'private.example'
  }finally{$env:LOCALAPPDATA=$old}
 }
}
