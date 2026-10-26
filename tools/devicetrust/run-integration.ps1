param(
    [string]$JavaHome = 'C:/Program Files/Eclipse Adoptium/jdk-25.0.4.101-hotspot',
    [string]$DatabaseUrl = 'jdbc:postgresql://127.0.0.1:55438/devicetrust_test?stringtype=unspecified',
    [string]$DatabaseUser = 'devicetrust_test',
    [switch]$WifiPilot
)
$ErrorActionPreference = 'Stop'
$workspace = (Resolve-Path "$PSScriptRoot/../..").Path
$env:SPRING_DATASOURCE_URL = $DatabaseUrl
$env:SPRING_DATASOURCE_USERNAME = $DatabaseUser
$env:SPRING_DATASOURCE_PASSWORD = ''
$env:SERVER_PORT = '18083'
$env:SECURITY_COOKIES_SECURE = 'false'
$env:RABBITMQ_LISTENER_AUTO_STARTUP = 'false'
$env:SPRING_RABBITMQ_LISTENER_SIMPLE_AUTO_STARTUP = 'false'
$env:MDM_REFERENCE_SYNC_ENABLED = 'false'
$env:TRACING_ENABLED = 'false'
$env:DEVICETRUST_PUBLIC_ORIGIN = 'https://verify.test.invalid'
$env:DEVICETRUST_LOCAL_PILOT_ENABLED = 'false'
if ($WifiPilot) {
    $env:DEVICETRUST_PUBLIC_ORIGIN = 'http://192.168.254.246:18083'
    $env:DEVICETRUST_LOCAL_PILOT_ENABLED = 'true'
}
$env:DEVICETRUST_BOOTSTRAP_USERNAME = 'contract-' + [Guid]::NewGuid().ToString('N').Substring(0,12)
$env:DEVICETRUST_BOOTSTRAP_PASSWORD = [Convert]::ToHexString([Security.Cryptography.RandomNumberGenerator]::GetBytes(24))
$env:SECURITY_JWT_SECRET = [Convert]::ToHexString([Security.Cryptography.RandomNumberGenerator]::GetBytes(48))
# The database is an explicitly named disposable fixture. Never pass a customer database.
$jar = Join-Path $workspace 'target/24onlinemdm.jar'
$app = Start-Process -FilePath "$JavaHome/bin/java.exe" -ArgumentList @('-jar', "`"$jar`"") -WorkingDirectory $workspace -WindowStyle Hidden -PassThru -RedirectStandardOutput "$workspace/tmp/devicetrust-runtime.log" -RedirectStandardError "$workspace/tmp/devicetrust-runtime-error.log"
try {
    python "$PSScriptRoot/contract_test.py"
    $result = $LASTEXITCODE
    if ($result -eq 0 -and (Test-Path "$workspace/tmp/flutter-sdk/bin/flutter.bat")) {
        Push-Location "$workspace/agents/verify"
        try {
            & "$workspace/tmp/flutter-sdk/bin/flutter.bat" test --no-pub --dart-define=LIVE_BACKEND=true test/live_backend_test.dart
            $result = $LASTEXITCODE
        } finally { Pop-Location }
    }
    if ($result -eq 0) {
        & "$workspace/node/node.exe" "$PSScriptRoot/console-test.mjs"
        $result = $LASTEXITCODE
    }
} finally {
    if (!$app.HasExited) { Stop-Process -Id $app.Id }
    $env:DEVICETRUST_BOOTSTRAP_PASSWORD = ''
    $env:SECURITY_JWT_SECRET = ''
}
exit $result
