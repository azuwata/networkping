$previousNic=@{}
function Get-Adapters($now){
 $index=@{}
 foreach($stat in (Get-NetAdapterStatistics -ErrorAction Stop)){$index[$stat.Name]=$stat}
 $next=@{}
 foreach($nic in (Get-NetAdapter -ErrorAction Stop)){
  $stat=$index[$nic.Name]
  $key="$($nic.InterfaceGuid)"
  $old=$previousNic[$key]
  $row=[ordered]@{Timestamp=$now.ToString('o');InterfaceAlias=$nic.Name;InterfaceDescription=$nic.InterfaceDescription;InterfaceIndex=$nic.ifIndex;Physical=$nic.HardwareInterface;Status="$($nic.Status)";LinkSpeed=$nic.LinkSpeed;Changed=if($old){$old.Status -ne "$($nic.Status)"}else{$previousNic.Count -gt 0}}
  if(!$stat){Write-Fault Adapter "Missing counters $key"}
  foreach($field in 'ReceivedBytes','SentBytes','ReceivedPacketErrors','OutboundPacketErrors','ReceivedDiscardedPackets','OutboundDiscardedPackets'){
   $row[$field]=$stat.$field
   $delta=if($old -and !$row.Changed -and $null -ne $old.$field -and $stat.$field -ge $old.$field){$stat.$field-$old.$field}
   $row["Delta$field"]=$delta
   if($field -like '*Bytes'){
    $row["$($field)PerSecond"]=if($null -ne $delta){
     $elapsed=($now-[datetime]$old.Timestamp).TotalSeconds
     if($elapsed -gt 0){[math]::Round($delta/$elapsed,2)}
    }
   }
  }
  $next[$key]=[pscustomobject]$row
  $next[$key]
 }
 foreach($key in $previousNic.Keys){
  if(!$next[$key]){
   $gone=$previousNic[$key].PSObject.Copy()
   foreach($prop in $gone.PSObject.Properties){if($prop.Name -match 'Bytes|Delta|Packets|Errors'){$prop.Value=$null}}
   $gone.Status='Removed';$gone.Changed=$true;$gone.Timestamp=$now.ToString('o');$gone
  }
 }
 $script:previousNic=$next
}
