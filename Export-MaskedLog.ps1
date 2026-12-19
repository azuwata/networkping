param([datetime]$Date=(Get-Date))
. "$PSScriptRoot\modules\Core.ps1"
Initialize-Storage
$day=$Date.ToString('yyyy-MM-dd')
$file="$storePath\reports\masked-$day-$([guid]::NewGuid().ToString('N')).csv"
# 共有用に数値と時刻だけを許可し、自由記述は転記しない。
$source="$storePath\logs\wnm-$day-samples.csv"
Assert-Local $source
Import-Csv -LiteralPath $source -Encoding UTF8 | ForEach-Object {
 $item=[ordered]@{Timestamp=([datetimeoffset]$_.Timestamp).ToString('o')}
 foreach($k in 'TCP_Total','UDP_Total','TCP_TimeWait','TCP_CloseWait','TCP_Bound','DNSHandles','DNSCacheCount','SystemHandleCount','AvailableMemoryMB','CPUUsage','IntervalSeconds','Missed'){
  $item[$k]=if($_.$k -match '^\d+([.,]\d+)?$'){$_.$k}
 }
 [pscustomobject]$item
} | Export-Csv -LiteralPath $file -Encoding UTF8 -NoTypeInformation
$file
