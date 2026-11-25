$ErrorActionPreference = 'Stop'
Push-Location (Join-Path $PSScriptRoot '..')
try {
    $fingerprintCode = "import {sourceFingerprint} from './tool/source-fingerprint.mjs'; process.stdout.write(sourceFingerprint())"
    $before = & node --input-type=module -e $fingerprintCode
    if ($LASTEXITCODE -ne 0) { throw 'Could not fingerprint production source.' }
    docker build -t cvisor-mobile-production-check -f deploy/Dockerfile . *> verification/docker-build-current.log
    $buildExit = $LASTEXITCODE
    Get-Content verification/docker-build-current.log -Tail 5
    if ($buildExit -ne 0) { throw 'Docker image build failed.' }
    & (Join-Path $PSScriptRoot 'verify-production-web.ps1')
    if ($LASTEXITCODE -ne 0) { throw 'Docker/Nginx smoke failed.' }
    $after = & node --input-type=module -e $fingerprintCode
    if ($before -ne $after) { throw 'Production source changed during verification.' }
    $imageId = docker image inspect cvisor-mobile-production-check --format '{{.Id}}'
    if ($LASTEXITCODE -ne 0) { throw 'Could not inspect verified image.' }
    @{
        currentProductionImageVerified=$true
        sourceFingerprint=$after
        dockerBuildExitCode=$buildExit
        imageId=$imageId
        flutter='3.47.9'
        checkedAt=[DateTime]::UtcNow.ToString('o')
        report='production-web.json'
        deployed=$false
    } | ConvertTo-Json | Set-Content verification/production-current.json
} finally { Pop-Location }
