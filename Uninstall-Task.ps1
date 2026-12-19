$ErrorActionPreference='Stop'
$name="WindowsNetworkMonitor-$([Security.Principal.WindowsIdentity]::GetCurrent().User.Value)"
if(Get-ScheduledTask | Where-Object {$_.TaskName -eq $name -and $_.TaskPath -eq '\'}){
 Unregister-ScheduledTask -TaskName $name -TaskPath '\' -Confirm:$false
}
