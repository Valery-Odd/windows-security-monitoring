<#
.SYNOPSIS
Устанавливает Windows Exporter на одном ПК. Нужны права администратора.
.PARAMETER Server
IPv4 сервера Ubuntu, с которого Prometheus опрашивает этот ПК.
.PARAMETER Msi
Путь к MSI версии 0.32.2 для x64. По умолчанию скрипт ищет его рядом с собой.
Если файла нет, скрипт скачает его с GitHub.
.EXAMPLE
.\install.ps1 -Server 192.0.2.10
.EXAMPLE
.\install.ps1 -Server 192.0.2.10 -Msi 'D:\Install\windows_exporter-0.32.2-amd64.msi'
#>

#Requires -RunAsAdministrator
param(
    [Parameter(Mandatory)]
    [string]$Server,
    [string]$Msi = "$PSScriptRoot\windows_exporter-0.32.2-amd64.msi"
)

$ErrorActionPreference = 'Stop'
$ip = $null
if (-not [ipaddress]::TryParse($Server, [ref]$ip) -or
    $ip.AddressFamily -ne 'InterNetwork' -or $ip.ToString() -ne $Server -or
    $ip.GetAddressBytes()[0] -in 0,127 -or $ip.GetAddressBytes()[0] -ge 224) {
    throw 'Укажи полный IPv4 сервера Ubuntu без порта.'
}

$service = Get-Service windows_exporter -ErrorAction SilentlyContinue
if ($service) {
    Write-Warning 'Windows Exporter уже установлен. Служба и правило брандмауэра не изменены.'
    $service
    return
}

# Если MSI уже лежит рядом со скриптом, интернет не нужен.
$release = 'https://github.com/prometheus-community/windows_exporter/releases/download/v0.32.2'
$sha256 = '03978be4ba62fcc3577e8c30e7dedc6f97fdae0dc2d65cd09aba5b1db8b26719'
if (-not (Test-Path -LiteralPath $Msi -PathType Leaf)) {
    Write-Host 'Скачиваю Windows Exporter 0.32.2...'
    Invoke-WebRequest -UseBasicParsing -Uri "$release/windows_exporter-0.32.2-amd64.msi" -OutFile $Msi
}
if ((Get-FileHash -LiteralPath $Msi -Algorithm SHA256).Hash -ne $sha256) {
    throw "Не совпала контрольная сумма. Проверь файл $Msi и скачай его заново."
}

$path = (Resolve-Path -LiteralPath $Msi).Path
$options = @(
    '/i', ('"{0}"' -f $path), '/qn', '/norestart',
    'ENABLED_COLLECTORS=cpu,memory,logical_disk,net,system,service',
    'LISTEN_PORT=9182', 'ADDLOCAL=FirewallException', "REMOTE_ADDR=$Server"
)
$result = Start-Process msiexec.exe -ArgumentList $options -Wait -PassThru
if ($result.ExitCode -eq 3010) {
    Write-Warning 'Для завершения установки потребуется перезагрузка Windows.'
    return
}
if ($result.ExitCode -ne 0) {
    throw "Ошибка установки MSI. Код $($result.ExitCode)"
}
Get-Service windows_exporter
