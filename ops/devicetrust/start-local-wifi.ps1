param([string]$WifiIp = '192.168.254.246', [string]$JavaHome = 'C:/Program Files/Eclipse Adoptium/jdk-25.0.4.101-hotspot')
$ErrorActionPreference = 'Stop'
$address = $null
if (![Net.IPAddress]::TryParse($WifiIp, [ref]$address) -or $address.AddressFamily -ne [Net.Sockets.AddressFamily]::InterNetwork) { throw 'Provide the computer Wi-Fi IPv4 address.' }
$bytes = $address.GetAddressBytes()
if (!($bytes[0] -eq 10 -or ($bytes[0] -eq 192 -and $bytes[1] -eq 168) -or ($bytes[0] -eq 172 -and $bytes[1] -ge 16 -and $bytes[1] -le 31))) { throw 'Local Wi-Fi pilot requires a private IPv4 address.' }
if (!$env:SECURITY_JWT_SECRET -or !$env:SPRING_DATASOURCE_URL) { throw 'Configure the local PostgreSQL URL/credentials and a unique JWT secret first. See the deployment runbook.' }
$env:SERVER_ADDRESS = $WifiIp
$env:SERVER_PORT = '8080'
$env:DEVICETRUST_PUBLIC_ORIGIN = "http://${WifiIp}:8080"
$env:DEVICETRUST_LOCAL_PILOT_ENABLED = 'true'
$env:SECURITY_COOKIES_SECURE = 'false'
$env:RABBITMQ_LISTENER_AUTO_STARTUP = 'false'
$env:MDM_REFERENCE_SYNC_ENABLED = 'false'
$env:TRACING_ENABLED = 'false'
$workspace = (Resolve-Path "$PSScriptRoot/../..").Path
Write-Output "Local pilot console: http://${WifiIp}:8080/ui/devicetrust"
& "$JavaHome/bin/java.exe" -jar "$workspace/target/24onlinemdm.jar"
exit $LASTEXITCODE
