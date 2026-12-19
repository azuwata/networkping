[CmdletBinding(DefaultParameterSetName='Day')]
param(
 [Parameter(ParameterSetName='Day')][datetime]$Date=(Get-Date),
 [Parameter(Mandatory,ParameterSetName='Period')][datetime]$StartDate,
 [Parameter(Mandatory,ParameterSetName='Period')][datetime]$EndDate,
 [switch]$Mask
)
. "$PSScriptRoot\modules\Core.ps1"
Initialize-Storage
if($PSCmdlet.ParameterSetName -eq 'Day'){$StartDate=$EndDate=$Date}
$first=$StartDate.Date
$last=$EndDate.Date
if($last -lt $first){throw 'Invalid period'}
$template=Get-Content "$root\templates\report.html" -Raw -Encoding UTF8
$parts=$template.Split([string[]]@('@@DATA@@'),[StringSplitOptions]::None)
$label="$($first.ToString('yyyy-MM-dd')) – $($last.ToString('yyyy-MM-dd'))"
$file="$storePath\reports\report-$($first.ToString('yyyyMMdd'))-$([guid]::NewGuid().ToString('N')).html"
$writer=[IO.StreamWriter]::new($file,$false,$utf)
try{
 $writer.Write($parts[0].Replace('@@PERIOD@@',$label))
 foreach($f in (Get-ChildItem -LiteralPath "$storePath\logs" -File | Sort-Object Name)){
  if($f.Name -notmatch '^wnm-(\d{4}-\d\d-\d\d)-(samples|processes|checks|ports|events|alerts)\.csv$'){continue}
  $kind=$Matches[2]
  $day=[datetime]::ParseExact($Matches[1],'yyyy-MM-dd',$null)
  if($kind -ne 'events' -and ($day -lt $first -or $day -gt $last)){continue}
  Assert-Local $f.FullName
  if($Mask -or $kind -eq 'events'){
   $lines=Import-Csv -LiteralPath $f.FullName -Encoding UTF8 | ForEach-Object {
    if($kind -eq 'events'){
     $when=([datetimeoffset]$_.TimeCreated).LocalDateTime
     if($when -lt $first -or $when -ge $last.AddDays(1)){return}
     $_.Message=''
    }
    if($Mask){
     foreach($key in 'Target','InterfaceAlias','ErrorMessage','Reason','ProcessName','ProviderName','LogName'){
      if($_.PSObject.Properties[$key]){$_.$key='[非公開]'}
     }
    }
    $_
   } | ConvertTo-Csv -NoTypeInformation
   $raw=$utf.GetBytes(($lines -join [Environment]::NewLine))
  }else{$raw=[IO.File]::ReadAllBytes($f.FullName)}
  $writer.Write("['$kind','$([convert]::ToBase64String($raw))'],")
 }
 $writer.Write($parts[1])
}finally{$writer.Dispose()}
$file
