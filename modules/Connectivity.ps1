Add-Type -AssemblyName System.Net.Http
$pending=@{}
$handler=[Net.Http.HttpClientHandler]::new()
$handler.UseCookies=$false
$handler.AllowAutoRedirect=$false
$client=[Net.Http.HttpClient]::new($handler)
$client.MaxResponseContentBufferSize=65536
$client.Timeout=[timespan]::FromMilliseconds($cfg.TimeoutMs)
function Start-Check($type,$target,$aliasName,$family){
 $key="$type/$target/$aliasName"
 if($pending[$key]){return}
 $job=@{CheckType=$type;Target=$target;InterfaceAlias=$aliasName;AddressFamily=$family;Clock=[Diagnostics.Stopwatch]::StartNew();Timestamp=(Get-Date).ToString('o')}
 try{
  switch($type){
   DNS {$job.Task=[Net.Dns]::GetHostAddressesAsync($target)}
   HTTPS {$job.Task=$client.GetAsync($target)}
   default {$job.Ping=[Net.NetworkInformation.Ping]::new();$job.Task=$job.Ping.SendPingAsync($target,[int]$cfg.TimeoutMs)}
  }
 }catch{$job.Error=$_.Exception.GetBaseException()}
 $pending[$key]=$job
}
function Start-Checks {
 $routes=Get-Optional Route {Get-NetRoute -DestinationPrefix '0.0.0.0/0','::/0' -ErrorAction Continue 2>&1 | ForEach-Object {
 if($_ -is [Management.Automation.ErrorRecord]){Write-Fault Route $_}elseif($_.NextHop -notin '0.0.0.0','::'){$_}
 }}
 foreach($route in $routes){
  $target=$route.NextHop
  if($target -like 'fe80:*' -and $target -notlike '*%*'){$target+="%$($route.InterfaceIndex)"}
  Start-Check Gateway $target $route.InterfaceAlias "$($route.AddressFamily)"
 }
 if($cfg.External){
  foreach($target in '1.1.1.1','8.8.8.8'){
   $route=Get-Optional FindRoute {Find-NetRoute -RemoteIPAddress $target -ErrorAction Stop | Select-Object -First 1}
   Start-Check ICMP $target $route.InterfaceAlias IPv4
  }
  Start-Check DNS 'example.com' $null $null
  Start-Check HTTPS 'https://example.com/' $null $null
 }
}
function Receive-Checks {
 foreach($key in @($pending.Keys)){
  $j=$pending[$key]
  $done=$j.Error -or $j.Task.IsCompleted
  if(!$done -and ($j.Clock.ElapsedMilliseconds -lt $cfg.TimeoutMs -or $j.Reported)){continue}
  $ok=$false;$errorType=$null;$message=$null;$ms=$j.Clock.ElapsedMilliseconds
  try{
   if(!$done){throw [TimeoutException]::new()}
   if($j.Error){throw $j.Error}
   $result=$j.Task.GetAwaiter().GetResult()
   switch($j.CheckType){
    HTTPS {try{$ok=$result.IsSuccessStatusCode;if(!$ok){$errorType='HTTP';$message="$($result.StatusCode)"}}finally{$result.Dispose()}}
    DNS {$ok=$result.Length -gt 0;$j.AddressFamily=($result.AddressFamily | Sort-Object -Unique) -join ','}
    default {$ok="$($result.Status)" -eq 'Success';if($ok){$ms=$result.RoundtripTime}else{$errorType="$($result.Status)"}}
   }
  }catch{$ex=$_.Exception.GetBaseException();$errorType=$ex.GetType().Name;$message=$ex.Message}
  if($done){if($j.Ping){$j.Ping.Dispose()};$pending.Remove($key)}
  if(!$j.Reported){
   $j.Reported=$true
   [pscustomobject]@{Timestamp=$j.Timestamp;Target=$j.Target;CheckType=$j.CheckType;Success=$ok;LatencyMs=$ms;ErrorType=$errorType;ErrorMessage=$message;InterfaceAlias=$j.InterfaceAlias;AddressFamily=$j.AddressFamily}
  }
 }
}
