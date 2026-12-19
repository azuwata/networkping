$prior=$env:LOCALAPPDATA
try{
 $env:LOCALAPPDATA=Join-Path $env:TEMP ([guid]::NewGuid().ToString())
 . "$PSScriptRoot\..\modules\Core.ps1"
 $cfg=Read-Settings
 Initialize-Storage
 $day=[datetime]'2026-12-19T12:00:00'
 foreach($i in 0..60){
  $stamp=$day.AddSeconds(10*$i).ToString('o')
  $v=[math]::Exp(-[math]::Pow(($i-32)/5,2))
  $n=[int](240+40*[math]::Sin($i)+9200*$v)
  Write-Log samples ([pscustomobject]@{Timestamp=$stamp;TCP_Total=$n;UDP_Total=[int](80+300*$v);DNSHandles=[int](390+1800*$v);TCP_Established=[int]($n*.3);TCP_TimeWait=[int]($n*.55);TCP_CloseWait=[int]($n*.05);ExpectedSeconds=10}) -now $day
  Write-Log ports ([pscustomobject]@{Timestamp=$stamp;Kind='TCP4';Usage=[math]::Round($n/100,1)}) -now $day
  Write-Log processes ([pscustomobject]@{Timestamp=$stamp;PID=42;ProcessName='DemoClient';ProcessStartTime=$day.ToString('o');TCP_Total=[int]($n*.6);UDP_Total=12}) -now $day
  Write-Log checks ([pscustomobject]@{Timestamp=$stamp;Target='192.0.2.1';CheckType='ICMP';Success=$i -ne 32;LatencyMs=[int](9+50*$v+4*[math]::Cos($i))}) -now $day
  if($i -in 28,32){
   Write-Log alerts ([pscustomobject]@{Timestamp=$stamp;Level=if($i -eq 28){'Warning'}else{'Critical'};Reason=if($i -eq 28){'TCP_Total'}else{'Tcpip 4231'};Occurred=$stamp}) -now $day
  }
  if($i -eq 32){Write-Log events ([pscustomobject]@{TimeCreated=$stamp;ProviderName='Tcpip';EventId=4231;Message='demo'}) -now $day}
 }
 $path=& "$root\Get-Report.ps1" -Date $day
 $html=[IO.File]::ReadAllText($path).Replace('ネットワーク観測記録','ネットワーク観測記録（合成例）')
 [IO.File]::WriteAllText("$root\docs\sample.html",$html,$utf)
}finally{$env:LOCALAPPDATA=$prior}
