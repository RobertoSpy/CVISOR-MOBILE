$ErrorActionPreference = 'Stop'
$container = 'cvisor-mobile-config-check'
$started = $false
try {
    docker run --rm -d --name $container -p 127.0.0.1:8092:80 cvisor-mobile-production-check
    if ($LASTEXITCODE -ne 0) { throw 'Could not start the isolated production-web check container.' }
    $started = $true
    docker exec $container nginx -t
    if ($LASTEXITCODE -ne 0) { throw 'Nginx configuration invalid.' }
    node (Join-Path $PSScriptRoot 'verify-production-web.mjs')
    if ($LASTEXITCODE -ne 0) { throw 'Production-web smoke check failed.' }
} finally {
    if ($started) { docker stop $container | Out-Null }
}
