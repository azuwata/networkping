$cursors=@{}
function Get-EventKey($eventRow){"$($eventRow.LogName)|$($eventRow.RecordId)|$($eventRow.TimeCreated)"}
function Read-Events {
 foreach($group in ($cfg.Events | Group-Object Log)){
  $log=$group.Name
  try{
   $head=Get-WinEvent -LogName $log -MaxEvents 1
   $last=$cursors[$log]
   if($last -and $last.Id -eq $head.RecordId -and $last.Time -eq $head.TimeCreated.ToString('o')){continue}
   $filter="TimeCreated[timediff(@SystemTime) <= $($cfg.HistorySeconds*1000)]"
   if($last){
    $anchor=Get-WinEvent -LogName $log -FilterXPath "*[System[EventRecordID=$([long]$last.Id)]]" -MaxEvents 1 -ErrorAction SilentlyContinue
    if($anchor -and $anchor.TimeCreated.ToString('o') -eq $last.Time){$filter="EventRecordID > $($last.Id)"}
    else{$filter='EventRecordID >= 0';Write-Fault EventCursor "Reset $log"}
   }
   $parts=foreach($rule in $group.Group){"(Provider[@Name='$($rule.Provider)'] and EventID=$($rule.Id))"}
   $query="*[System[($($parts -join ' or ')) and $filter and EventRecordID <= $($head.RecordId)]]"
   try{
    Get-WinEvent -LogName $log -FilterXPath $query -Oldest | ForEach-Object {
     $ev=$_
     $row=[pscustomobject]@{TimeCreated=$ev.TimeCreated.ToString('o');ProviderName=$ev.ProviderName;LogName=$log;EventId=$ev.Id;RecordId=$ev.RecordId;Level=$ev.Level;Message=$ev.Message;Detected=(Get-Date).ToString('o')}
     $identity=Get-EventKey $row
     if($identity -notin $recentKeys){
      Write-Log events $row
      $script:recentKeys=@(($recentKeys+@($identity)) | Select-Object -Last 512)
      $row
     }
    }
   }catch{if($_.FullyQualifiedErrorId -notlike 'NoMatchingEventsFound*'){throw}}
   $cursors[$log]=@{Id=$head.RecordId;Time=$head.TimeCreated.ToString('o')}
   Save-State events @{Keys=$recentKeys;Logs=$cursors}
  }catch{Write-Fault $log $_}
 }
}
function Initialize-Events {
 $saved=Get-Optional Cursor {Read-State events}
 $script:recentKeys=@($saved.Keys | Where-Object {$_})
 # CSV 追記後、カーソル保存前に停止しても末尾のイベントを再利用する。
 foreach($file in (Get-ChildItem -LiteralPath "$storePath\logs" -Filter 'wnm-????-??-??-events.csv' -File | Sort-Object Name | Select-Object -Last 2)){
  Get-Optional EventRecovery {
   Assert-Local $file.FullName
   $tail=Import-Csv -LiteralPath $file.FullName -Encoding UTF8 | Select-Object -Last 512
   foreach($eventRow in $tail){
    $key=Get-EventKey $eventRow
    if($key -notin $recentKeys){$script:recentKeys=@(($recentKeys+@($key)) | Select-Object -Last 512)}
   }
  }
 }
 if($saved.Logs){foreach($prop in $saved.Logs.PSObject.Properties){$cursors[$prop.Name]=$prop.Value}}
}
