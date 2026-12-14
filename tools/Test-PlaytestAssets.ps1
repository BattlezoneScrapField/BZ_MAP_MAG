[CmdletBinding()]
param(
    [Parameter(Mandatory)] [string] $Game,
    [Parameter(Mandatory)] [string] $Godot,
    [Parameter(Mandatory)] [string] $VrvSource
)

$ErrorActionPreference = 'Stop'
# The cache machinery is exercised through the explicit test switch
# -AllowBoundedWorkshopForTest because a real 45 GB workshop cannot be fully
# content-hashed. The production entrypoint ignores an inherited environment
# override; the default restriction is separately witnessed below with the
# override set.
$repo = Split-Path -Parent $PSScriptRoot
$launcher = Join-Path $PSScriptRoot 'Start-Playtest.ps1'
. (Join-Path $PSScriptRoot 'Playtest-Assets.ps1')
$validatorCache = Join-Path ([IO.Path]::GetTempPath()) ('bzmag-validator-cache-' + [guid]::NewGuid().ToString('N'))
$null = [IO.Directory]::CreateDirectory($validatorCache)
# Subject-key dependency identity: a PAK replaced with identical size and mtime
# but a new file object, and an ODF edited in place with identical size and
# mtime, must both change the listing that feeds the validator subject key.
$keyDir = Join-Path ([IO.Path]::GetTempPath()) ('bzmag-key-listing-' + [guid]::NewGuid().ToString('N'))
$null = [IO.Directory]::CreateDirectory($keyDir)
function Get-KeyListing {
    $parts = [System.Collections.Generic.List[string]]::new()
    Add-BzmagShallowListing $parts $keyDir 'test'
    return ($parts -join "`n")
}
[IO.File]::WriteAllText((Join-Path $keyDir 'fixture.pak'), 'PAK-CONTENT-A', [Text.Encoding]::UTF8)
[IO.File]::WriteAllText((Join-Path $keyDir 'fixture.odf'), 'ODF-CONTENT-A', [Text.Encoding]::UTF8)
$listingBefore = Get-KeyListing
$pakPath = Join-Path $keyDir 'fixture.pak'
$pakInfo = Get-Item -LiteralPath $pakPath
$pakTime = $pakInfo.LastWriteTimeUtc
$pakStage = Join-Path $keyDir 'fixture.pak.new'
[IO.File]::WriteAllText($pakStage, 'PAK-CONTENT-B', [Text.Encoding]::UTF8)
Move-Item -LiteralPath $pakStage -Destination $pakPath -Force
(Get-Item -LiteralPath $pakPath).LastWriteTimeUtc = $pakTime
$listingAfterPak = Get-KeyListing
if ($listingAfterPak -eq $listingBefore) { throw 'A timestamp-preserving PAK replacement did not change the subject-key listing.' }
$odfPath = Join-Path $keyDir 'fixture.odf'
$odfInfo = Get-Item -LiteralPath $odfPath
$odfTime = $odfInfo.LastWriteTimeUtc
[IO.File]::WriteAllText($odfPath, 'ODF-CONTENT-B', [Text.Encoding]::UTF8)
(Get-Item -LiteralPath $odfPath).LastWriteTimeUtc = $odfTime
$listingAfterOdf = Get-KeyListing
if ($listingAfterOdf -eq $listingAfterPak) { throw 'A timestamp-preserving in-place ODF edit did not change the subject-key listing.' }
$pakInfo2 = Get-Item -LiteralPath $pakPath
$pakTime2 = $pakInfo2.LastWriteTimeUtc
[IO.File]::WriteAllText($pakPath, 'PAK-CONTENT-C', [Text.Encoding]::UTF8)
(Get-Item -LiteralPath $pakPath).LastWriteTimeUtc = $pakTime2
$listingAfterPakEdit = Get-KeyListing
if ($listingAfterPakEdit -eq $listingAfterOdf) { throw 'A timestamp-preserving in-place PAK edit did not change the subject-key listing.' }
Remove-Item -LiteralPath $keyDir -Recurse -Force -ErrorAction SilentlyContinue
# T-112: nested dependency trees. A shallow parent-directory stamp cannot see an
# in-place edit inside a mod/tool subfolder, so the recursive listing must hash
# ODF/PAK/INI/CFG/AIP/PY content and must refuse authority on budget overflow.
$treeDir = Join-Path ([IO.Path]::GetTempPath()) ('bzmag-key-tree-' + [guid]::NewGuid().ToString('N'))
$modDir = [IO.Directory]::CreateDirectory((Join-Path $treeDir 'mods/modA/nested')).FullName
[IO.File]::WriteAllText((Join-Path $modDir 'unit.odf'), 'ODF-NESTED-A', [Text.Encoding]::UTF8)
[IO.File]::WriteAllText((Join-Path $modDir 'assets.pak'), 'PAK-NESTED-A', [Text.Encoding]::UTF8)
[IO.File]::WriteAllText((Join-Path $modDir 'precedence.ini'), 'ORDER=A', [Text.Encoding]::UTF8)
[IO.File]::WriteAllText((Join-Path $modDir 'converter.py'), 'print("A")', [Text.Encoding]::UTF8)
function Get-TreeListing {
    $parts = [System.Collections.Generic.List[string]]::new()
    Add-BzmagDependencyTree $parts $treeDir 'tree'
    return ($parts -join "`n")
}
$treeBefore = Get-TreeListing
$treeOdf = Join-Path $modDir 'unit.odf'
$treeOdfTime = (Get-Item -LiteralPath $treeOdf).LastWriteTimeUtc
[IO.File]::WriteAllText($treeOdf, 'ODF-NESTED-B', [Text.Encoding]::UTF8)
(Get-Item -LiteralPath $treeOdf).LastWriteTimeUtc = $treeOdfTime
$treeAfterOdf = Get-TreeListing
if ($treeAfterOdf -eq $treeBefore) { throw 'A nested timestamp-preserving ODF edit did not change the recursive dependency listing.' }
$treePak = Join-Path $modDir 'assets.pak'
$treePakTime = (Get-Item -LiteralPath $treePak).LastWriteTimeUtc
[IO.File]::WriteAllText($treePak, 'PAK-NESTED-B', [Text.Encoding]::UTF8)
(Get-Item -LiteralPath $treePak).LastWriteTimeUtc = $treePakTime
$treeAfterPak = Get-TreeListing
if ($treeAfterPak -eq $treeAfterOdf) { throw 'A nested timestamp-preserving PAK replacement did not change the recursive dependency listing.' }
$treeIni = Join-Path $modDir 'precedence.ini'
$treeIniTime = (Get-Item -LiteralPath $treeIni).LastWriteTimeUtc
[IO.File]::WriteAllText($treeIni, 'ORDER=B', [Text.Encoding]::UTF8)
(Get-Item -LiteralPath $treeIni).LastWriteTimeUtc = $treeIniTime
$treeAfterIni = Get-TreeListing
if ($treeAfterIni -eq $treeAfterPak) { throw 'A nested timestamp-preserving mod-precedence INI edit did not change the recursive dependency listing.' }
$treePy = Join-Path $modDir 'converter.py'
$treePyTime = (Get-Item -LiteralPath $treePy).LastWriteTimeUtc
[IO.File]::WriteAllText($treePy, 'print("B")', [Text.Encoding]::UTF8)
(Get-Item -LiteralPath $treePy).LastWriteTimeUtc = $treePyTime
$treeAfterPy = Get-TreeListing
if ($treeAfterPy -eq $treeAfterIni) { throw 'A nested timestamp-preserving converter edit did not change the recursive dependency listing.' }
$partsOverflow = [System.Collections.Generic.List[string]]::new()
$overflowResult = Add-BzmagDependencyTree $partsOverflow $treeDir 'tree' 1
if ($overflowResult.complete) { throw 'A dependency tree over its byte budget did not report incomplete observation.' }
Remove-Item -LiteralPath $treeDir -Recurse -Force -ErrorAction SilentlyContinue
# One isolated headless validator process answers every subject; each request
# still runs the authoritative validate() against the live bytes and no result
# is reused across subjects. This removes the repeated engine start cost. The
# canonical single-process route, -NoValidatorCache and the two-process
# concurrency witness are compared below and retained.
$serviceDir = Join-Path ([IO.Path]::GetTempPath()) ('bzmag-validator-service-' + [guid]::NewGuid().ToString('N'))
$null = [IO.Directory]::CreateDirectory($serviceDir)
$serviceReady = Join-Path $serviceDir 'ready'
$serviceStop = Join-Path $serviceDir 'stop'
$serviceLog = Join-Path $serviceDir 'service.log'
$app = Join-Path $repo 'app'
$serviceProject = if ((Split-Path -Leaf $Godot) -ine 'BZ_MAP_MAG.exe') { "--path `"$app`"" } else { '' }
$serviceArgs = "--headless $serviceProject --log-file `"$serviceLog`" -- --validate-playtest-service `"$serviceDir`""
$serviceProcess = Microsoft.PowerShell.Management\Start-Process -FilePath $Godot -ArgumentList $serviceArgs -WorkingDirectory $repo -WindowStyle Hidden -PassThru
try {
$serviceDeadline = [DateTime]::UtcNow.AddSeconds(90)
while (-not (Test-Path -LiteralPath $serviceReady -PathType Leaf) -and [DateTime]::UtcNow -lt $serviceDeadline -and -not $serviceProcess.HasExited) {
    Start-Sleep -Milliseconds 50
}
if (-not (Test-Path -LiteralPath $serviceReady -PathType Leaf)) {
    $detail = if (Test-Path -LiteralPath $serviceLog) { (Get-Content -LiteralPath $serviceLog -Tail 8) -join ' ' } else { '' }
    throw "The isolated validator service did not become ready. $detail"
}
$common = @{ Game = $Game; Godot = $Godot; VrvSource = $VrvSource; ValidatorCache = $validatorCache; ValidatorService = $serviceDir; AllowBoundedWorkshopForTest = $true; SharedDependencyIdentity = $true }
$source = Join-Path $repo 'map_references/Brave Lil Toaster/braveliltoaster.bzn'
$stock = & $launcher @common -Mission $source -ValidateOnly
# A malformed service request must receive a published error response; the
# request record is retired only after that response exists.
$malformedId = [guid]::NewGuid().ToString('N')
$malformedRequest = Join-Path $serviceDir ('req-' + $malformedId + '.json')
$malformedResponse = Join-Path $serviceDir ('res-' + $malformedId + '.json')
[IO.File]::WriteAllText($malformedRequest, '{"mission":', [Text.Encoding]::UTF8)
$malformedDeadline = [DateTime]::UtcNow.AddSeconds(30)
while (-not (Test-Path -LiteralPath $malformedResponse -PathType Leaf) -and [DateTime]::UtcNow -lt $malformedDeadline) { Start-Sleep -Milliseconds 50 }
if (-not (Test-Path -LiteralPath $malformedResponse -PathType Leaf)) { throw 'The service did not answer a malformed request.' }
$malformedRecord = Get-Content -LiteralPath $malformedResponse -Raw -Encoding UTF8 | ConvertFrom-Json
if (-not ($malformedRecord.PSObject.Properties.Name -contains 'error')) { throw 'A malformed request did not produce an explicit error response.' }
if (Test-Path -LiteralPath $malformedRequest) { throw 'A malformed request record survived its published error response.' }
# A schema-shaped request with null mission/options fields must be answered with
# an explicit error; int()/String()/bool() of null used to abort the service
# loop with a script error and leave the request unanswered.
$nullId = [guid]::NewGuid().ToString('N')
$nullRequest = Join-Path $serviceDir ('req-' + $nullId + '.json')
$nullResponse = Join-Path $serviceDir ('res-' + $nullId + '.json')
[IO.File]::WriteAllText($nullRequest, '{"mission":null,"options":{"game":null,"vrv":null,"noscript":null,"asset_roots":null}}', [Text.Encoding]::UTF8)
$nullDeadline = [DateTime]::UtcNow.AddSeconds(30)
while (-not (Test-Path -LiteralPath $nullResponse -PathType Leaf) -and [DateTime]::UtcNow -lt $nullDeadline) { Start-Sleep -Milliseconds 50 }
if (-not (Test-Path -LiteralPath $nullResponse -PathType Leaf)) { throw 'The service did not answer a request with null fields.' }
$nullRecord = Get-Content -LiteralPath $nullResponse -Raw -Encoding UTF8 | ConvertFrom-Json
if (-not ($nullRecord.PSObject.Properties.Name -contains 'error')) { throw 'A request with null fields did not produce an explicit error response.' }
if (@(Select-String -LiteralPath $serviceLog -Pattern 'SCRIPT ERROR' -ErrorAction SilentlyContinue).Count -gt 0) {
    throw 'The validator service logged a script error for a request with null fields.'
}
# Non-textual entries in asset_roots or in an asset-profile folder list are data
# from a JSON file/request; they must be skipped, not cast with String(null).
$badProfile = Join-Path $serviceDir 'profile-with-null-folder.json'
[IO.File]::WriteAllText($badProfile, '{"folders":[null,"",5]}', [Text.Encoding]::UTF8)
$rootId = [guid]::NewGuid().ToString('N')
$rootRequest = Join-Path $serviceDir ('req-' + $rootId + '.json')
$rootResponse = Join-Path $serviceDir ('res-' + $rootId + '.json')
$rootPayload = @{
    mission = $source
    options = @{ game = $Game; asset_roots = @($null, ''); asset_profile = $badProfile }
} | ConvertTo-Json -Depth 6 -Compress
[IO.File]::WriteAllText($rootRequest, $rootPayload, [Text.Encoding]::UTF8)
$rootDeadline = [DateTime]::UtcNow.AddSeconds(60)
while (-not (Test-Path -LiteralPath $rootResponse -PathType Leaf) -and [DateTime]::UtcNow -lt $rootDeadline) { Start-Sleep -Milliseconds 50 }
if (-not (Test-Path -LiteralPath $rootResponse -PathType Leaf)) { throw 'The service did not answer a request with non-textual asset roots.' }
$rootRecord = Get-Content -LiteralPath $rootResponse -Raw -Encoding UTF8 | ConvertFrom-Json
if (-not ($rootRecord.PSObject.Properties.Name -contains 'route') -or
    -not ($rootRecord.PSObject.Properties.Name -contains 'compatibility') -or
    [string]$rootRecord.compatibility.schema -ne 'bzmag.compatibility-result/1') {
    throw 'A request with non-textual asset roots did not produce a canonical validation result.'
}
if (@(Select-String -LiteralPath $serviceLog -Pattern 'SCRIPT ERROR' -ErrorAction SilentlyContinue).Count -gt 0) {
    throw 'The validator service logged a script error for non-textual asset roots.'
}
# A forced response-publication failure must keep the request record and must
# not fabricate a response; the service must still answer a later request.
$failId = [guid]::NewGuid().ToString('N')
$failRequest = Join-Path $serviceDir ('req-' + $failId + '.json')
$failResponse = Join-Path $serviceDir ('res-' + $failId + '.json')
[IO.File]::WriteAllText($failRequest, (@{
    mission = $source
    options = @{ _test_fail_response_publish = $true }
} | ConvertTo-Json -Depth 4 -Compress), [Text.Encoding]::UTF8)
Start-Sleep -Milliseconds 900
if (Test-Path -LiteralPath $failResponse -PathType Leaf) { throw 'A forced publication failure still produced a response file.' }
if (-not (Test-Path -LiteralPath $failRequest -PathType Leaf)) { throw 'A failed response publication removed the only request record.' }
Remove-Item -LiteralPath $failRequest -Force -ErrorAction SilentlyContinue
$afterPublishFailure = & $launcher @common -Mission $source -ValidateOnly
if ($afterPublishFailure.Compatibility.validationStatus -ne $stock.Compatibility.validationStatus) {
    throw 'The service stopped answering after a forced response-publication failure.'
}
# NS18 Wave E (T-252) adversarial publication witnesses against the main
# service (default 30 s deadline): a partial in-place write that pauses
# longer than any probe interval and then completes must receive the real
# validation result, never a permanent Malformed verdict.
$pauseId = [guid]::NewGuid().ToString('N')
$pauseRequest = Join-Path $serviceDir ('req-' + $pauseId + '.json')
$pauseResponse = Join-Path $serviceDir ('res-' + $pauseId + '.json')
$pausePayload = (@{ mission = $source; options = @{ game = $Game; vrv = $VrvSource } } | ConvertTo-Json -Depth 4 -Compress)
$pauseStream = [IO.File]::Open($pauseRequest, [IO.FileMode]::Create, [IO.FileAccess]::Write, [IO.FileShare]::Read)
try {
    $pauseBytes = [Text.Encoding]::UTF8.GetBytes($pausePayload)
    $pauseHead = [int]($pauseBytes.Length / 2)
    $pauseStream.Write($pauseBytes, 0, $pauseHead)
    $pauseStream.Flush($true)
    Start-Sleep -Milliseconds 1500
    $pauseStream.Write($pauseBytes, $pauseHead, $pauseBytes.Length - $pauseHead)
    $pauseStream.Flush($true)
} finally { $pauseStream.Close() }
$pauseDeadline = [DateTime]::UtcNow.AddSeconds(60)
while (-not (Test-Path -LiteralPath $pauseResponse -PathType Leaf) -and [DateTime]::UtcNow -lt $pauseDeadline) { Start-Sleep -Milliseconds 50 }
if (-not (Test-Path -LiteralPath $pauseResponse -PathType Leaf)) { throw 'A paused-then-completed in-place request was never answered.' }
$pauseRecord = Get-Content -LiteralPath $pauseResponse -Raw -Encoding UTF8 | ConvertFrom-Json
if ($pauseRecord.PSObject.Properties.Name -contains 'error') { throw 'A paused-then-completed request received a permanent error instead of validation.' }
if (-not ($pauseRecord.PSObject.Properties.Name -contains 'route') -or [string]$pauseRecord.compatibility.schema -ne 'bzmag.compatibility-result/1') { throw 'A paused-then-completed request did not produce a canonical validation result.' }
if (@(Select-String -LiteralPath $serviceLog -Pattern 'SCRIPT ERROR' -ErrorAction SilentlyContinue).Count -gt 0) { throw 'The validator service logged a script error for a paused request.' }
# Duplicate request id: a second req-<id>.json for an already-answered id
# must be retired idempotently without replacing the first response.
$dupResponseBefore = [IO.File]::ReadAllText($pauseResponse, [Text.Encoding]::UTF8)
[IO.File]::WriteAllText($pauseRequest, $pausePayload, [Text.Encoding]::UTF8)
Start-Sleep -Milliseconds 1200
if (Test-Path -LiteralPath $pauseRequest -PathType Leaf) { throw 'A duplicate request id was not retired after the first answer.' }
if (([IO.File]::ReadAllText($pauseResponse, [Text.Encoding]::UTF8)) -ne $dupResponseBefore) { throw 'A duplicate request id replaced the first authoritative response.' }
# NS18 Wave E bounded cases run against a short-deadline service instance:
# permanently empty and oversized requests receive bounded terminal errors.
$advDir = Join-Path ([IO.Path]::GetTempPath()) ('bzmag-adv-service-' + [guid]::NewGuid().ToString('N'))
$null = [IO.Directory]::CreateDirectory($advDir)
$env:BZMAG_SERVICE_REQUEST_DEADLINE_MS = '3000'
$advArgs = "--headless $serviceProject --log-file `"$(Join-Path $advDir 'service.log')`" -- --validate-playtest-service `"$advDir`""
$advProcess = Microsoft.PowerShell.Management\Start-Process -FilePath $Godot -ArgumentList $advArgs -WorkingDirectory $repo -WindowStyle Hidden -PassThru
Remove-Item Env:BZMAG_SERVICE_REQUEST_DEADLINE_MS -ErrorAction SilentlyContinue
$advReady = Join-Path $advDir 'ready'
$advDeadline = [DateTime]::UtcNow.AddSeconds(90)
while (-not (Test-Path -LiteralPath $advReady -PathType Leaf) -and [DateTime]::UtcNow -lt $advDeadline -and -not $advProcess.HasExited) { Start-Sleep -Milliseconds 50 }
if (-not (Test-Path -LiteralPath $advReady -PathType Leaf)) { throw 'The adversarial validator service did not become ready.' }
try {
    $emptyId = [guid]::NewGuid().ToString('N')
    $emptyRequest = Join-Path $advDir ('req-' + $emptyId + '.json')
    $emptyResponse = Join-Path $advDir ('res-' + $emptyId + '.json')
    [IO.File]::WriteAllText($emptyRequest, '', [Text.Encoding]::UTF8)
    $emptyDeadline = [DateTime]::UtcNow.AddSeconds(20)
    while (-not (Test-Path -LiteralPath $emptyResponse -PathType Leaf) -and [DateTime]::UtcNow -lt $emptyDeadline) { Start-Sleep -Milliseconds 50 }
    if (-not (Test-Path -LiteralPath $emptyResponse -PathType Leaf)) { throw 'A permanently empty request never received its bounded terminal error.' }
    $emptyRecord = Get-Content -LiteralPath $emptyResponse -Raw -Encoding UTF8 | ConvertFrom-Json
    if (-not ($emptyRecord.PSObject.Properties.Name -contains 'error')) { throw 'A permanently empty request did not produce an explicit error response.' }
    $overId = [guid]::NewGuid().ToString('N')
    $overRequest = Join-Path $advDir ('req-' + $overId + '.json')
    $overResponse = Join-Path $advDir ('res-' + $overId + '.json')
    [IO.File]::WriteAllText($overRequest, ('{"mission":"' + ('x' * (1024 * 1024 + 16)) + '"}'), [Text.Encoding]::UTF8)
    $overDeadline = [DateTime]::UtcNow.AddSeconds(20)
    while (-not (Test-Path -LiteralPath $overResponse -PathType Leaf) -and [DateTime]::UtcNow -lt $overDeadline) { Start-Sleep -Milliseconds 50 }
    if (-not (Test-Path -LiteralPath $overResponse -PathType Leaf)) { throw 'An oversized request never received its bounded terminal error.' }
    $overRecord = Get-Content -LiteralPath $overResponse -Raw -Encoding UTF8 | ConvertFrom-Json
    if (-not ($overRecord.PSObject.Properties.Name -contains 'error')) { throw 'An oversized request did not produce an explicit error response.' }
    if (@(Select-String -LiteralPath (Join-Path $advDir 'service.log') -Pattern 'SCRIPT ERROR' -ErrorAction SilentlyContinue).Count -gt 0) { throw 'The adversarial validator service logged a script error.' }
    # NS19 Wave B (F84-02/F84-09) saturation witnesses on the same short-
    # deadline instance: 257 simultaneous requests (255/256/257 boundary
    # plus margin). Every admitted request must reach a terminal result
    # (valid or explicit error); requests refused at admission must carry
    # the explicit saturation error -- never silent loss, never a renewed
    # deadline. A malformed request flooded alongside valid ones must not
    # block unrelated valid requests from their results.
    $satCount = 257
    $satIds = @()
    $satStarted = [DateTime]::UtcNow
    for ($i = 0; $i -lt $satCount; $i++) {
        $satId = ('sat19{0:d3}' -f $i) + [guid]::NewGuid().ToString('N').Substring(0, 20)
        $satIds += $satId
        if ($i % 17 -eq 0) {
            $satPayload = '{"mission":'
        } elseif ($i % 17 -eq 1) {
            $satPayload = ''
        } else {
            $satPayload = (@{ mission = $source; options = @{ game = $Game; vrv = $VrvSource } } | ConvertTo-Json -Depth 4 -Compress)
        }
        [IO.File]::WriteAllText((Join-Path $advDir ('req-' + $satId + '.json')), $satPayload, [Text.Encoding]::UTF8)
    }
    $satDeadline = [DateTime]::UtcNow.AddSeconds(150)
    $satPending = @($satIds)
    while ($satPending.Count -gt 0 -and [DateTime]::UtcNow -lt $satDeadline) {
        Start-Sleep -Milliseconds 200
        $satPending = @($satIds | Where-Object { -not (Test-Path -LiteralPath (Join-Path $advDir ('res-' + $_ + '.json')) -PathType Leaf) })
    }
    if ($satPending.Count -gt 0) { throw "Saturation: $($satPending.Count) of $satCount requests never received a terminal response (silent loss). First pending: $($satPending[0])" }
    $satValid = 0; $satError = 0; $satRefused = 0
    foreach ($satId in $satIds) {
        $satRecord = Get-Content -LiteralPath (Join-Path $advDir ('res-' + $satId + '.json')) -Raw -Encoding UTF8 | ConvertFrom-Json
        if ($satRecord.PSObject.Properties.Name -contains 'error') {
            $satError++
            if ([string]$satRecord.error -like '*saturated*') { $satRefused++ }
        } elseif ($satRecord.PSObject.Properties.Name -contains 'route') { $satValid++ }
        else { throw "Saturation: a terminal response for $satId carried neither a result nor an error." }
    }
    if ($satValid -lt 200) { throw "Saturation: only $satValid valid results from $satCount requests (valid starved by malformed/saturation traffic)." }
    if (@(Select-String -LiteralPath (Join-Path $advDir 'service.log') -Pattern 'SCRIPT ERROR' -ErrorAction SilentlyContinue).Count -gt 0) { throw 'The saturation service logged a script error.' }
    # Deadline monotonicity: a request that vanishes mid-flight and later
    # reappears must NOT mint a fresh deadline. Write it, let the service
    # anchor it, delete it for longer than the (3 s) deadline, rewrite the
    # same malformed content, and require the terminal Malformed answer
    # within one short window -- a renewed deadline would withhold the
    # answer for a full grace+horizon cycle again (~3 s+); the anchored
    # deadline answers immediately on reappearance.
    $vanishId = 'vanish19' + [guid]::NewGuid().ToString('N').Substring(0, 16)
    $vanishRequest = Join-Path $advDir ('req-' + $vanishId + '.json')
    $vanishResponse = Join-Path $advDir ('res-' + $vanishId + '.json')
    [IO.File]::WriteAllText($vanishRequest, '{"mission":', [Text.Encoding]::UTF8)
    Start-Sleep -Milliseconds 800
    Remove-Item -LiteralPath $vanishRequest -Force -ErrorAction SilentlyContinue
    Start-Sleep -Milliseconds 3600
    [IO.File]::WriteAllText($vanishRequest, '{"mission":', [Text.Encoding]::UTF8)
    $vanishRestart = [DateTime]::UtcNow
    $vanishDeadline = [DateTime]::UtcNow.AddSeconds(12)
    while (-not (Test-Path -LiteralPath $vanishResponse -PathType Leaf) -and [DateTime]::UtcNow -lt $vanishDeadline) { Start-Sleep -Milliseconds 50 }
    if (-not (Test-Path -LiteralPath $vanishResponse -PathType Leaf)) { throw 'A vanished-and-reappeared request never received its anchored-deadline terminal answer.' }
    $vanishRecord = Get-Content -LiteralPath $vanishResponse -Raw -Encoding UTF8 | ConvertFrom-Json
    if (-not ($vanishRecord.PSObject.Properties.Name -contains 'error')) { throw 'A vanished-and-reappeared malformed request did not produce an explicit error response.' }
} finally {
    [IO.File]::WriteAllText((Join-Path $advDir 'stop'), 'stop', [Text.Encoding]::UTF8)
    try { $advProcess.WaitForExit(15000) | Out-Null } catch {}
    if (-not $advProcess.HasExited) { Stop-Process -Id $advProcess.Id -Force -ErrorAction SilentlyContinue }
    Remove-Item -LiteralPath $advDir -Recurse -Force -ErrorAction SilentlyContinue
}
# Service lifecycle witnesses. A slow service must make the client time out,
# keep the request record and later publish a response that a new request with a
# new id cannot consume.
$lifeCommon = @{ Game = $Game; Godot = $Godot; VrvSource = $VrvSource }
$slowDir = Join-Path ([IO.Path]::GetTempPath()) ('bzmag-slow-service-' + [guid]::NewGuid().ToString('N'))
$null = [IO.Directory]::CreateDirectory($slowDir)
$env:BZMAG_SERVICE_TEST_HOLD_MS = '3500'
$slowArgs = "--headless $serviceProject --log-file `"$(Join-Path $slowDir 'service.log')`" -- --validate-playtest-service `"$slowDir`""
$slowProcess = Microsoft.PowerShell.Management\Start-Process -FilePath $Godot -ArgumentList $slowArgs -WorkingDirectory $repo -WindowStyle Hidden -PassThru
Remove-Item Env:BZMAG_SERVICE_TEST_HOLD_MS -ErrorAction SilentlyContinue
$slowReady = Join-Path $slowDir 'ready'
$slowDeadline = [DateTime]::UtcNow.AddSeconds(90)
while (-not (Test-Path -LiteralPath $slowReady -PathType Leaf) -and [DateTime]::UtcNow -lt $slowDeadline -and -not $slowProcess.HasExited) { Start-Sleep -Milliseconds 50 }
if (-not (Test-Path -LiteralPath $slowReady -PathType Leaf)) { throw 'The slow validator service did not become ready.' }
try {
    $timeoutThrew = $false
    try { $null = & $launcher @lifeCommon -Mission $source -ValidateOnly -ValidatorService $slowDir -ValidatorTimeoutMs 1200 } catch { $timeoutThrew = $true }
    if (-not $timeoutThrew) { throw 'A slow service did not time out the client.' }
    if (@(Get-ChildItem -LiteralPath $slowDir -File -Filter 'req-*.json').Count -lt 1) { throw 'A client timeout removed the only request record.' }
    $slowResDeadline = [DateTime]::UtcNow.AddSeconds(20)
    while (@(Get-ChildItem -LiteralPath $slowDir -File -Filter 'res-*.json').Count -eq 0 -and [DateTime]::UtcNow -lt $slowResDeadline) { Start-Sleep -Milliseconds 100 }
    if (@(Get-ChildItem -LiteralPath $slowDir -File -Filter 'res-*.json').Count -eq 0) { throw 'The slow service never published the late response.' }
    $afterLate = & $launcher @lifeCommon -Mission $source -ValidateOnly -ValidatorService $slowDir
    if ($afterLate.Compatibility.validationStatus -ne $stock.Compatibility.validationStatus) { throw 'A late response corrupted the next service request.' }
} finally {
    try { $slowProcess.WaitForExit(1000) | Out-Null } catch {}
    if (-not $slowProcess.HasExited) { Stop-Process -Id $slowProcess.Id -Force -ErrorAction SilentlyContinue }
    Remove-Item -LiteralPath $slowDir -Recurse -Force -ErrorAction SilentlyContinue
}
# Termination during validation leaves the request and publishes no response.
$termDir = Join-Path ([IO.Path]::GetTempPath()) ('bzmag-term-service-' + [guid]::NewGuid().ToString('N'))
$null = [IO.Directory]::CreateDirectory($termDir)
$env:BZMAG_SERVICE_TEST_HOLD_MS = '5000'
$termArgs = "--headless $serviceProject --log-file `"$(Join-Path $termDir 'service.log')`" -- --validate-playtest-service `"$termDir`""
$termProcess = Microsoft.PowerShell.Management\Start-Process -FilePath $Godot -ArgumentList $termArgs -WorkingDirectory $repo -WindowStyle Hidden -PassThru
Remove-Item Env:BZMAG_SERVICE_TEST_HOLD_MS -ErrorAction SilentlyContinue
$termReady = Join-Path $termDir 'ready'
$termDeadline = [DateTime]::UtcNow.AddSeconds(90)
while (-not (Test-Path -LiteralPath $termReady -PathType Leaf) -and [DateTime]::UtcNow -lt $termDeadline -and -not $termProcess.HasExited) { Start-Sleep -Milliseconds 50 }
if (-not (Test-Path -LiteralPath $termReady -PathType Leaf)) { throw 'The termination-test service did not become ready.' }
$termId = [guid]::NewGuid().ToString('N')
$termRequest = Join-Path $termDir ('req-' + $termId + '.json')
$termResponse = Join-Path $termDir ('res-' + $termId + '.json')
[IO.File]::WriteAllText($termRequest, (@{
    mission = $source
    options = @{ game = $Game; vrv = $VrvSource }
} | ConvertTo-Json -Depth 4 -Compress), [Text.Encoding]::UTF8)
Start-Sleep -Milliseconds 500
Stop-Process -Id $termProcess.Id -Force -ErrorAction SilentlyContinue
try { $termProcess.WaitForExit(10000) | Out-Null } catch {}
if (-not (Test-Path -LiteralPath $termRequest -PathType Leaf)) { throw 'Service termination removed the in-flight request record.' }
if (Test-Path -LiteralPath $termResponse -PathType Leaf) { throw 'Service termination published a partial response.' }
Remove-Item -LiteralPath $termDir -Recurse -Force -ErrorAction SilentlyContinue
# Stop during an active request: the in-flight request either completes with a
# parseable response or remains; no partial response is published.
$stopDir = Join-Path ([IO.Path]::GetTempPath()) ('bzmag-stop-service-' + [guid]::NewGuid().ToString('N'))
$null = [IO.Directory]::CreateDirectory($stopDir)
$env:BZMAG_SERVICE_TEST_HOLD_MS = '3000'
$stopArgs = "--headless $serviceProject --log-file `"$(Join-Path $stopDir 'service.log')`" -- --validate-playtest-service `"$stopDir`""
$stopProcess = Microsoft.PowerShell.Management\Start-Process -FilePath $Godot -ArgumentList $stopArgs -WorkingDirectory $repo -WindowStyle Hidden -PassThru
Remove-Item Env:BZMAG_SERVICE_TEST_HOLD_MS -ErrorAction SilentlyContinue
$stopReady = Join-Path $stopDir 'ready'
$stopDeadline = [DateTime]::UtcNow.AddSeconds(90)
while (-not (Test-Path -LiteralPath $stopReady -PathType Leaf) -and [DateTime]::UtcNow -lt $stopDeadline -and -not $stopProcess.HasExited) { Start-Sleep -Milliseconds 50 }
if (-not (Test-Path -LiteralPath $stopReady -PathType Leaf)) { throw 'The stop-test service did not become ready.' }
$stopId = [guid]::NewGuid().ToString('N')
$stopRequest = Join-Path $stopDir ('req-' + $stopId + '.json')
$stopResponse = Join-Path $stopDir ('res-' + $stopId + '.json')
[IO.File]::WriteAllText($stopRequest, (@{
    mission = $source
    options = @{ game = $Game; vrv = $VrvSource }
} | ConvertTo-Json -Depth 4 -Compress), [Text.Encoding]::UTF8)
Start-Sleep -Milliseconds 300
[IO.File]::WriteAllText((Join-Path $stopDir 'stop'), 'stop', [Text.Encoding]::UTF8)
try { $stopProcess.WaitForExit(20000) | Out-Null } catch {}
if (-not $stopProcess.HasExited) { Stop-Process -Id $stopProcess.Id -Force -ErrorAction SilentlyContinue }
if (Test-Path -LiteralPath $stopResponse -PathType Leaf) {
    try { $null = Get-Content -LiteralPath $stopResponse -Raw -Encoding UTF8 | ConvertFrom-Json } catch { throw 'A stopped service published a partial response.' }
} elseif (-not (Test-Path -LiteralPath $stopRequest -PathType Leaf)) {
    throw 'A stopped service removed the request without a response.'
}
Remove-Item -LiteralPath $stopDir -Recurse -Force -ErrorAction SilentlyContinue
# A stale service directory must time out, never report a cached or fabricated result.
$staleDir = Join-Path ([IO.Path]::GetTempPath()) ('bzmag-stale-service-' + [guid]::NewGuid().ToString('N'))
$null = [IO.Directory]::CreateDirectory($staleDir)
[IO.File]::WriteAllText((Join-Path $staleDir 'ready'), 'ready', [Text.Encoding]::UTF8)
$staleThrew = $false
try { $null = & $launcher @lifeCommon -Mission $source -ValidateOnly -ValidatorService $staleDir -ValidatorTimeoutMs 1200 } catch { $staleThrew = $true }
if (-not $staleThrew) { throw 'A stale service directory produced a result instead of a timeout.' }
if (@(Get-ChildItem -LiteralPath $staleDir -File -Filter 'req-*.json').Count -lt 1) { throw 'A stale service timeout removed the request record.' }
Remove-Item -LiteralPath $staleDir -Recurse -Force -ErrorAction SilentlyContinue
# An unexpected response schema is refused and never cached.
$fakeDir = Join-Path ([IO.Path]::GetTempPath()) ('bzmag-fake-service-' + [guid]::NewGuid().ToString('N'))
$null = [IO.Directory]::CreateDirectory($fakeDir)
$fakeStop = Join-Path $fakeDir 'stop'
$fakeJob = Start-Job -ScriptBlock {
    param($Dir, $Stop)
    while (-not (Test-Path -LiteralPath $Stop)) {
        foreach ($req in @(Get-ChildItem -LiteralPath $Dir -File -Filter 'req-*.json' -ErrorAction SilentlyContinue)) {
            $id = $req.BaseName.Substring(4)
            [IO.File]::WriteAllText((Join-Path $Dir ('res-' + $id + '.json')), '{"bogus":true}', [Text.Encoding]::UTF8)
            Remove-Item -LiteralPath $req.FullName -Force -ErrorAction SilentlyContinue
        }
        Start-Sleep -Milliseconds 50
    }
} -ArgumentList $fakeDir, $fakeStop
try {
    $schemaThrew = $false
    try { $null = & $launcher @lifeCommon -Mission $source -ValidateOnly -ValidatorService $fakeDir } catch { $schemaThrew = $_.Exception.Message -like '*Unexpected validator service response schema*' }
    if (-not $schemaThrew) { throw 'An unexpected service response schema was not refused.' }
} finally {
    [IO.File]::WriteAllText($fakeStop, 'stop', [Text.Encoding]::UTF8)
    try { $fakeJob | Stop-Job -ErrorAction SilentlyContinue; $fakeJob | Remove-Job -Force -ErrorAction SilentlyContinue } catch {}
    Remove-Item -LiteralPath $fakeDir -Recurse -Force -ErrorAction SilentlyContinue
}
# Canonical route comparison: the service result for this subject must equal a
# real single-process, uncached validation of the same subject.
$directStock = & $launcher -Game $Game -Godot $Godot -VrvSource $VrvSource -Mission $source -ValidateOnly -NoValidatorCache
$stockCompatEqual = (($directStock.Compatibility | ConvertTo-Json -Depth 20 -Compress) -eq ($stock.Compatibility | ConvertTo-Json -Depth 20 -Compress))
if (-not $stockCompatEqual -or
    $directStock.LaunchRoute -ne $stock.LaunchRoute -or
    $directStock.Compatibility.validationStatus -ne $stock.Compatibility.validationStatus -or
    (Split-Path -Leaf $directStock.MissionDll) -ne (Split-Path -Leaf $stock.MissionDll)) {
    throw 'The isolated validator service disagreed with the canonical single-process route for the stock/convert subject.'
}
if ($stock.ScriptCheck -ne 'resolved' -or (Split-Path -Leaf $stock.MissionDll) -ne 'strategy02.dll') {
    throw 'The stock mission DLL did not resolve.'
}
# Validator result cache: the first call of a subject must execute a real
# validator process and record its result; an identical repeat must reuse the
# recorded result; a cache-disabled call must still work; and a content change
# to the same mission path must produce a NEW entry rather than a stale hit.
# The isolated service must never write the production cache: its fixed-install
# assumptions stay inside the harness.
$serviceEntries = @(Get-ChildItem -LiteralPath $validatorCache -File -Filter '*.json').Count
if ($serviceEntries -ne 0) { throw 'The isolated validator service wrote a production cache entry.' }
$cacheCommon = @{ Game = $Game; Godot = $Godot; VrvSource = $VrvSource; ValidatorCache = $validatorCache; ValidatorService = $serviceDir; ServiceCacheAuthority = $true; AllowBoundedWorkshopForTest = $true; SharedDependencyIdentity = $true }
$cacheSeed = & $launcher @cacheCommon -Mission $source -ValidateOnly
if ($cacheSeed.Compatibility.validationStatus -ne $stock.Compatibility.validationStatus) {
    throw 'The single-process cache seed disagreed with the service result.'
}
$cacheEntriesAfterFirst = @(Get-ChildItem -LiteralPath $validatorCache -File -Filter '*.json').Count
if ($cacheEntriesAfterFirst -lt 1) { throw 'The first validation did not record a validator result cache entry.' }
$firstCacheEntry = @(Get-ChildItem -LiteralPath $validatorCache -File -Filter '*.json' | Sort-Object Name | Select-Object -First 1).FullName
$cacheStampBefore = @(Get-ChildItem -LiteralPath $validatorCache -File -Filter '*.json' | Sort-Object Name | ForEach-Object { $_.Name + ':' + $_.LastWriteTimeUtc.Ticks })
$repeat = & $launcher @cacheCommon -Mission $source -ValidateOnly
$cacheStampAfter = @(Get-ChildItem -LiteralPath $validatorCache -File -Filter '*.json' | Sort-Object Name | ForEach-Object { $_.Name + ':' + $_.LastWriteTimeUtc.Ticks })
if (($cacheStampBefore -join '|') -ne ($cacheStampAfter -join '|')) {
    throw 'A repeated identical validation rewrote the cache instead of reusing the recorded result.'
}
if ($repeat.LaunchRoute -ne $stock.LaunchRoute -or $repeat.Compatibility.validationStatus -ne $stock.Compatibility.validationStatus) {
    throw 'A cached validation result did not match the process-produced result for the same subject.'
}
$uncached = & $launcher @cacheCommon -Mission $source -ValidateOnly -NoValidatorCache
if ($uncached.LaunchRoute -ne $stock.LaunchRoute -or $uncached.Compatibility.validationStatus -ne $stock.Compatibility.validationStatus) {
    throw 'The cache-disabled route disagreed with the cached result for the same subject.'
}
# A corrupt cache response must be treated as a miss and revalidated, not as
# a false PASS. Tamper only the cached verdict while keeping schema/key intact.
$cacheRecord = Get-Content -LiteralPath $firstCacheEntry -Raw -Encoding UTF8 | ConvertFrom-Json
$cacheRecord.response.compatibility.validationStatus = 'UNVERIFIED'
[IO.File]::WriteAllText($firstCacheEntry, ($cacheRecord | ConvertTo-Json -Depth 8 -Compress), [Text.Encoding]::UTF8)
$afterCorruption = & $launcher @cacheCommon -Mission $source -ValidateOnly
if ($afterCorruption.Compatibility.validationStatus -ne $stock.Compatibility.validationStatus) {
    throw 'A tampered cached verdict was reused instead of revalidating the subject.'
}
# An empty files object is not proof of a validated subject.
$emptyFilesRecord = Get-Content -LiteralPath $firstCacheEntry -Raw -Encoding UTF8 | ConvertFrom-Json
$emptyFilesRecord.response.files = [pscustomobject]@{}
[IO.File]::WriteAllText($firstCacheEntry, ($emptyFilesRecord | ConvertTo-Json -Depth 8 -Compress), [Text.Encoding]::UTF8)
$afterEmptyFiles = & $launcher @cacheCommon -Mission $source -ValidateOnly
if ($afterEmptyFiles.Compatibility.validationStatus -ne $stock.Compatibility.validationStatus) {
    throw 'An empty files object was reused as a cached validator success.'
}
# A files object without the mission's own identity is also a miss.
$missingIdentityRecord = Get-Content -LiteralPath $firstCacheEntry -Raw -Encoding UTF8 | ConvertFrom-Json
$missingIdentityRecord.response.files = [pscustomobject]@{ 'not-the-mission.bzn' = ('0' * 64) }
[IO.File]::WriteAllText($firstCacheEntry, ($missingIdentityRecord | ConvertTo-Json -Depth 8 -Compress), [Text.Encoding]::UTF8)
$afterMissingIdentity = & $launcher @cacheCommon -Mission $source -ValidateOnly
if ($afterMissingIdentity.Compatibility.validationStatus -ne $stock.Compatibility.validationStatus) {
    throw 'A files object without the mission identity was reused as a cached validator success.'
}
# Contradictory diagnostics are a miss: READY with ok=false and an error text.
$contradictoryRecord = Get-Content -LiteralPath $firstCacheEntry -Raw -Encoding UTF8 | ConvertFrom-Json
$contradictoryRecord.response.compatibility.validationStatus = 'READY'
$contradictoryRecord.response.compatibility.ok = $false
$contradictoryRecord.response.compatibility.error = 'contradictory diagnostics fixture'
[IO.File]::WriteAllText($firstCacheEntry, ($contradictoryRecord | ConvertTo-Json -Depth 8 -Compress), [Text.Encoding]::UTF8)
$afterContradiction = & $launcher @cacheCommon -Mission $source -ValidateOnly
if ($afterContradiction.Compatibility.validationStatus -ne $stock.Compatibility.validationStatus) {
    throw 'A contradictory READY/ok=false cache entry was reused as a cached success.'
}
# T-112: even a schema-consistent edit must miss when the observed file digests
# no longer describe the subject. Recompute the response digest so only the file
# correspondence check can reject this entry; a hit would leave the mtime alone.
$filesRecord = Get-Content -LiteralPath $firstCacheEntry -Raw -Encoding UTF8 | ConvertFrom-Json
$filesRecordKey = [IO.Path]::GetFileNameWithoutExtension($firstCacheEntry)
$filesLeaf = Split-Path -Leaf $source
$filesRecord.response.files.$filesLeaf = ('0' * 64)
$filesRecord.responseSha256 = Get-BzmagValidatorCacheResultDigest $filesRecordKey $filesRecord.response
[IO.File]::WriteAllText($firstCacheEntry, ($filesRecord | ConvertTo-Json -Depth 8 -Compress), [Text.Encoding]::UTF8)
$correspondenceTicksBefore = (Get-Item -LiteralPath $firstCacheEntry).LastWriteTimeUtc.Ticks
$afterCorrespondence = & $launcher @cacheCommon -Mission $source -ValidateOnly
$correspondenceTicksAfter = (Get-Item -LiteralPath $firstCacheEntry).LastWriteTimeUtc.Ticks
if ($correspondenceTicksAfter -eq $correspondenceTicksBefore) {
    throw 'A cached response whose file digests disagree with the subject was reused without revalidation.'
}
if ($afterCorrespondence.Compatibility.validationStatus -ne $stock.Compatibility.validationStatus) {
    throw 'A mismatched file-digest cache entry changed the revalidated result.'
}
# A syntactically valid READY is not proof: an extra field added after
# publication changes the response bytes without changing the visible verdict.
# The recorded response digest must turn it into a miss, not a trusted result.
$extraRecord = Get-Content -LiteralPath $firstCacheEntry -Raw -Encoding UTF8 | ConvertFrom-Json
$extraRecord.response | Add-Member -NotePropertyName 't112_probe' -NotePropertyValue 'unpublished' -Force
[IO.File]::WriteAllText($firstCacheEntry, ($extraRecord | ConvertTo-Json -Depth 8 -Compress), [Text.Encoding]::UTF8)
$extraTicksBefore = (Get-Item -LiteralPath $firstCacheEntry).LastWriteTimeUtc.Ticks
$afterExtra = & $launcher @cacheCommon -Mission $source -ValidateOnly
$extraTicksAfter = (Get-Item -LiteralPath $firstCacheEntry).LastWriteTimeUtc.Ticks
if ($extraTicksAfter -eq $extraTicksBefore) {
    throw 'A cache response with unpublished extra fields was reused without revalidation.'
}
if ($afterExtra.Compatibility.validationStatus -ne $stock.Compatibility.validationStatus) {
    throw 'An extra-field cache entry changed the revalidated result.'
}
# T-118: cache authority is decided from one per-subject result BEFORE any read
# or publication. A tiny dependency budget forces an incomplete observation
# through the real Start-Playtest entrypoint; the request must still validate
# uncached, report the restriction and write no authoritative entry. Clearing
# the budget must then seed and hit normally, and re-restricting must not read
# the existing entry. No script-global state may leak between requests.
$authorityCache = Join-Path ([IO.Path]::GetTempPath()) ('bzmag-cache-authority-' + [guid]::NewGuid().ToString('N'))
$authorityLog = Join-Path ([IO.Path]::GetTempPath()) ('bzmag-cache-authority-' + [guid]::NewGuid().ToString('N') + '.tsv')
$null = [IO.Directory]::CreateDirectory($authorityCache)
$authorityCommon = @{ Game = $Game; Godot = $Godot; VrvSource = $VrvSource; ValidatorCache = $authorityCache; ValidatorService = $serviceDir; ServiceCacheAuthority = $true; AllowBoundedWorkshopForTest = $true; SharedDependencyIdentity = $true }
$oldBudget = $env:BZMAG_VALIDATOR_DEPENDENCY_BUDGET_BYTES
$oldTiming = $env:BZMAG_VALIDATION_TIMING_LOG
$env:BZMAG_VALIDATION_TIMING_LOG = $authorityLog
try {
    $env:BZMAG_VALIDATOR_DEPENDENCY_BUDGET_BYTES = '1'
    $restrictedFirst = & $launcher @authorityCommon -Mission $source -ValidateOnly
    $restrictedEntries = @(Get-ChildItem -LiteralPath $authorityCache -File -Filter '*.json').Count
    if ($restrictedEntries -ne 0) { throw 'A restricted subject published an authoritative cache entry.' }
    if ($restrictedFirst.Compatibility.validationStatus -ne $stock.Compatibility.validationStatus) {
        throw 'A restricted subject did not execute real uncached validation.'
    }
    $restrictedText = Get-Content -LiteralPath $authorityLog -Raw -Encoding UTF8
    if ($restrictedText -notmatch 'cache-restricted') { throw 'A restricted subject did not report the restriction reason.' }

    Remove-Item Env:BZMAG_VALIDATOR_DEPENDENCY_BUDGET_BYTES -ErrorAction SilentlyContinue
    $eligible = & $launcher @authorityCommon -Mission $source -ValidateOnly
    $eligibleEntries = @(Get-ChildItem -LiteralPath $authorityCache -File -Filter '*.json').Count
    if ($eligibleEntries -lt 1) { throw 'An eligible subject did not publish an authoritative cache entry.' }
    $beforeRepeat = @(Get-ChildItem -LiteralPath $authorityCache -File -Filter '*.json' | ForEach-Object { $_.Name + ':' + $_.LastWriteTimeUtc.Ticks })
    $eligibleRepeat = & $launcher @authorityCommon -Mission $source -ValidateOnly
    $afterRepeat = @(Get-ChildItem -LiteralPath $authorityCache -File -Filter '*.json' | ForEach-Object { $_.Name + ':' + $_.LastWriteTimeUtc.Ticks })
    if (($beforeRepeat -join '|') -ne ($afterRepeat -join '|')) { throw 'An eligible repeat rewrote the cache instead of hitting it.' }
    if ($eligibleRepeat.Compatibility.validationStatus -ne $eligible.Compatibility.validationStatus) { throw 'The cache hit disagreed with the eligible validation.' }

    $env:BZMAG_VALIDATOR_DEPENDENCY_BUDGET_BYTES = '1'
    $hitsBeforeRestricted = ([regex]::Matches((Get-Content -LiteralPath $authorityLog -Raw -Encoding UTF8), 'cache-hit')).Count
    $restrictedAfter = & $launcher @authorityCommon -Mission $source -ValidateOnly
    $restrictedTextAfter = Get-Content -LiteralPath $authorityLog -Raw -Encoding UTF8
    $hitsAfterRestricted = ([regex]::Matches($restrictedTextAfter, 'cache-hit')).Count
    if ($hitsAfterRestricted -ne $hitsBeforeRestricted) { throw 'A restricted subject read the eligible cached entry.' }
    if ((([regex]::Matches($restrictedTextAfter, 'cache-restricted')).Count) -lt 2) { throw 'The restricted-after-eligible request did not report its restriction.' }
    $restrictedAfterEntries = @(Get-ChildItem -LiteralPath $authorityCache -File -Filter '*.json').Count
    if ($restrictedAfterEntries -ne $eligibleEntries) { throw 'The restricted-after-eligible request changed the authoritative cache.' }
    if ($restrictedAfter.Compatibility.validationStatus -ne $stock.Compatibility.validationStatus) { throw 'The restricted-after-eligible request did not validate uncached.' }

    # Enumeration failure is not a verified absence.
    $brokenRoot = Join-Path $authorityCache 'missing-asset-root'
    $entriesBeforeFailure = @(Get-ChildItem -LiteralPath $authorityCache -File -Filter '*.json').Count
    $failureRefused = $false
    try {
        $failure = & $launcher @authorityCommon -Mission $source -ValidateOnly -AssetRoots @($brokenRoot)
        if ($failure.Compatibility.validationStatus -eq 'READY') { throw 'An enumeration failure acquired a READY validator result.' }
    } catch {
        $failureRefused = $true
    }
    $entriesAfterFailure = @(Get-ChildItem -LiteralPath $authorityCache -File -Filter '*.json').Count
    if ($entriesAfterFailure -ne $entriesBeforeFailure) { throw 'An enumeration-failed subject published an authoritative cache entry.' }
    if ($failureRefused -and $entriesAfterFailure -ne $entriesBeforeFailure) { throw 'Enumeration failure changed the cache.' }

    # A malformed asset profile is an observation failure, not a verified absence.
    $badProfile = Join-Path $authorityCache 'broken-profile.json'
    [IO.File]::WriteAllText($badProfile, '{not json', [Text.Encoding]::UTF8)
    $entriesBeforeProfile = @(Get-ChildItem -LiteralPath $authorityCache -File -Filter '*.json').Count
    try {
        $profileResult = & $launcher @authorityCommon -Mission $source -ValidateOnly -AssetProfile $badProfile
        if ($profileResult.Compatibility.validationStatus -eq 'READY') { throw 'A malformed profile acquired a READY validator result.' }
    } catch {}
    $entriesAfterProfile = @(Get-ChildItem -LiteralPath $authorityCache -File -Filter '*.json').Count
    if ($entriesAfterProfile -ne $entriesBeforeProfile) { throw 'A malformed asset profile published an authoritative cache entry.' }
    "PASS: cache authority ordering and no cross-subject leakage"
} finally {
    if ($null -ne $oldBudget) { $env:BZMAG_VALIDATOR_DEPENDENCY_BUDGET_BYTES = $oldBudget } else { Remove-Item Env:BZMAG_VALIDATOR_DEPENDENCY_BUDGET_BYTES -ErrorAction SilentlyContinue }
    if ($null -ne $oldTiming) { $env:BZMAG_VALIDATION_TIMING_LOG = $oldTiming } else { Remove-Item Env:BZMAG_VALIDATION_TIMING_LOG -ErrorAction SilentlyContinue }
    Remove-Item -LiteralPath $authorityCache -Recurse -Force -ErrorAction SilentlyContinue
    Remove-Item -LiteralPath $authorityLog -Force -ErrorAction SilentlyContinue
}
# T-119: the cache checksum is keyed. A refusal edited into READY while
# recomputing a plain SHA-256 is a miss; the real uncached validation wins.
$authEntry = $firstCacheEntry
$authRecord = Get-Content -LiteralPath $authEntry -Raw -Encoding UTF8 | ConvertFrom-Json
$authKey = [IO.Path]::GetFileNameWithoutExtension($authEntry)
$authRecord.response.compatibility.validationStatus = 'MISSING_ASSETS'
$authRecord.response.compatibility.ok = $false
$authRecord.response.compatibility.error = 'synthetic refusal for the trust test'
$authRecord.responseSha256 = Get-BzmagValidatorCacheResultDigest $authKey $authRecord.response
[IO.File]::WriteAllText($authEntry, ($authRecord | ConvertTo-Json -Depth 8 -Compress), [Text.Encoding]::UTF8)
$refusalHit = & $launcher @cacheCommon -Mission $source -ValidateOnly
if ($refusalHit.Compatibility.validationStatus -ne 'MISSING_ASSETS') {
    throw 'A correctly keyed synthetic refusal was not a cache hit.'
}
$authRecord.response.compatibility.validationStatus = 'READY'
$authRecord.response.compatibility.ok = $true
$authRecord.response.compatibility.error = ''
$authRecord.responseSha256 = Get-StringSha256 ($authKey + "`n" + ($authRecord.response | ConvertTo-Json -Depth 8 -Compress))
[IO.File]::WriteAllText($authEntry, ($authRecord | ConvertTo-Json -Depth 8 -Compress), [Text.Encoding]::UTF8)
$beforePlainTamper = (Get-Item -LiteralPath $authEntry).LastWriteTimeUtc.Ticks
$afterPlainTamper = & $launcher @cacheCommon -Mission $source -ValidateOnly
$afterPlainTicks = (Get-Item -LiteralPath $authEntry).LastWriteTimeUtc.Ticks
if ($afterPlainTamper.Compatibility.validationStatus -ne $stock.Compatibility.validationStatus) {
    throw 'A refusal rewritten to READY with a plain recomputed digest acquired cache authority.'
}
if ($afterPlainTicks -eq $beforePlainTamper) {
    throw 'A plain-digest READY tamper was reused instead of revalidated.'
}
# Missing mandatory TER and an unexpected reported file are both membership misses.
$memberRecord = Get-Content -LiteralPath $authEntry -Raw -Encoding UTF8 | ConvertFrom-Json
$memberRecord.response.files.PSObject.Properties.Remove('braveliltoaster.TER')
$memberRecord.response.files | Add-Member -NotePropertyName 'ghost.bzn' -NotePropertyValue ('0' * 64) -Force
$memberRecord.responseSha256 = Get-BzmagValidatorCacheResultDigest $authKey $memberRecord.response
[IO.File]::WriteAllText($authEntry, ($memberRecord | ConvertTo-Json -Depth 8 -Compress), [Text.Encoding]::UTF8)
$beforeMember = (Get-Item -LiteralPath $authEntry).LastWriteTimeUtc.Ticks
$afterMember = & $launcher @cacheCommon -Mission $source -ValidateOnly
$afterMemberTicks = (Get-Item -LiteralPath $authEntry).LastWriteTimeUtc.Ticks
if ($afterMember.Compatibility.validationStatus -ne $stock.Compatibility.validationStatus) {
    throw 'An incomplete/unexpected member set changed the revalidated result.'
}
if ($afterMemberTicks -eq $beforeMember) {
    throw 'An incomplete or unexpected cached member set was reused instead of revalidated.'
}

# T-119: a real Workshop tree has only item stamps and immediate INI hashes.
# That is not complete content identity, so authoritative cache authority is
# restricted by default; the controlled-fixture opt-in is separately proven.
$wsCache = Join-Path ([IO.Path]::GetTempPath()) ('bzmag-workshop-authority-' + [guid]::NewGuid().ToString('N'))
$wsLog = Join-Path ([IO.Path]::GetTempPath()) ('bzmag-workshop-authority-' + [guid]::NewGuid().ToString('N') + '.tsv')
$null = [IO.Directory]::CreateDirectory($wsCache)
$oldWorkshopAllow = $env:BZMAG_VALIDATOR_CACHE_ALLOW_BOUNDED_WORKSHOP
$oldWorkshopTiming = $env:BZMAG_VALIDATION_TIMING_LOG
try {
    # A stray inherited override must not grant production authority.
    $env:BZMAG_VALIDATOR_CACHE_ALLOW_BOUNDED_WORKSHOP = '1'
    $env:BZMAG_VALIDATION_TIMING_LOG = $wsLog
    $wsCommon = @{ Game = $Game; Godot = $Godot; VrvSource = $VrvSource; ValidatorCache = $wsCache; SharedDependencyIdentity = $true }
    $wsRestricted = & $launcher @wsCommon -Mission $source -ValidateOnly
    $wsEntries = @(Get-ChildItem -LiteralPath $wsCache -File -Filter '*.json').Count
    if ($wsEntries -ne 0) { throw 'A bounded workshop subject published an authoritative cache entry.' }
    if ($wsRestricted.Compatibility.validationStatus -ne $stock.Compatibility.validationStatus) {
        throw 'A bounded workshop subject did not validate uncached.'
    }
    $wsText = Get-Content -LiteralPath $wsLog -Raw -Encoding UTF8
    if ($wsText -notmatch 'cache-restricted' -or $wsText -notmatch 'Workshop dependency completeness') {
        throw 'The bounded workshop restriction was not reported.'
    }
    Remove-Item Env:BZMAG_VALIDATOR_CACHE_ALLOW_BOUNDED_WORKSHOP -ErrorAction SilentlyContinue
    $wsEligible = & $launcher @wsCommon -Mission $source -ValidateOnly -AllowBoundedWorkshopForTest
    $wsEligibleEntries = @(Get-ChildItem -LiteralPath $wsCache -File -Filter '*.json').Count
    if ($wsEligibleEntries -lt 1) { throw 'The controlled-fixture workshop subject did not publish a cache entry.' }
    if ($wsEligible.Compatibility.validationStatus -ne $stock.Compatibility.validationStatus) { throw 'The controlled-fixture workshop result changed.' }
} finally {
    if ($null -ne $oldWorkshopAllow) { $env:BZMAG_VALIDATOR_CACHE_ALLOW_BOUNDED_WORKSHOP = $oldWorkshopAllow } else { Remove-Item Env:BZMAG_VALIDATOR_CACHE_ALLOW_BOUNDED_WORKSHOP -ErrorAction SilentlyContinue }
    if ($null -ne $oldWorkshopTiming) { $env:BZMAG_VALIDATION_TIMING_LOG = $oldWorkshopTiming } else { Remove-Item Env:BZMAG_VALIDATION_TIMING_LOG -ErrorAction SilentlyContinue }
    Remove-Item -LiteralPath $wsCache -Recurse -Force -ErrorAction SilentlyContinue
    Remove-Item -LiteralPath $wsLog -Force -ErrorAction SilentlyContinue
}
$parent = [IO.Directory]::CreateDirectory((Join-Path $repo 'build')).FullName
$root = [IO.Directory]::CreateDirectory((Join-Path $parent ('asset-test-' + [guid]::NewGuid().ToString('N')))).FullName
$cacheSubjectDir = [IO.Directory]::CreateDirectory((Join-Path $root 'cache-subject')).FullName
foreach ($item in Get-ChildItem -LiteralPath (Split-Path -Parent $source) -File) { Copy-Item -LiteralPath $item.FullName -Destination $cacheSubjectDir }
$cacheSubjectCopy = Join-Path $cacheSubjectDir 'braveliltoaster.bzn'
$null = & $launcher @cacheCommon -Mission $cacheSubjectCopy -ValidateOnly
$copyEntries = @(Get-ChildItem -LiteralPath $validatorCache -File -Filter '*.json').Count
$cacheSubjectBytes = [IO.File]::ReadAllBytes($cacheSubjectCopy)
$cacheSubjectBytes[24] = [byte](($cacheSubjectBytes[24] + 1) % 256)
[IO.File]::WriteAllBytes($cacheSubjectCopy, $cacheSubjectBytes)
$mutatedRejected = $false
try { $null = & $launcher @cacheCommon -Mission $cacheSubjectCopy -ValidateOnly; $mutatedRejected = $false } catch { $mutatedRejected = $true }
$mutatedEntries = @(Get-ChildItem -LiteralPath $validatorCache -File -Filter '*.json').Count
if (-not $mutatedRejected -and $mutatedEntries -le $copyEntries) {
    throw 'A modified mission reused the old validator result instead of validating its new bytes.'
}
# SRC-042 T-94 Wave C: the validator subject key must cover every sidecar
# check_sources() may read, including files over 4 MiB. A large companion
# rewritten with its size and timestamp preserved must force a new entry;
# the shallow directory listing cannot see that change.
$largeSubjectDir = [IO.Directory]::CreateDirectory((Join-Path $root 'cache-large-sidecar')).FullName
foreach ($item in Get-ChildItem -LiteralPath (Split-Path -Parent $source) -File) { Copy-Item -LiteralPath $item.FullName -Destination $largeSubjectDir }
$largeMission = Join-Path $largeSubjectDir 'braveliltoaster.bzn'
$largeSidecar = Join-Path $largeSubjectDir 'payload.bin'
[IO.File]::WriteAllBytes($largeSidecar, [byte[]]::new(5 * 1024 * 1024))
$null = & $launcher @cacheCommon -Mission $largeMission -ValidateOnly
$largeEntriesBefore = @(Get-ChildItem -LiteralPath $validatorCache -File -Filter '*.json').Count
$largeStamp = [IO.File]::GetLastWriteTimeUtc($largeSidecar)
$largeBytes = [IO.File]::ReadAllBytes($largeSidecar)
$largeBytes[0] = 0x5A
[IO.File]::WriteAllBytes($largeSidecar, $largeBytes)
[IO.File]::SetLastWriteTimeUtc($largeSidecar, $largeStamp)
$null = & $launcher @cacheCommon -Mission $largeMission -ValidateOnly
$largeEntriesAfter = @(Get-ChildItem -LiteralPath $validatorCache -File -Filter '*.json').Count
if ($largeEntriesAfter -le $largeEntriesBefore) {
    throw 'A >4 MiB sidecar changed with preserved size and mtime reused the stale validator cache entry.'
}
# SRC-042 R067: partial fixture creation. An interrupted cache publication may
# leave truncated JSON at the final path or a live stage file. The reader must
# treat both as a cache miss and revalidate; a fresh stage must survive a
# concurrent writer's orphan reaping; an old orphan is reaped.
#
# The subject key includes the host dependency identity (game tree, bounded
# Workshop stamps, app/import digests), which may legitimately change during
# this long stage. Ask the timing log which key this exact subject used now,
# then bind the fixture to that entry instead of guessing the newest file.
$repairLog = Join-Path $root 'cache-repair-timing.tsv'
Remove-Item -LiteralPath $repairLog -Force -ErrorAction SilentlyContinue
$oldRepairTiming = $env:BZMAG_VALIDATION_TIMING_LOG
try {
    $env:BZMAG_VALIDATION_TIMING_LOG = $repairLog
    $null = & $launcher @cacheCommon -Mission $source -ValidateOnly
} finally {
    if ($null -ne $oldRepairTiming) { $env:BZMAG_VALIDATION_TIMING_LOG = $oldRepairTiming } else { Remove-Item Env:BZMAG_VALIDATION_TIMING_LOG -ErrorAction SilentlyContinue }
}
$repairPrefix = ''
if (Test-Path -LiteralPath $repairLog -PathType Leaf) {
    foreach ($line in @(Get-Content -LiteralPath $repairLog -Encoding UTF8)) {
        $columns = $line -split "`t"
        if ($columns.Count -ge 5 -and ($columns[1] -eq 'key' -or $columns[1] -eq 'cache-hit') -and $columns[4] -match '^[0-9a-f]{8}$') {
            $repairPrefix = $columns[4]
        }
    }
}
if (-not $repairPrefix) { throw 'The repair refresh reported no subject key; cache authority changed unexpectedly.' }
$repairEntry = @(Get-ChildItem -LiteralPath $validatorCache -File -Filter ($repairPrefix + '*.json'))
if ($repairEntry.Count -ne 1) { throw "The repair subject prefix matched $($repairEntry.Count) cache entries." }
$firstCacheEntry = $repairEntry[0].FullName
$stockKey = [IO.Path]::GetFileNameWithoutExtension($firstCacheEntry)
$freshStage = Join-Path $validatorCache ($stockKey + '.' + [guid]::NewGuid().ToString('N') + '.tmp')
[IO.File]::WriteAllText($freshStage, '{"schema":"bzmag.validator-result-cache/1","subjectKey":"' + $stockKey + '","response":{"compat', [Text.Encoding]::UTF8)
[IO.File]::WriteAllText($firstCacheEntry, '{"schema":"bzmag.validator-result-cache/1","subjectKey":"' + $stockKey + '"', [Text.Encoding]::UTF8)
$repaired = & $launcher @cacheCommon -Mission $source -ValidateOnly
if ($repaired.LaunchRoute -ne $stock.LaunchRoute -or $repaired.Compatibility.validationStatus -ne $stock.Compatibility.validationStatus) {
    throw 'A truncated cache entry produced a different validation result instead of a real validation.'
}
if (-not (Test-Path -LiteralPath $freshStage -PathType Leaf)) {
    throw 'A fresh concurrent cache stage was reaped as a stale orphan.'
}
$repairedRecord = Get-Content -LiteralPath $firstCacheEntry -Raw -Encoding UTF8 | ConvertFrom-Json
if ($repairedRecord.schema -ne 'bzmag.validator-result-cache/1' -or [string]$repairedRecord.subjectKey -ne $stockKey -or $null -eq $repairedRecord.response) {
    throw 'A partial cache fixture was not repaired to a complete entry.'
}
$staleStage = Join-Path $validatorCache ($stockKey + '.' + [guid]::NewGuid().ToString('N') + '.tmp')
[IO.File]::WriteAllText($staleStage, '{"partial":true', [Text.Encoding]::UTF8)
[IO.File]::SetLastWriteTimeUtc($staleStage, [DateTime]::UtcNow.AddHours(-1))
$null = & $launcher @cacheCommon -Mission $source -ValidateOnly
if (Test-Path -LiteralPath $staleStage) {
    throw 'A stale cache stage older than the orphan cutoff was not reaped.'
}
# SRC-042 R050: concurrent readers and writers of the same uncached subject.
# Both processes must validate and publish; a reader may only ever see a
# complete entry or a miss, never a partial result.
$concurrentCache = [IO.Directory]::CreateDirectory((Join-Path $root ('cache-concurrent-' + [guid]::NewGuid().ToString('N')))).FullName
$jobScript = {
    param($LaunchScript, $GameDir, $GodotExe, $VrvDir, $MissionPath, $CacheDir, $ServiceDir)
    # The child must carry the explicit controlled-fixture switches. Both
    # clients key and publish themselves; the shared service only validates.
    # The production single-request allowance stays at the launcher default.
    & $LaunchScript -Game $GameDir -Godot $GodotExe -VrvSource $VrvDir -Mission $MissionPath -ValidatorCache $CacheDir -ValidatorService $ServiceDir -ServiceCacheAuthority -ValidateOnly -AllowBoundedWorkshopForTest -ValidatorTimeoutMs 240000
}
$jobA = Start-Job -ScriptBlock $jobScript -ArgumentList $launcher, $Game, $Godot, $VrvSource, $source, $concurrentCache, $serviceDir
$jobB = Start-Job -ScriptBlock $jobScript -ArgumentList $launcher, $Game, $Godot, $VrvSource, $source, $concurrentCache, $serviceDir
try {
    $null = Wait-Job -Job $jobA, $jobB -Timeout 300
    if ($jobA.State -ne 'Completed' -or $jobB.State -ne 'Completed') {
        throw "Concurrent validations did not both complete (A=$($jobA.State) B=$($jobB.State))."
    }
    $resultA = @(Receive-Job -Job $jobA) | Where-Object { $_.PSObject.Properties.Name -contains 'LaunchRoute' } | Select-Object -Last 1
    $resultB = @(Receive-Job -Job $jobB) | Where-Object { $_.PSObject.Properties.Name -contains 'LaunchRoute' } | Select-Object -Last 1
    if ($null -eq $resultA -or $null -eq $resultB) {
        throw 'A concurrent validation produced no result object.'
    }
    if ($resultA.LaunchRoute -ne $stock.LaunchRoute -or $resultB.LaunchRoute -ne $stock.LaunchRoute -or
        $resultA.Compatibility.validationStatus -ne $resultB.Compatibility.validationStatus) {
        throw 'Concurrent readers and writers of one cache subject disagreed on the validated result.'
    }
    $concurrentEntries = @(Get-ChildItem -LiteralPath $concurrentCache -File -Filter '*.json')
    if ($concurrentEntries.Count -lt 1) { throw 'Concurrent writers published no cache entry.' }
    foreach ($entry in $concurrentEntries) {
        $record = Get-Content -LiteralPath $entry.FullName -Raw -Encoding UTF8 | ConvertFrom-Json
        if ($record.schema -ne 'bzmag.validator-result-cache/1' -or $null -eq $record.response -or
            $record.response.compatibility.validationStatus -ne $stock.Compatibility.validationStatus) {
            throw "A concurrent publication left an incomplete cache entry: $($entry.Name)"
        }
    }
} finally {
    Remove-Job -Job $jobA, $jobB -Force -ErrorAction SilentlyContinue
}
$map = [IO.Directory]::CreateDirectory((Join-Path $root 'map')).FullName
foreach ($item in Get-ChildItem -LiteralPath (Split-Path -Parent $source) -File) { Copy-Item -LiteralPath $item.FullName -Destination $map }
$mission = Join-Path $map 'braveliltoaster.bzn'
$assetRoot = [IO.Directory]::CreateDirectory((Join-Path $root 'linked assets')).FullName
$profile = Join-Path $root 'brave.json'
[IO.File]::WriteAllText($profile, '{"folders":["linked assets"]}')
$encoding = [Text.Encoding]::GetEncoding(28591)
$original = $encoding.GetString([IO.File]::ReadAllBytes($source))

function Expect-Refusal([string] $Text, [scriptblock] $Action) {
    try {
        $null = & $Action
    } catch {
        if ($_.Exception.Message.Contains($Text)) { return }
        throw
    }
    throw "Expected a Playtest refusal containing $Text."
}

$blank = Join-Path $repo 'map_references/blank_map1/duel_map_27_autosave_01.bzn'
$template = Join-Path $VrvSource 'mod/Data/Templates/vrv_new_blank.ter'
$flat = & (Join-Path $PSScriptRoot 'New-FlatTerrainSnapshot.ps1') -Mission $blank -VrvTemplate $template -Destination (Join-Path $root 'native')
$native = & $launcher @common -Mission $flat -ValidateOnly
if ($native.LaunchRoute -ne 'native' -or $stock.LaunchRoute -ne 'convert' -or -not $native.ResolvedOdfs.ContainsKey('ivtank_vsr.odf')) {
    throw 'Verified BZN layouts did not select their expected launch routes or resolve ivtank_vsr.odf.'
}
# Cross-route isolation: after the service answered the convert subject it must
# still produce the canonical single-process result for the native subject.
$directNative = & $launcher -Game $Game -Godot $Godot -VrvSource $VrvSource -Mission $flat -ValidateOnly -NoValidatorCache
$nativeCompatEqual = (($directNative.Compatibility | ConvertTo-Json -Depth 20 -Compress) -eq ($native.Compatibility | ConvertTo-Json -Depth 20 -Compress))
if (-not $nativeCompatEqual -or
    $directNative.LaunchRoute -ne $native.LaunchRoute -or
    $directNative.Compatibility.validationStatus -ne $native.Compatibility.validationStatus -or
    -not $directNative.ResolvedOdfs.ContainsKey('ivtank_vsr.odf')) {
    throw 'The isolated validator service disagreed with the canonical single-process route for the native subject.'
}
# Converter vs asset root separation: 1192 native resolves VSR ODFs via -AssetRoots without needing -VrvSource,
# and refuses cleanly before launch when neither VSR nor -AssetRoots provides ivtank_vsr.odf.
$vsrDeps = Join-Path $Game 'VRV/deps/3532748119'
if (Test-Path -LiteralPath $vsrDeps -PathType Container) {
    Expect-Refusal 'Missing object ODF dependencies: ivtank_vsr.odf' { & $launcher -Game $Game -Godot $Godot -Mission $flat -ValidateOnly -ValidatorService $serviceDir }
    $separated = & $launcher -Game $Game -Godot $Godot -AssetRoots @($native.VrvFolders) -Mission $flat -ValidateOnly -ValidatorService $serviceDir
    if ($separated.LaunchRoute -ne 'native' -or $separated.ConverterRoot -ne '' -or -not $separated.ResolvedOdfs.ContainsKey('ivtank_vsr.odf')) {
        throw '1192 native launch failed to resolve ODFs through explicit -AssetRoots without -VrvSource.'
    }
    # Semicolon-delimited -AssetRoots across PowerShell -File process boundary (editor.gd OS.create_process contract, T-17).
    $multiJoined = (@($assetRoot) + @($native.VrvFolders)) -join ';'
    $cliOut = & powershell.exe -NoProfile -NonInteractive -File $launcher -Game $Game -Godot $Godot -AssetRoots $multiJoined -Mission $flat -ValidatorCache $validatorCache -ValidateOnly 2>&1
    if ($LASTEXITCODE -ne 0) {
        throw ("powershell.exe -File failed to parse semicolon-delimited -AssetRoots: " + ($cliOut | Out-String))
    }
    # Strict Stock isolation: -ModProfile 'stock' must NEVER mount VRV/VSR assets even if -Converter or -VrvSource is provided.
    Expect-Refusal 'Missing object ODF dependencies: ivtank_vsr.odf' {
        & $launcher -Game $Game -Godot $Godot -ModProfile 'stock' -Converter $VrvSource -VrvSource $VrvSource -Mission $flat -ValidateOnly -ValidatorService $serviceDir
    }
    # Separate -ModProfile 'vsr' resolves VSR ODFs via Workshop 1325933293 without requiring -VrvSource.
    $vsrWs = [IO.Path]::GetFullPath((Join-Path $Game '../../workshop/content/624970/1325933293'))
    if (Test-Path -LiteralPath $vsrWs -PathType Container) {
        $vsrPlan = & $launcher -Game $Game -Godot $Godot -ModProfile 'vsr' -Mission $flat -ValidateOnly -ValidatorService $serviceDir
        if ($vsrPlan.LaunchRoute -ne 'native' -or $vsrPlan.ConverterRoot -ne '' -or -not $vsrPlan.ResolvedOdfs.ContainsKey('ivtank_vsr.odf')) {
            throw 'ModProfile vsr failed to resolve VSR ODFs independently of -VrvSource.'
        }
    }
}
# Wave 1 & 2: Stock 1192 Playtest independence from stale/absent -VrvSource + unified bzmag.compatibility-result/1 + DLL SHA-256 identity.
$plgr = Join-Path $Game 'maps/Missions/Instant/PLGR/plgr.bzn'
if (Test-Path -LiteralPath $plgr -PathType Leaf) {
    $plgrCopy = [IO.Directory]::CreateDirectory((Join-Path $root 'plgr-stock')).FullName
    foreach ($item in Get-ChildItem -LiteralPath (Split-Path -Parent $plgr) -File) {
        Copy-Item -LiteralPath $item.FullName -Destination $plgrCopy
    }
    if (-not (Test-Path -LiteralPath (Join-Path $plgrCopy 'plgr.inf') -PathType Leaf)) {
        [IO.File]::WriteAllText((Join-Path $plgrCopy 'plgr.inf'), "[DESCRIPTION]`r`nmissionName = `"plgr`"`r`n")
    }
    if (-not (Test-Path -LiteralPath (Join-Path $plgrCopy 'plgr.lua') -PathType Leaf)) {
        [IO.File]::WriteAllText((Join-Path $plgrCopy 'plgr.lua'), "-- Test-only Lua stub; never launched.`r`n")
    }
    $staleStock = & $launcher -Game $Game -Godot $Godot -ModProfile 'stock' -VrvSource 'Z:/nonexistent_stale_vrv_checkout' -Mission (Join-Path $plgrCopy 'plgr.bzn') -ValidateOnly -ValidatorService $serviceDir
    if ($staleStock.LaunchRoute -ne 'native' -or $staleStock.ConverterRoot -ne '' -or $staleStock.VrvFolders.Count -ne 0) {
        throw 'Stock 1192 Playtest failed to decouple from stale/invalid -VrvSource.'
    }
    if ($null -eq $staleStock.Compatibility -or $staleStock.Compatibility.schema -ne 'bzmag.compatibility-result/1') {
        throw 'Start-Playtest -ValidateOnly did not emit unified bzmag.compatibility-result/1 contract.'
    }
    if ($null -eq $staleStock.DllIdentity -or $staleStock.DllIdentity.Status -ne 'VERIFIED_EXACT') {
        throw "Stock 1192 LuaMission.dll SHA-256 identity check did not verify as VERIFIED_EXACT (got $($staleStock.DllIdentity.Status))."
    }
    # Wave 1 PS checks: renamed Instant.dll -> Strategy02.dll is DLL_NAME_MISMATCH; mismatched -MissionProfile is MISSION_PROFILE_MISMATCH!
    $psRenamed = Join-Path $root 'ps-renamed-dll'
    $null = [IO.Directory]::CreateDirectory($psRenamed)
    Copy-Item -LiteralPath (Join-Path $Game 'Missions/Instant.dll') -Destination (Join-Path $psRenamed 'Strategy02.dll') -Force
    . (Join-Path $PSScriptRoot 'Playtest-Assets.ps1')
    $renId = Get-DllIdentityInfo (Join-Path $psRenamed 'Strategy02.dll') 'stock' 'Strategy02.dll' 'strategy' 'Strategy02.dll'
    if ($renId.Status -ne 'DLL_NAME_MISMATCH' -or $renId.Verified) {
        throw "Renamed Stock Instant.dll -> Strategy02.dll must be DLL_NAME_MISMATCH, got $($renId.Status)."
    }
    $misId = Get-DllIdentityInfo (Join-Path $Game 'Missions/Instant.dll') 'stock' 'Strategy02.dll' 'strategy' 'Instant.dll'
    if ($misId.Status -ne 'MISSION_PROFILE_MISMATCH' -or $misId.Verified) {
        throw "Actual Instant.dll with Strategy mission profile must be MISSION_PROFILE_MISMATCH, got $($misId.Status)."
    }
    $inhVrv = Get-DllIdentityInfo (Join-Path $Game 'Missions/LuaMission.dll') 'vrv' 'LuaMission.dll' 'lua' 'LuaMission.dll'
    if ($inhVrv.Status -ne 'VERIFIED_EXPLICIT_INHERITANCE' -or -not $inhVrv.Verified) {
        throw "Explicit Stock LuaMission.dll inheritance under VRV must be VERIFIED_EXPLICIT_INHERITANCE, got $($inhVrv.Status)."
    }
    # Start-Playtest -ValidateOnly with mismatched MissionProfile surfaces MISSION_PROFILE_MISMATCH
    $misPlan = & $launcher -Game $Game -Godot $Godot -ModProfile 'stock' -MissionProfile 'strategy' -Mission (Join-Path $plgrCopy 'plgr.bzn') -ValidateOnly -ValidatorService $serviceDir
    if ($misPlan.DllIdentity.Status -ne 'MISSION_PROFILE_MISMATCH' -or $misPlan.Compatibility.validationStatus -ne 'MISSION_UNVERIFIED') {
        throw "Start-Playtest -ValidateOnly failed to detect MISSION_PROFILE_MISMATCH for plgr LuaMission.dll under strategy profile."
    }
}
# Cached ODF index reuse + invalidation + same-size loose modification + ambiguity + packed DOCP .pak support.
. (Join-Path $PSScriptRoot 'Playtest-Assets.ps1')
# Wave 2 PS checks: same-size loose ODF edit + timestamp collision invalidates Get-AssetRootStamp, and real smtex.pak zlib read works!
$psStampRoot = [IO.Directory]::CreateDirectory((Join-Path $root 'ps-stamp-inv')).FullName
$psOdf = Join-Path $psStampRoot 'unit_x.odf'
[IO.File]::WriteAllText($psOdf, '[GameObjectClass] AAA')
$fixedTime = [DateTime]::new(2020, 1, 1, 0, 0, 0, [DateTimeKind]::Utc)
[IO.File]::SetLastWriteTimeUtc($psOdf, $fixedTime)
$stampA = Get-AssetRootStamp $psStampRoot $true
[IO.File]::WriteAllText($psOdf, '[GameObjectClass] BBB')
[IO.File]::SetLastWriteTimeUtc($psOdf, $fixedTime)
$stampB = Get-AssetRootStamp $psStampRoot $true
if ($stampA -eq $stampB) {
    throw 'Get-AssetRootStamp failed to invalidate on same-size + forced-timestamp-collision ODF edit.'
}
# Content hashing must not stop at 512 tracked files: a same-size rewrite with a
# forced identical timestamp deep in a large root must still invalidate the stamp.
$largeRoot = [IO.Directory]::CreateDirectory((Join-Path $root 'ps-stamp-large')).FullName
for ($i = 0; $i -lt 600; $i++) {
    [IO.File]::WriteAllText((Join-Path $largeRoot ('unit_{0:d4}.odf' -f $i)), '[GameObjectClass] AAA')
}
$largeTarget = Join-Path $largeRoot 'unit_0599.odf'
[IO.File]::SetLastWriteTimeUtc($largeTarget, $fixedTime)
$largeStampA = Get-AssetRootStamp $largeRoot $true
[IO.File]::WriteAllText($largeTarget, '[GameObjectClass] BBB')
[IO.File]::SetLastWriteTimeUtc($largeTarget, $fixedTime)
$largeStampB = Get-AssetRootStamp $largeRoot $true
if ($largeStampA -eq $largeStampB) {
    throw 'Get-AssetRootStamp failed to invalidate on same-size + forced-timestamp-collision ODF edit in a 600-file root.'
}
$smtexPath = Join-Path $Game 'smtex.pak'
if (Test-Path -LiteralPath $smtexPath -PathType Leaf) {
    $pakRead = Read-DocpPakEntry $smtexPath 'bane2.tga' 65536
    if (-not $pakRead.Ok -or $pakRead.Bytes.Length -ne 49196) {
        throw "Read-DocpPakEntry failed to decompress real smtex.pak::bane2.tga (err=$($pakRead.Error))."
    }
}
# A stored DOCP entry can carry a zlib wrapper even when packedSize == unpackedSize.
$wrappedPak = Join-Path $root 'wrapped-stored.pak'
$wrappedPayload = [byte[]]@(
    0x78,0x9C,0x8B,0x76,0x4F,0xCC,0x4D,0xF5,0x4F,0xCA,0x4B,0x4D,0x2E,0x71,0xCE,0x49,
    0x2C,0x2E,0x8E,0xE5,0x02,0x00,0x3F,0x89,0x06,0x8A
)
$wrappedDocp = [IO.MemoryStream]::new()
$wrappedWriter = [IO.BinaryWriter]::new($wrappedDocp)
$wrappedWriter.Write([Text.Encoding]::ASCII.GetBytes('DOCP'))
$wrappedWriter.Write([uint32]2); $wrappedWriter.Write([uint32]0); $wrappedWriter.Write([uint32]0)
$wrappedWriter.Write([uint32]1); $wrappedWriter.Write([uint32]0)
for ($pad = 0; $pad -lt 8; $pad++) { $wrappedWriter.Write([byte]0) }
$wrappedWriter.Write($wrappedPayload)
$wrappedDir = [uint32]$wrappedDocp.Position
$wrappedWriter.BaseStream.Position = 20
$wrappedWriter.Write([uint32]$wrappedDir)
$wrappedWriter.BaseStream.Position = $wrappedDir
$wrappedName = [Text.Encoding]::ASCII.GetBytes('wrapped.odf')
$wrappedWriter.Write([uint32]0); $wrappedWriter.Write([byte]$wrappedName.Length); $wrappedWriter.Write($wrappedName)
$wrappedWriter.Write([uint32]32); $wrappedWriter.Write([uint32]26); $wrappedWriter.Write([uint32]26)
$wrappedWriter.Flush()
[IO.File]::WriteAllBytes($wrappedPak, $wrappedDocp.ToArray())
$wrappedWriter.Dispose(); $wrappedDocp.Dispose()
$wrappedRead = Read-DocpPakEntry $wrappedPak 'wrapped.odf' 65536
if ($wrappedRead.Ok -or $wrappedRead.Status -ne 'ENTRY_CORRUPT') {
    throw "Read-DocpPakEntry reported a zlib-wrapped, size-mismatched stored entry as readable (status=$($wrappedRead.Status))."
}
# Wave 2 & 6: Recursive Workshop dependency graph & real installed custom Workshop mods + DLL SHA-256 mismatch detection.
$wrongDll = Join-Path $root 'Strategy02.dll'
[IO.File]::WriteAllText($wrongDll, 'WRONG_HASH_DLL_BODY')
$wrongIdent = Get-DllIdentityInfo $wrongDll 'stock'
if ($wrongIdent.Status -ne 'HASH_UNVERIFIED') {
    throw "Mutated Strategy02.dll should be HASH_UNVERIFIED, got $($wrongIdent.Status)."
}
$wsRoot = [IO.Path]::GetFullPath((Join-Path $Game '../../workshop/content/624970'))
if (Test-Path -LiteralPath $wsRoot -PathType Container) {
    $vsrGraph = Get-WorkshopDependencyGraph $Game 'vsr'
    if ($vsrGraph.Roots.Count -lt 2) {
        throw 'Real VSR Workshop dependency graph did not resolve child asset dependencies.'
    }
    if (Test-Path -LiteralPath (Join-Path $wsRoot '3820486276') -PathType Container) {
        $vrvGraph = Get-WorkshopDependencyGraph $Game 'vrv'
        if ($vrvGraph.Roots.Count -lt 5) {
            throw 'Real VRV Workshop dependency graph did not resolve declared dependencies.'
        }
    }
    $customChecked = 0
    foreach ($cid in '3493433992','3728347411','2319244444') {
        if (Test-Path -LiteralPath (Join-Path $wsRoot $cid) -PathType Container) {
            $cg = Get-WorkshopDependencyGraph $Game ("custom:ws-$cid")
            if ($cg.Roots.Count -lt 2) {
                throw "Real custom Workshop mod $cid did not traverse transitive asset dependencies."
            }
            $customChecked++
        }
    }
    if ($customChecked -lt 2) {
        throw "Expected at least 2 real installed custom Workshop mods to verify recursive traversal, found $customChecked."
    }
}
$cacheRoot = Join-Path $root 'asset-cache'
$synthRoot = [IO.Directory]::CreateDirectory((Join-Path $root 'synth-assets')).FullName
$subA = [IO.Directory]::CreateDirectory((Join-Path $synthRoot 'subA')).FullName
$subB = [IO.Directory]::CreateDirectory((Join-Path $synthRoot 'subB')).FullName
[IO.File]::WriteAllText((Join-Path $subA 'ivtank_vsr.odf'), '[GameObjectClass]')
$synthMissionDir = [IO.Directory]::CreateDirectory((Join-Path $root 'synth-mission')).FullName
$synthMission = Join-Path $synthMissionDir 'dummy.bzn'
[IO.File]::WriteAllText($synthMission, '')
$firstPlan = Get-PlaytestAssetPlan $Game $synthMission '' '' $true @($synthRoot) @('ivtank_vsr.odf') $cacheRoot
if ($firstPlan.CacheMisses -lt 1 -or -not $firstPlan.ResolvedOdfs.ContainsKey('ivtank_vsr.odf')) {
    throw 'Initial asset index build did not resolve ivtank_vsr.odf.'
}
# Reuse is proven on the fixture root by object identity: the second lookup must
# return the cached index without rebuilding. A live game/native root is not part
# of this assertion because a concurrent install write there must invalidate it.
$fixtureStatsA = [pscustomobject]@{ Hits = 0; Misses = 0 }
$fixtureIdxA = Get-CachedAssetRootOdfIndex $synthRoot $cacheRoot ([ref]$fixtureStatsA) $true $false
$fixtureStatsB = [pscustomobject]@{ Hits = 0; Misses = 0 }
$fixtureIdxB = Get-CachedAssetRootOdfIndex $synthRoot $cacheRoot ([ref]$fixtureStatsB) $true $false
$fixtureSame = [object]::ReferenceEquals($fixtureIdxA, $fixtureIdxB)
if ($fixtureStatsA.Misses -ne 0 -or $fixtureStatsB.Hits -lt 1 -or $fixtureStatsB.Misses -ne 0 -or -not $fixtureSame) {
    throw "Second asset preflight call did not reuse the cached ODF index (fixture hit=$($fixtureStatsB.Hits) miss=$($fixtureStatsB.Misses) sameIndex=$fixtureSame)."
}
$secondPlan = Get-PlaytestAssetPlan $Game $synthMission '' '' $true @($synthRoot) @('ivtank_vsr.odf') $cacheRoot
if ($secondPlan.CacheHits -lt 1 -or -not $secondPlan.ResolvedOdfs.ContainsKey('ivtank_vsr.odf')) {
    throw "Second asset preflight plan did not resolve the cached ODF (hits=$($secondPlan.CacheHits) misses=$($secondPlan.CacheMisses))."
}
# Add a duplicate ODF in subB -> directory stamp changes, cache invalidates, ambiguity is reported.
$fixtureStampBefore = Get-AssetRootStamp $synthRoot $true
[IO.File]::WriteAllText((Join-Path $subB 'ivtank_vsr.odf'), '[GameObjectClass]')
if ((Get-AssetRootStamp $synthRoot $true) -eq $fixtureStampBefore) {
    throw 'Adding the duplicate ODF did not change the fixture root stamp.'
}
$invalidatedStats = [pscustomobject]@{ Hits = 0; Misses = 0 }
$null = Get-CachedAssetRootOdfIndex $synthRoot $cacheRoot ([ref]$invalidatedStats) $true $false
if ($invalidatedStats.Misses -lt 1) {
    throw "Cache did not invalidate after the fixture root changed (hit=$($invalidatedStats.Hits) miss=$($invalidatedStats.Misses))."
}
$ambigPlan = Get-PlaytestAssetPlan $Game $synthMission '' '' $true @($synthRoot) @('ivtank_vsr.odf') $cacheRoot
if ($ambigPlan.AmbiguousOdfs.Count -ne 1) {
    throw "Ambiguous ODF detection failed after adding duplicate ODF (found $($ambigPlan.AmbiguousOdfs.Count))."
}
# Packed DOCP v2 .pak resolution without a loose ODF file on disk.
$pakRoot = [IO.Directory]::CreateDirectory((Join-Path $root 'pak-assets')).FullName
$pakPath = Join-Path $pakRoot 'custom.pak'
$entryName = [Text.Encoding]::ASCII.GetBytes('packed_unit.odf')
$ms = [IO.MemoryStream]::new()
$bw = [IO.BinaryWriter]::new($ms)
$bw.Write([Text.Encoding]::ASCII.GetBytes('DOCP'))
$bw.Write([uint32]2); $bw.Write([uint32]0); $bw.Write([uint32]0)
$bw.Write([uint32]1); $bw.Write([uint32]32); $bw.Write([uint32]0); $bw.Write([uint32]0)
$bw.Write([uint32]1); $bw.Write([byte]$entryName.Length); $bw.Write($entryName)
$bw.Write([uint32]0); $bw.Write([uint32]0); $bw.Write([uint32]0)
$bw.Flush()
[IO.File]::WriteAllBytes($pakPath, $ms.ToArray())
$bw.Dispose(); $ms.Dispose()
$pakPlan = Get-PlaytestAssetPlan $Game $synthMission '' '' $true @($pakRoot) @('packed_unit.odf') $cacheRoot
if ($pakPlan.ResolvedOdfs['packed_unit.odf'] -ne "${pakPath}::packed_unit.odf") {
    throw 'Packed DOCP .pak ODF resource was not resolved without a false refusal.'
}
# Stale-PCK/helper refusal check: when -Godot is omitted or points to BZ_MAP_MAG.exe with a mismatched manifest (source, pck, exe, or helpersDigest), Start-Playtest refuses stale packaged code.
$manifestFile = Join-Path $repo 'BZ_MAP_MAG.manifest.json'
$hadManifest = Test-Path -LiteralPath $manifestFile -PathType Leaf
$savedManifestBytes = if ($hadManifest) { [IO.File]::ReadAllBytes($manifestFile) } else { $null }
if ((Test-Path -LiteralPath (Join-Path $repo 'BZ_MAP_MAG.exe') -PathType Leaf) -and (Test-Path -LiteralPath (Join-Path $repo 'BZ_MAP_MAG.pck') -PathType Leaf)) {
    try {
        [IO.File]::WriteAllText($manifestFile, '{"schema":"bzmag.build-manifest/3","sourceDigest":"stale000","pckSha256":"stale000","helpersDigest":"stale000"}', [Text.Encoding]::UTF8)
        Expect-Refusal 'Stale or unverified packaged validator' {
            & $launcher -Game $Game -VrvSource $VrvSource -Mission $source -ValidateOnly
        }
        $liveAppDig = Get-BzmagAppSourceDigest (Join-Path $repo 'app')
        $livePckDig = if (Get-Command Get-FileHash -ErrorAction SilentlyContinue) { (Get-FileHash -LiteralPath (Join-Path $repo 'BZ_MAP_MAG.pck') -Algorithm SHA256).Hash.ToLowerInvariant() } else { (Get-BzmagSha256 (Join-Path $repo 'BZ_MAP_MAG.pck')) }
        $liveExeDig = if (Get-Command Get-FileHash -ErrorAction SilentlyContinue) { (Get-FileHash -LiteralPath (Join-Path $repo 'BZ_MAP_MAG.exe') -Algorithm SHA256).Hash.ToLowerInvariant() } else { (Get-BzmagSha256 (Join-Path $repo 'BZ_MAP_MAG.exe')) }
        [IO.File]::WriteAllText($manifestFile, "{`"schema`":`"bzmag.build-manifest/3`",`"sourceDigest`":`"$liveAppDig`",`"pckSha256`":`"$livePckDig`",`"exeSha256`":`"$liveExeDig`",`"helpersDigest`":`"tamperedhelperdigest`"}", [Text.Encoding]::UTF8)
        Expect-Refusal 'Stale or unverified packaged validator' {
            & $launcher -Game $Game -VrvSource $VrvSource -Mission $source -ValidateOnly
        }
    } finally {
        if ($hadManifest) {
            [IO.File]::WriteAllBytes($manifestFile, $savedManifestBytes)
        } else {
            Remove-Item -LiteralPath $manifestFile -Force -ErrorAction SilentlyContinue
        }
    }
}

$nativeBytes = [IO.File]::ReadAllBytes($flat)
[IO.File]::WriteAllBytes($flat, [byte[]]($nativeBytes[0..20]))
Expect-Refusal 'BZN header is malformed' { & $launcher @common -Mission $flat -ValidateOnly }
[IO.File]::WriteAllBytes($flat, [byte[]]($nativeBytes[0..127]))
Expect-Refusal 'do not match the verified layout' { & $launcher @common -Mission $flat -ValidateOnly }
[IO.File]::WriteAllBytes($flat, $nativeBytes)
$flatTer = [IO.Path]::ChangeExtension($flat, 'ter')
[IO.File]::WriteAllBytes($flatTer, [byte[]]::new(0))
Expect-Refusal 'TER' { & $launcher @common -Mission $flat -ValidateOnly }
Copy-Item -LiteralPath $template -Destination $flatTer -Force
Expect-Refusal 'needs the verified VRV conversion adapter' { & $launcher -Game $Game -Godot $Godot -Mission $source -ValidateOnly -ValidatorService $serviceDir }
Expect-Refusal 'converter is missing' { & $launcher -Game $Game -Godot $Godot -VrvSource $root -Mission $source -ValidateOnly -ValidatorService $serviceDir }
Expect-Refusal 'requires a confirmed native' { & $launcher @common -Mission $source -KeepBznLayout -ValidateOnly }

$custom = 'Audit00000.dll'
[IO.File]::WriteAllBytes($mission, $encoding.GetBytes($original.Replace('strategy02.dll', $custom)))
Expect-Refusal "Missing mission DLL $custom" { & $launcher @common -Mission $mission -AssetProfile $profile -ValidateOnly }
Copy-Item -LiteralPath $stock.MissionDll -Destination (Join-Path $assetRoot $custom)
$linked = & $launcher @common -Mission $mission -AssetProfile $profile -ValidateOnly
if ($linked.MissionDll -ne (Join-Path $assetRoot $custom) -or $linked.LinkedFolders[0] -ne $assetRoot) {
    throw 'The relative asset profile did not resolve the custom DLL.'
}

[IO.File]::WriteAllBytes($mission, $encoding.GetBytes($original.Replace('strategy02.dll', 'LuaMission.dll')))
Expect-Refusal 'Missing Lua mission script braveliltoaster.lua' { & $launcher @common -Mission $mission -AssetProfile $profile -ValidateOnly }
$skipped = & $launcher @common -Mission $mission -AssetProfile $profile -WithoutMissionScript -ValidateOnly
if ($skipped.ScriptCheck -ne 'disabled' -or $skipped.LuaScript) { throw 'Explicit no-script mode checked a Lua dependency.' }
[IO.File]::WriteAllText((Join-Path $assetRoot 'braveliltoaster.lua'), '-- Test-only Lua resource; this test never launches the game.')
$lua = & $launcher @common -Mission $mission -AssetProfile $profile -ValidateOnly
if ($lua.LuaScript -ne (Join-Path $assetRoot 'braveliltoaster.lua')) { throw 'The linked Lua script did not resolve.' }

$run = [IO.Directory]::CreateDirectory((Join-Path $root ('BZMAG-' + [guid]::NewGuid().ToString('N')))).FullName
$prepared = [IO.Directory]::CreateDirectory((Join-Path $run 'game/snapshot')).FullName
foreach ($item in Get-ChildItem -LiteralPath $map -File) { Copy-Item -LiteralPath $item.FullName -Destination $prepared }
$result = Join-Path $run 'launch.json'
$preparedMission = Join-Path $prepared 'braveliltoaster.bzn'
Expect-Refusal 'Missing Lua mission script' { & $launcher @common -Mission $preparedMission -PreparedRun $run -WaitForGame -ResultFile $result }
if ([IO.Directory]::Exists((Join-Path $run 'game')) -or (Get-Content -LiteralPath $result -Raw | ConvertFrom-Json).error -notlike 'Missing Lua mission script*') {
    throw 'The editor launch path failed to return a dependency error and clear its private snapshot.'
}

# A non-ValidateOnly launch must be refused when the compatibility contract is
# not READY, even when the embedded DLL identity verifies exactly.
$unverifiedMission = Join-Path $root 'plgr-stock/plgr.bzn'
if (Test-Path -LiteralPath $unverifiedMission -PathType Leaf) {
    Expect-Refusal 'compatibility validation [MISSION_UNVERIFIED' {
        & $launcher @common -Mission $unverifiedMission -ModProfile stock -MissionProfile custom-dll
    }
}
# Exercise the real preparation path and stop at the process boundary.
function Get-Process {
    [CmdletBinding()]
    param([string] $Name)
    if ($Name -eq 'steam') { [pscustomobject]@{ Name = 'test-steam' } }
}
function Start-Process {
    [CmdletBinding()]
    param([string] $FilePath, [string] $WorkingDirectory, [string] $ArgumentList, [string] $WindowStyle, [switch] $PassThru)
    if ((Split-Path -Leaf $FilePath) -ne 'battlezone2.exe') {
        Microsoft.PowerShell.Management\Start-Process @PSBoundParameters
        return
    }
    $config = [IO.File]::ReadAllText((Join-Path $WorkingDirectory 'bzmag.cfg'))
    if ($config.IndexOf('AppendToMyDocs("BZMAG_Playtest");') -lt 0 -or
        $config -match 'AppendToMyDocs\("BZMAG-[0-9a-f]{32}"\)') {
        throw 'bzmag.cfg must reuse the single constant BZMAG_Playtest profile and never mint per-run BZMAG-<guid> My Documents folders.'
    }
    if ($config.IndexOf('@rootdir\snapshot') -lt 0 -or $config.IndexOf('@rootdir\linkedassets\assets-0') -le $config.IndexOf('@rootdir\snapshot') -or
        -not (Test-Path -LiteralPath (Join-Path $WorkingDirectory 'Missions/LuaMission.dll')) -or
        -not (Test-Path -LiteralPath (Join-Path $WorkingDirectory 'snapshot/braveliltoaster.lua')) -or
        $ArgumentList -notmatch 'braveliltoaster\.bzn') {
        throw 'The launch did not stage the linked Lua mission and ordered resource streams.'
    }
    $process = [pscustomobject]@{ Id = 123; HasExited = $true; ExitCode = 0 }
    $process | Add-Member -MemberType ScriptMethod -Name WaitForExit -Value {}
    $process
}

Copy-Item -LiteralPath $lua.MissionDll -Destination (Join-Path $assetRoot 'LuaMission.dll')
$prepared = [IO.Directory]::CreateDirectory((Join-Path $run 'game/snapshot')).FullName
foreach ($item in Get-ChildItem -LiteralPath $map -File) { Copy-Item -LiteralPath $item.FullName -Destination $prepared }
$launch = & $launcher @common -Mission (Join-Path $prepared 'braveliltoaster.bzn') -PreparedRun $run -WaitForGame -AssetProfile $profile -ResultFile $result
if ($launch.ProcessId -ne 123 -or (Get-Content -LiteralPath $result -Raw | ConvertFrom-Json).ExitCode -ne 0 -or
    [IO.Directory]::Exists((Join-Path $run 'game')) -or -not (Test-Path -LiteralPath (Join-Path $assetRoot 'braveliltoaster.lua'))) {
    throw 'The prepared launch did not complete cleanly or touched its linked assets.'
}
if ((Split-Path -Leaf $launch.Profile) -ne 'BZMAG_Playtest' -or $launch.Profile -match 'BZMAG-[0-9a-f]{32}') {
    throw "Playtest profile must be constant BZMAG_Playtest, got: $($launch.Profile)"
}

# Verify non-PreparedRun -WaitForGame sweeps ONLY verified owned dead build/BZMAG-<guid>
# leftovers, strictly preserves unmarked/unknown-file folders, removes its own owned
# build/BZMAG-<guid> dir on exit, and reuses the exact same BZMAG_Playtest profile.
. (Join-Path $PSScriptRoot 'Run-Ownership.ps1')
$staleOwnedId = 'BZMAG-' + [guid]::NewGuid().ToString('N')
$staleOwnedRun = [IO.Directory]::CreateDirectory((Join-Path $parent $staleOwnedId)).FullName
$staleRec = New-BzmagRunRecord $repo $staleOwnedRun $null
$staleRec.process_id = 999998
Complete-BzmagRunRecord $staleRec '' $true
[IO.File]::WriteAllText((Join-Path $staleOwnedRun 'playtest.json'), '{}')

$staleUnmarkedId = 'BZMAG-' + [guid]::NewGuid().ToString('N')
$staleUnmarkedRun = [IO.Directory]::CreateDirectory((Join-Path $parent $staleUnmarkedId)).FullName
[IO.File]::WriteAllText((Join-Path $staleUnmarkedRun 'user_note.txt'), 'preserve-me')

try {
    $cliLaunch = & $launcher @common -Mission $mission -WaitForGame -AssetProfile $profile
    if ($cliLaunch.Profile -ne $launch.Profile) {
        throw "Repeated Playtest runs must reuse the same BZMAG_Playtest profile ($($launch.Profile) vs $($cliLaunch.Profile))."
    }
    if (Test-Path -LiteralPath $staleOwnedRun) {
        throw 'Start-Playtest did not sweep a verified owned completed build/BZMAG-<guid> run.'
    }
    if (-not (Test-Path -LiteralPath (Join-Path $staleUnmarkedRun 'user_note.txt') -PathType Leaf)) {
        throw 'Start-Playtest deleted an unmarked build/BZMAG-<guid> folder containing unknown user data.'
    }
    if (Test-Path -LiteralPath $cliLaunch.Run) {
        throw 'Start-Playtest -WaitForGame left its owned build/BZMAG-<guid> directory behind after exit.'
    }
} finally {
    if (Test-Path -LiteralPath $staleUnmarkedRun) {
        Remove-Item -LiteralPath $staleUnmarkedRun -Recurse -Force -ErrorAction SilentlyContinue
    }
}
} finally {
    # Stop only the service process this stage started, by PID. A successful
    # run removes its request directory; a failed run leaves the log for
    # diagnosis.
    try { [IO.File]::WriteAllText($serviceStop, 'stop', [Text.Encoding]::UTF8) } catch {}
    $serviceStopped = $false
    try { $serviceStopped = $serviceProcess.WaitForExit(60000) } catch { $serviceStopped = $false }
    if (-not $serviceStopped) {
        try { Microsoft.PowerShell.Management\Stop-Process -Id $serviceProcess.Id -Force -ErrorAction Stop } catch {}
        try { $null = $serviceProcess.WaitForExit(10000) } catch {}
    }
    try { $serviceProcess.Dispose() } catch {}
    if (Test-Path -LiteralPath $serviceReady -PathType Leaf) {
        try { Remove-Item -LiteralPath $serviceDir -Recurse -Force -ErrorAction Stop } catch {}
    }
}
"PASS: BZN admission, adapter requirements, linked DLL/Lua, constant BZMAG_Playtest profile, ownership-safe run cleanup, and prepared launch through the process boundary ($root)"
