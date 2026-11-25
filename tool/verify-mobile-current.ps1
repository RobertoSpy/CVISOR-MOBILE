param(
    [string]$Flutter = 'flutter',
    [string]$Dart = 'dart'
)
$ErrorActionPreference = 'Stop'
Push-Location (Join-Path $PSScriptRoot '..')
try {
    $fingerprintCode = "import {sourceFingerprint} from './tool/source-fingerprint.mjs'; process.stdout.write(sourceFingerprint())"
    $before = & node --input-type=module -e $fingerprintCode
    if ($LASTEXITCODE -ne 0) { throw 'Could not fingerprint current source.' }
    $steps = @(
        @{ name='analyze'; executable=$Dart; arguments=@('analyze','--fatal-infos'); log='analyze-current.log' },
        @{ name='tests'; executable=$Flutter; arguments=@('test','--no-pub','--reporter','expanded'); log='flutter-tests.log' },
        @{ name='web'; executable=$Flutter; arguments=@('build','web','--release','--no-web-resources-cdn','--no-wasm-dry-run','--dart-define=APP_ENV=test','--dart-define=VERIFY=true','--dart-define=FEATURE_VOLUNTEER_CONTRACTS=true'); log='web-build-current.log' },
        @{ name='android'; executable=$Flutter; arguments=@('build','apk','--debug','--no-pub','--dart-define=FEATURE_VOLUNTEER_CONTRACTS=true'); log='android-build-current.log' },
        @{ name='production-web'; executable=$Flutter; arguments=@('build','web','--release','--base-href=/mobile/','--no-web-resources-cdn','--no-wasm-dry-run','--dart-define-from-file=config/production-web.json','--output=build/web-production'); log='production-web-build-current.log' }
    )
    $completed = @()
    foreach ($step in $steps) {
        Write-Output "Checking $($step.name)"
        $started = [DateTime]::UtcNow.ToString('o')
        & $step.executable @($step.arguments) *> (Join-Path 'verification' $step.log)
        $result = $LASTEXITCODE
        Get-Content (Join-Path 'verification' $step.log) -Tail 3
        $completed += @{ name=$step.name; exitCode=$result; startedAt=$started; finishedAt=[DateTime]::UtcNow.ToString('o'); log=$step.log }
        @{ sourceFingerprint=$before; complete=$false; steps=$completed } | ConvertTo-Json -Depth 6 | Set-Content verification/current-run.json
        if ($result -ne 0) { throw "$($step.name) failed. See verification/$($step.log)" }
    }
    $after = & node --input-type=module -e $fingerprintCode
    if ($before -ne $after) { throw 'Source changed during checks; do not mark results current.' }
    @{ sourceFingerprint=$after; complete=$true; checkedAt=[DateTime]::UtcNow.ToString('o'); steps=$completed } | ConvertTo-Json -Depth 6 | Set-Content verification/current-run.json
} finally { Pop-Location }
