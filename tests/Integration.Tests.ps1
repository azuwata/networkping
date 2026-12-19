$base=Split-Path $PSScriptRoot
foreach($m in 'Core','Resources','Ports','Incidents','Events','Adapters'){. "$base\modules\$m.ps1"}
$cfg=Read-Settings
. "$base\modules\Connectivity.ps1"
Describe 'Recovery' {
 $storePath=Join-Path $TestDrive 'test'
 Initialize-Storage
 $now=Get-Date
 It 'I01 exclusive lock and recovery' {
  $file="$storePath\runtime\monitor.lock"
  $handle=[IO.File]::Open($file,'OpenOrCreate','ReadWrite','None')
  try{{[IO.File]::OpenRead($file)} | Should Throw}finally{$handle.Dispose()}
  [IO.File]::OpenRead($file).Dispose()
 }
 It 'I02 timeout without blocking' {
  $pending['fake']=@{CheckType='DNS';Task=@{IsCompleted=$false};Clock=@{ElapsedMilliseconds=40000}}
  (Receive-Checks).ErrorType | Should Be TimeoutException
  @(Receive-Checks).Count | Should Be 0
  $pending.Clear()
 }
 It 'I03 event recovery from CSV' {
  $ev=[pscustomobject]@{TimeCreated=$now.ToString('o');RecordId=1;LogName='System'}
  Write-Log events $ev
  Initialize-Events
  ($recentKeys -contains (Get-EventKey $ev)) | Should Be $true
 }
 It 'I04 synthetic burst and resume' {
  Mock Get-Sockets {return ,@()}
  Mock Get-ProcessTable {return @{}}
  Mock Get-Resources {return [ordered]@{Timestamp=$now.ToString('o');TCP_Total=50;UDP_Total=10}}
  Mock Get-Adapters {}
  Mock Get-Ranges {return @{}}
  $period=10
  $refresh=[datetime]::MinValue
  $previousTime=$now.AddMinutes(-10)
  Save-Sample $now @((New-Reason 'Tcpip 4231' Critical $now.ToString('o')))
  Save-Sample $now.AddSeconds(2) @((New-Reason 'Tcpip 4266' Critical $now.ToString('o')))
  $logs=@(Get-ChildItem "$storePath\logs\*detail*")
  $logs.Count | Should Be 1
  @(Get-Content $logs[0].FullName).Count | Should Be 2
  (Import-Csv "$storePath\logs\*samples*" | Select-Object -First 1).Missed | Should Be 59
  @(Import-Csv "$storePath\logs\*alerts*").Count | Should Be 2
 }
 It 'I05 corrupt state' {
  Set-Content "$storePath\runtime\broken.json" '{'
  {Read-State broken} | Should Throw
 }
 It 'I06 denied log destination' {
  Mock Assert-Local {throw [UnauthorizedAccessException]::new()}
  {Write-Log app @{Reason='test'} -Json} | Should Throw
 }
}
Describe 'Adapter and checks' {
 $now=Get-Date
 It 'I07 counter reset and network switch' {
  Mock Get-NetAdapterStatistics {[pscustomobject]@{Name='a';ReceivedBytes=1}}
  Mock Get-NetAdapter {[pscustomobject]@{Name='a';InterfaceGuid='a';Status='Up'}}
  $previousNic['a']=@{Status='Up';ReceivedBytes=999;Timestamp=$now.AddSeconds(-10).ToString('o')}
  $previousNic['b']=[pscustomobject]@{Status='Up';Changed=$false;Timestamp='';InterfaceAlias='b'}
  $rows=@(Get-Adapters $now)
  $rows[1].Status | Should Be Removed
  ($null -eq $rows[0].DeltaReceivedBytes) | Should Be $true
 }
 It 'I08 consecutive loss and recovery' {
  $lost=@{CheckType='ICMP';Target='192.0.2.1';Success=$false}
  $results=@(1..5 | ForEach-Object {Test-Check $lost})
  $results[-1].Level | Should Be Critical
  $lost.Success=$true;Test-Check $lost
  $failures.Count | Should Be 0
 }
}
$client.Dispose()
