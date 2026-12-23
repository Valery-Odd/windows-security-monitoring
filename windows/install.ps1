#Requires -RunAsAdministrator
param(
    [Parameter(Mandatory)]
    [ipaddress]$Server,
    [string]$Msi = "$PSScriptRoot\windows_exporter-0.32.2-amd64.msi"
)

$ErrorActionPreference = 'Stop'
if ($Server.AddressFamily -ne 'InterNetwork' -or $Server.Equals([ipaddress]::Any)) {
    throw 'Specify the IPv4 address of the Prometheus server.'
}
if (Get-Service windows_exporter -ErrorAction SilentlyContinue) {
    throw 'windows_exporter is already installed. Check its configuration first.'
}

$path = (Resolve-Path -LiteralPath $Msi).Path
$collectors = 'cpu,memory,logical_disk,net,system,service'
$options = @(
    '/i', ('"{0}"' -f $path), '/qn', '/norestart',
    "ENABLED_COLLECTORS=$collectors", 'LISTEN_PORT=9182',
    'ADDLOCAL=FirewallException', "REMOTE_ADDR=$Server"
)
$result = Start-Process msiexec.exe -ArgumentList $options -Wait -PassThru
if ($result.ExitCode -eq 3010) {
    Write-Warning 'Restart required. Schedule it with the administrator.'
} elseif ($result.ExitCode -ne 0) {
    throw "MSI error $($result.ExitCode)"
} else {
    Get-Service windows_exporter
}
