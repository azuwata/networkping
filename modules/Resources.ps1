$states='Established','TimeWait','CloseWait','FinWait1','FinWait2','Bound','Listen','SynSent','SynReceived'
function Get-Sockets($proto){
 try{
  $items=if($proto -eq 'TCP'){Get-NetTCPConnection -ErrorAction Stop}else{Get-NetUDPEndpoint -ErrorAction Stop}
  $list=foreach($s in $items){
   [pscustomobject]@{Protocol=$proto;Family=if($s.LocalAddress.Contains(':')){6}else{4};LocalAddress=$s.LocalAddress;LocalPort=$s.LocalPort;RemoteAddress=$s.RemoteAddress;RemotePort=$s.RemotePort;State=if($proto -eq 'TCP'){"$($s.State)"}else{'Endpoint'};Owner=$s.OwningProcess;Created=if($s.CreationTime){$s.CreationTime.ToString('o')}}
  }
  return ,@($list)
 }catch{Write-Fault $proto $_}
}
function Get-Counts($items){
 $counts=@{}
 foreach($s in $items){$counts[$s.State]++}
 $counts
}
function Get-Resources($tcp,$udp,$table,$now){
 $os=Get-Optional OS {Get-CimInstance Win32_OperatingSystem}
 $dns=Get-Optional Dnscache {(Get-CimInstance Win32_Service -Filter "Name='Dnscache'").ProcessId}
 $self=Get-Process -Id $PID
 $cpu=$self.TotalProcessorTime.TotalMilliseconds
 $row=[ordered]@{
 Timestamp=$now.ToString('o')
 UptimeHours=if($os){[math]::Round(($now-$os.LastBootUpTime).TotalHours,3)};
 TCP_Total=if($null -ne $tcp){$tcp.Count};
 UDP_Total=if($null -ne $udp){$udp.Count};
 DNSPid=$dns;
 DNSHandles=if($dns -and $table[[int]$dns]){$table[[int]$dns].HandleCount}else{Write-Fault DNSHandles 'Missing host'};
 DNSCacheCount=Get-Optional DNSCache {@(Get-DnsClientCache -ErrorAction Stop).Count};
 SystemHandleCount=if($table.Count){($table.Values | Measure-Object HandleCount -Sum).Sum};
 AvailableMemoryMB=if($os){[int]($os.FreePhysicalMemory/1024)};
 CPUUsage=Get-Optional CPU {(Get-CimInstance Win32_PerfFormattedData_PerfOS_Processor -Filter "Name='_Total'").PercentProcessorTime};
 MonitorCPUUsage=if($lastCpuTime -and $now -gt $lastCpuTime){[math]::Round(100*($cpu-$lastCpu)/($now-$lastCpuTime).TotalMilliseconds/[Environment]::ProcessorCount,3)};
 MonitorMemoryMB=[math]::Round($self.WorkingSet64/1MB,2)
 }
 $self.Dispose()
 $script:lastCpuTime=$now
 $script:lastCpu=$cpu
 $counts=Get-Counts $tcp
 foreach($state in $states){$row["TCP_$state"]=if($null -ne $tcp){[int]$counts[$state]}}
 $row
}
function Get-ProcessTable {
 $table=@{}
 $missingStart=0
 foreach($p in (Get-Process)){
  try{
   if(!$p.Id){continue}
   $start=$null
   try{if($p.StartTime){$start=$p.StartTime.ToString('o')}else{$missingStart++}}catch{Write-Fault StartTime $_}
   $table[$p.Id]=[pscustomobject]@{PID=$p.Id;ProcessName=$p.ProcessName;ProcessStartTime=$start;HandleCount=$p.HandleCount;MemoryMB=[math]::Round($p.WorkingSet64/1MB,2)}
  }catch{Write-Fault Process $_}finally{$p.Dispose()}
 }
 if($missingStart){Write-Fault StartTime "Unavailable for $missingStart processes (protected or exited)"}
 $table
}
function Get-Owners($tcp,$udp,$table,$stamp,$ranges){
 $groups=@{}
 foreach($s in (@($tcp)+@($udp))){
  if(!$s){continue}
  $id=[int]$s.Owner
  $p=$table[$id]
  if(!$p -or ($s.Created -and $p.ProcessStartTime -and [datetimeoffset]$s.Created -lt [datetimeoffset]$p.ProcessStartTime)){$id=0}
  if(!$groups[$id]){$groups[$id]=@{TCP=0;UDP=0;Ports=@{}}}
  $g=$groups[$id]
  $g[$s.Protocol]++
  $g[$s.State]++
  $key="$($s.Protocol)$($s.Family)"
  $r=$ranges[$key]
  if(!$r){$g.Missing=$true}elseif($s.LocalPort -ge $r.Start -and $s.LocalPort -le $r.End){$g.Ports["$key-$($s.LocalPort)"]=1}
 }
 foreach($id in $groups.Keys){
  $p=$table[$id];$g=$groups[$id]
  $obj=[ordered]@{Timestamp=$stamp;PID=$id;ProcessName=if($p){$p.ProcessName}else{'Unknown'};ProcessStartTime=$p.ProcessStartTime;TCP_Total=if($null -ne $tcp){$g.TCP};UDP_Total=if($null -ne $udp){$g.UDP};DynamicLocalPorts=if(!$g.Missing){$g.Ports.Count};HandleCount=$p.HandleCount;MemoryMB=$p.MemoryMB}
  foreach($state in 'Established','TimeWait','CloseWait','Bound'){$obj[$state]=if($null -ne $tcp){[int]$g[$state]}}
  [pscustomobject]$obj
 }
}
function Select-Leaders($owners){
 $seen=@{}
 foreach($field in 'TCP_Total','UDP_Total'){
  foreach($item in ($owners | Sort-Object $field -Descending | Select-Object -First $cfg.Top)){
   if($item.$field -gt 0 -and !$seen[$item.PID]){$seen[$item.PID]=1;$item}
  }
 }
}
