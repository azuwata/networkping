$ErrorActionPreference='Stop'
$root=Split-Path $PSScriptRoot
$storePath=Join-Path $env:LOCALAPPDATA WindowsNetworkMonitor
$utf=[Text.UTF8Encoding]::new($false)
function Read-Settings($path="$root\config\config.json"){
 $default=Get-Content "$root\config\config.example.json" -Raw -Encoding UTF8 | ConvertFrom-Json
 $c=$default
 if(Test-Path -LiteralPath $path){$c=Get-Content -LiteralPath $path -Raw -Encoding UTF8 | ConvertFrom-Json}
 foreach($key in $default.PSObject.Properties.Name){
  if($key -in 'Thresholds','External','Events'){continue}
  if($c.$key -isnot [int] -and $c.$key -isnot [long] -or $c.$key -lt 1 -or $c.$key -gt 1000000){throw "Invalid $key"}
 }
 foreach($key in $default.Thresholds.PSObject.Properties.Name){
  $pair=$c.Thresholds.$key
  if($pair -isnot [array] -or $pair[0] -is [string] -or $pair[1] -is [string] -or $pair.Count -ne 2 -or "$($pair[0])" -notmatch '^[1-9]\d{0,8}$' -or "$($pair[1])" -notmatch '^[1-9]\d{0,8}$' -or [int]$pair[0] -ge [int]$pair[1]){throw "Invalid $key"}
 }
 if($c.External -isnot [bool] -or $c.FastSeconds -gt $c.SampleSeconds -or $c.Events -isnot [array] -or !$c.Events.Count -or $c.HistorySeconds -gt 3600 -or $c.TimeoutMs -gt 30000 -or $c.RetentionDays -gt 36500){throw 'Invalid settings'}
 foreach($rule in $c.Events){
  if($rule.Log -isnot [string] -or $rule.Provider -isnot [string] -or $rule.Log -notmatch '^[\w./ -]+$' -or $rule.Provider -notmatch '^[\w. -]+$' -or "$($rule.Id)" -notmatch '^\d{1,5}$'){throw 'Invalid event'}
 }
 foreach($id in 4231,4266){
  if(!($c.Events | Where-Object {$_.Log -eq 'System' -and $_.Provider -eq 'Tcpip' -and $_.Id -eq $id})){throw "Missing Tcpip $id"}
 }
 $c
}
function Assert-Local($path){
 if([IO.File]::GetAttributes($path) -band [IO.FileAttributes]::ReparsePoint){throw "Unsafe link $path"}
}
function Initialize-Storage {
 foreach($dir in $storePath,"$storePath\runtime","$storePath\logs","$storePath\reports"){
  [void][IO.Directory]::CreateDirectory($dir)
  Assert-Local $dir
 }
}
function Save-State($name,$value){
 Assert-Local $storePath
 Assert-Local "$storePath\runtime"
 $file="$storePath\runtime\$name.json"
 $temp="$file.$([guid]::NewGuid()).tmp"
 [IO.File]::WriteAllText($temp,(ConvertTo-Json -InputObject $value -Depth 10 -Compress),$utf)
 if([IO.File]::Exists($file)){[IO.File]::Replace($temp,$file,"$temp.bak");[IO.File]::Delete("$temp.bak")}else{[IO.File]::Move($temp,$file)}
}
function Read-State($name){
 Assert-Local $storePath
 Assert-Local "$storePath\runtime"
 $file="$storePath\runtime\$name.json"
 if(Test-Path -LiteralPath $file){Assert-Local $file; Get-Content -LiteralPath $file -Raw -Encoding UTF8 | ConvertFrom-Json}
}
function ConvertTo-SafeCell($value){
 if($value -is [string] -and $value -match '^[\s\p{C}]*[=+@\-＝＋－＠]'){return "'$value"}
 $value
}
function Update-Storage($now,$Required=0){
 Assert-Local $storePath
 Assert-Local "$storePath\logs"
 $files=@(Get-ChildItem -LiteralPath "$storePath\logs" -File | Where-Object {
 $_.Name -cmatch '^wnm-\d{4}-\d\d-\d\d-(samples|ports|processes|checks|adapters|events|alerts|app|owners-[a-f0-9]{32}|detail-[a-f0-9]{32})\.(csv|jsonl)$' -and !($_.Attributes -band [IO.FileAttributes]::ReparsePoint)
 } | Sort-Object Name)
 $script:bytes=0L
 foreach($f in $files){$script:bytes+=$f.Length}
 foreach($f in $files){
  $day=$f.Name.Substring(4,10)
  if($day -lt $now.Date.AddDays(1-$cfg.RetentionDays).ToString('yyyy-MM-dd') -or ($bytes+$Required -ge $cfg.MaxMB*1MB -and $day -lt $now.ToString('yyyy-MM-dd'))){
   Assert-Local $f.FullName
   [IO.File]::Delete($f.FullName)
   $script:bytes-=$f.Length
  }
 }
}
function Write-Log($kind,$rows,[switch]$Json,$now=(Get-Date)){
 if(!$rows){return}
 if($kind -notmatch '^[a-z0-9-]+$'){throw 'Invalid log name'}
 $ext=if($Json){'jsonl'}else{'csv'}
 $file="$storePath\logs\wnm-$($now.ToString('yyyy-MM-dd'))-$kind.$ext"
 Assert-Local $storePath
 Assert-Local "$storePath\logs"
 $exists=[IO.File]::Exists($file)
 if($exists){Assert-Local $file}
 if($Json){$lines=ConvertTo-Json -InputObject $rows -Compress -Depth 12}
 else{
  $lines=@(foreach($row in $rows){
   $obj=[ordered]@{}
   foreach($prop in $row.PSObject.Properties){$obj[$prop.Name]=ConvertTo-SafeCell $prop.Value}
   [pscustomobject]$obj
  })
  $lines=@($lines | ConvertTo-Csv -NoTypeInformation)
  if($exists -and (Get-Item -LiteralPath $file).Length){$lines=$lines[1..($lines.Count-1)]}
 }
 $body=($lines -join [Environment]::NewLine)+[Environment]::NewLine
 $size=$utf.GetByteCount($body)+3
 if($size -gt $cfg.MaxMB*1MB){throw 'Record exceeds quota'}
 if($bytes+$size -gt $cfg.MaxMB*1MB){Update-Storage $now -Required $size}
 if($bytes+$size -gt $cfg.MaxMB*1MB -or [IO.DriveInfo]::new([IO.Path]::GetPathRoot($file)).AvailableFreeSpace -lt $cfg.ReserveMB*1MB+$size){throw 'Storage limit'}
 [IO.File]::AppendAllText($file,$body,[Text.UTF8Encoding]::new(!$Json))
 $script:bytes+=$size
}
function Write-Fault($source,$reason){
 try{Write-Log app ([ordered]@{Timestamp=(Get-Date).ToString('o');Source=$source;Reason="$reason"}) -Json}
 catch{Write-Warning "$source $reason / $_"}
}
function Get-Optional($source,[scriptblock]$action){
 try{& $action}catch{Write-Fault $source $_}
}
