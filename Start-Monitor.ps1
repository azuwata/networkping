param([switch]$Background,[int]$Samples=0,[switch]$Offline)
. "$PSScriptRoot\modules\Core.ps1"
$cfg=Read-Settings
Initialize-Storage
if($Background){
 $arguments="-NoProfile -NonInteractive -ExecutionPolicy Bypass -File ""$PSCommandPath"" -Samples $Samples"
 if($Offline){$arguments+=' -Offline'}
 Start-Process powershell.exe -WindowStyle Hidden -ArgumentList $arguments
 return
}
if($Offline){$cfg.External=$false}
$lock=[IO.File]::Open("$storePath\runtime\monitor.lock",'OpenOrCreate','ReadWrite','None')
try{
 $token=[guid]::NewGuid().ToString('N')
 $started=(Get-Date).ToString('o')
 Save-State status @{Token=$token;PID=$PID;Started=$started;Running=$true}
 foreach($module in 'Resources','Ports','Adapters','Connectivity','Events','Incidents'){. "$PSScriptRoot\modules\$module.ps1"}
 Initialize-Events
 $nextSample=$nextEvent=$nextProbe=$refresh=$maintenance=[datetime]::MinValue
 $period=$cfg.SampleSeconds
 $latestChecks=@();$latestEvents=@();$count=0
 while($true){
  $now=Get-Date
  if($previousTime -and ($now -lt $previousTime -or ($now-$previousTime).TotalSeconds -gt 2*$cfg.SampleSeconds)){
   $nextSample=$nextProbe=$nextEvent=$refresh=$now
  }
  if($now -ge $maintenance){
   $maintenance=$now.AddMinutes(1)
   Get-Optional Storage {Update-Storage $now}
   Get-Optional Status {Save-State status @{Token=$token;PID=$PID;Started=$started;Running=$true;Heartbeat=$now.ToString('o')}}
  }
  if([IO.File]::Exists("$storePath\runtime\$token.stop")){break}
  $reasons=@()
  if($now -ge $nextEvent){
   $nextEvent=$now.AddSeconds($cfg.EventSeconds)
   $events=@(Read-Events)
   if($events.Count){
    $latestEvents=@(($latestEvents+$events) | Select-Object -Last 50)
    Add-History @{At=$now;Events=$events} $now
    $reasons+=@(foreach($item in $events){Test-Event $item})
   }
  }
  if($now -ge $nextProbe){
   $nextProbe=$now.AddSeconds($cfg.ProbeSeconds)
   Start-Checks
  }
  $checks=@(Receive-Checks)
  if($checks.Count){
   $latestChecks=@(($latestChecks+$checks) | Select-Object -Last 20)
   Add-History @{At=$now;Checks=$checks} $now
   Get-Optional checks {Write-Log checks $checks}
   $reasons+=@(foreach($item in $checks){Test-Check $item})
  }
  if($now -ge $nextSample -or $reasons.Count){
   try{Save-Sample (Get-Date) $reasons}
   catch{Write-Fault Sample "$_ $($_.ScriptStackTrace)";throw}
   $count++
   if($Samples -gt 0 -and $count -ge $Samples){break}
  }
  Start-Sleep -Milliseconds 150
 }
}finally{
 try{
 if($client){$client.Dispose()}
 if($pending){foreach($job in $pending.Values){if($job.Ping){$job.Ping.Dispose()}}}
 if($token){
  [IO.File]::Delete("$storePath\runtime\$token.stop")
  if((Read-State status).Token -eq $token){Save-State status @{Running=$false;Started=$started;Stopped=(Get-Date).ToString('o')}}
 }
 }finally{$lock.Dispose()}
}
