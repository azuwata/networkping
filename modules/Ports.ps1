function New-Range($start,$count,$lines){
 $end=$start+$count-1
 if($start -lt 1 -or $count -lt 1 -or $end -gt 65535){throw 'Invalid range'}
 $skip=[Collections.Generic.HashSet[int]]::new()
 $ranges=foreach($line in $lines){
  if($line -match '^\s*(\d+)\s+(\d+)\s*\*?\s*$'){
   $lo=[int]$Matches[1];$hi=[int]$Matches[2]
   "$lo-$hi"
   for($i=[math]::Max([int]$start,$lo);$i -le [math]::Min([int]$end,$hi);$i++){[void]$skip.Add($i)}
  }
 }
 @{Start=$start;End=$end;Total=$count;Excluded=$ranges -join ';';Skip=$skip}
}
function Get-Ranges {
 $map=@{}
 foreach($family in 4,6){foreach($proto in 'TCP','UDP'){
  $key="$proto$family"
  $map[$key]=Get-Optional $key {
   $numbers=@(netsh.exe interface "ipv$family" show dynamicport $proto | ForEach-Object {if($_ -match ':\s*(\d+)\s*$'){[int]$Matches[1]}})
   if($LASTEXITCODE -or $numbers.Count -ne 2){throw 'dynamicport failed'}
   $lines=netsh.exe interface "ipv$family" show excludedportrange "protocol=$proto"
   if($LASTEXITCODE){throw 'excludedportrange failed'}
   New-Range $numbers[0] $numbers[1] $lines
  }
 }}
 $map
}
function Get-PortRow($items,$family,$key,$range,$stamp){
 $unique=@{};$usable=@{};$counts=@{}
 foreach($s in $items){
  if($s.Family -ne $family){continue}
  $counts[$s.State]++
  $port=[int]$s.LocalPort
  if($range -and $port -ge $range.Start -and $port -le $range.End){
   $unique[$port]=1
   if(!$range.Skip.Contains($port)){$usable[$port]=1}
  }
 }
 $valid=$range -and $null -ne $items
 [pscustomobject]@{Timestamp=$stamp;Kind=$key;Start=$range.Start;End=$range.End;Total=$range.Total;Excluded=$range.Excluded;ExcludedCount=if($range){$range.Skip.Count};Unique=if($valid){$unique.Count};Usage=if($valid -and $range.Total -gt $range.Skip.Count){[math]::Round(100*$usable.Count/($range.Total-$range.Skip.Count),3)};States=if($null -ne $items){ConvertTo-Json $counts -Compress}}
}
