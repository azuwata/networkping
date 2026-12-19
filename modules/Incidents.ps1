$history=[Collections.Generic.Queue[object]]::new()
$failures=@{}
$growth=0
$incident=$null
$burstEnd=[datetime]::MinValue
$coolEnd=$burstEnd
function Add-History($entry,$now){
 $entry.At=$entry.At.ToString('o')
 $history.Enqueue($entry)
 while($history.Count -and ([datetimeoffset]$history.Peek().At -lt [datetimeoffset]$now.AddSeconds(-$cfg.HistorySeconds) -or $history.Count -gt 4096)){[void]$history.Dequeue()}
}
function New-Reason($name,$level='Warning',$time=$null){
 [pscustomobject]@{Reason=$name;Level=$level;Occurred=$time}
}
function Test-Limit($key,$value,$name=$key){
 $pair=$cfg.Thresholds.$key
 if($null -eq $value){return}
 if($value -ge [int]$pair[1]){New-Reason $name Critical}
 elseif($value -ge [int]$pair[0]){New-Reason $name}
}
function Test-Event($row){
 if($row.ProviderName -eq 'Tcpip' -and $row.EventId -in 4231,4266){New-Reason "Tcpip $($row.EventId)" Critical $row.TimeCreated}
 else{New-Reason "$($row.ProviderName) $($row.EventId)" Warning $row.TimeCreated}
}
function Test-Check($row){
 $key="$($row.CheckType) $($row.Target)"
 if($row.Success){$failures.Remove($key);return}
 if($failures.Count -ge 256){$failures.Clear()}
 $failures[$key]++
 Test-Limit Failures $failures[$key] $key
}
function Test-Sample($row,$ports,$owners,$adapters){
 foreach($key in 'TCP_Total','UDP_Total','DNSHandles','TCP_CloseWait'){Test-Limit $key $row[$key]}
 foreach($port in $ports){Test-Limit Usage $port.Usage $port.Kind}
 foreach($owner in $owners){
  if($owner.PID -and ($owner.TCP_Total+$owner.UDP_Total) -ge $cfg.ProcessLimit){New-Reason "Process $($owner.PID) $($owner.ProcessName)"}
 }
 foreach($nic in $adapters){if($nic.Changed){New-Reason "Adapter $($nic.InterfaceAlias) $($nic.Status)"}}
 if($prev -and $row.IntervalSeconds -le 2*$cfg.SampleSeconds){
  foreach($key in 'TCP_Total','UDP_Total'){
   if($null -ne $prev[$key] -and $row[$key]-$prev[$key] -ge $cfg.Spike){New-Reason "$key spike"}
  }
  if($prev.SystemHandleCount -and $row.SystemHandleCount-$prev.SystemHandleCount -ge $cfg.GrowthStep){$script:growth++}else{$script:growth=0}
  if($growth -ge $cfg.GrowthSamples){New-Reason 'System handles increasing'}
 }else{$script:growth=0}
 $script:prev=$row
}
function Save-Sample($now,$reasons){
 $watch=[Diagnostics.Stopwatch]::StartNew()
 if($now -ge $refresh){
  $script:ranges=Get-Ranges
  $script:refresh=$now.AddSeconds($cfg.RangeSeconds)
 }
 $tcp=Get-Sockets TCP
 $udp=Get-Sockets UDP
 $table=Get-Optional Processes {Get-ProcessTable}
 if(!$table){$table=@{}}
 $row=Get-Resources $tcp $udp $table $now
 $row.IntervalSeconds=if($previousTime){[math]::Round(($now-$previousTime).TotalSeconds,3)}
 $row.ExpectedSeconds=$period
 $row.Missed=if($previousTime){[math]::Max(0,[int][math]::Floor($row.IntervalSeconds/$period)-1)}else{0}
 $script:previousTime=$now
 $ports=@(foreach($family in 4,6){
  Get-PortRow $tcp $family "TCP$family" $ranges["TCP$family"] $row.Timestamp
  Get-PortRow $udp $family "UDP$family" $ranges["UDP$family"] $row.Timestamp
 })
 $owners=@(Get-Owners $tcp $udp $table $row.Timestamp $ranges)
 $leaders=@(Select-Leaders $owners)
 $adapters=@(Get-Optional Adapter {Get-Adapters $now})
 $row.CollectionDurationMs=$watch.ElapsedMilliseconds
 $reasons+=@(Test-Sample $row $ports $owners $adapters)
 $exhaustion=@($reasons | Where-Object {$_.Reason -match '^Tcpip (4231|4266)$'}).Count -gt 0
 $new=$reasons.Count -and ($now -ge $coolEnd -or ($exhaustion -and $now -ge $burstEnd))
 if($new){
  $script:seenReasons=@{}
  $script:incident=[guid]::NewGuid().ToString('N')
  $script:burstEnd=$now.AddSeconds($cfg.BurstSeconds)
  $script:coolEnd=$now.AddSeconds([math]::Max([int]$cfg.CooldownSeconds,[int]$cfg.BurstSeconds))
 }
 $stamp=$row.Timestamp
 $sample=[pscustomobject]$row
 foreach($kind in 'samples','ports','processes','adapters'){
  $data=switch($kind){samples{$sample} ports{$ports} processes{$leaders} adapters{$adapters}}
  try{Write-Log $kind $data}catch{Write-Fault $kind $_}
 }
 $entry=@{At=$now;Sample=$sample;Ports=$ports;Leaders=$leaders;Adapters=$adapters}
 if($reasons.Count){
  $alerts=foreach($reason in $reasons){
   $signature="$($reason.Level) $($reason.Reason)"
   if(!$reason.Occurred -and $seenReasons[$signature]){continue}
   $seenReasons[$signature]=$true
   [pscustomobject]@{Timestamp=$stamp;Incident=$incident;Level=$reason.Level;Reason=$reason.Reason;Occurred=$reason.Occurred;New=$new}
  }
  try{Write-Log alerts $alerts}catch{Write-Fault alerts $_}
 }
 if($now -lt $burstEnd -or ($reasons.Reason -match '^Tcpip (4231|4266)$')){
  $detail=@{Timestamp=$stamp;Sample=$sample;Reasons=$reasons;Ports=$ports;Owners=$owners;Processes=@($table.Values);TCP=$tcp;UDP=$udp;Adapters=$adapters;Checks=$latestChecks;Events=$latestEvents}
  if($new){
   $detail.Settings=$cfg
   $detail.Before=@($history.ToArray() | Where-Object {[datetimeoffset]$_.At -ge [datetimeoffset]$now.AddSeconds(-$cfg.HistorySeconds)})
   try{Write-Log "owners-$incident" $owners}catch{Write-Fault Owners $_}
  }
  try{Write-Log "detail-$incident" $detail -Json}catch{Write-Fault Detail $_}
 }
 Add-History $entry $now
 $script:period=if($now.AddSeconds($cfg.FastSeconds) -le $burstEnd){$cfg.FastSeconds}else{$cfg.SampleSeconds}
 $script:nextSample=$now.AddSeconds($script:period)
}
