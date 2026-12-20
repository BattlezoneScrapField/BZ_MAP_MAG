[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'
$repo = Split-Path -Parent $PSScriptRoot
$playtestAssets = Join-Path $PSScriptRoot 'Playtest-Assets.ps1'
$storeTool = Join-Path $PSScriptRoot 'RecoveryStore.ps1'
$scratch = Join-Path ([IO.Path]::GetTempPath()) ('bzmag-locks-' + [guid]::NewGuid().ToString('N'))
$null = [IO.Directory]::CreateDirectory($scratch)
$failures = 0
function Check([bool] $Condition, [string] $Label) {
    if ($Condition) { Write-Output "PASS $Label" }
    else { $script:failures++; Write-Output "FAIL $Label" }
}
function New-DocpPak([string] $Path, [string] $EntryName, [byte[]] $Payload) {
    $nameBytes = [Text.Encoding]::ASCII.GetBytes($EntryName)
    $dirOffset = 32
    $entrySize = 5 + $nameBytes.Length + 12
    $dataOffset = $dirOffset + $entrySize
    $ms = [IO.MemoryStream]::new()
    $w = [IO.BinaryWriter]::new($ms)
    try {
        $w.Write([Text.Encoding]::ASCII.GetBytes('DOCP'))
        $w.Write([uint32]2)
        $w.Write([uint32]0)
        $w.Write([uint32]0)
        $w.Write([uint32]1)
        $w.Write([uint32]$dirOffset)
        $w.Write([byte[]]::new([int]($dirOffset - $ms.Length)))
        $w.Write([uint32]1)
        $w.Write([byte]$nameBytes.Length)
        $w.Write($nameBytes)
        $w.Write([uint32]$dataOffset)
        $w.Write([uint32]$Payload.Length)
        $w.Write([uint32]1000)
        $w.Write($Payload)
        $w.Flush()
        $pakBytes = $ms.ToArray()
    } finally {
        $w.Dispose(); $ms.Dispose()
    }
    [IO.File]::WriteAllBytes($Path, $pakBytes)
}

try {
    . $playtestAssets

    # 1. One-byte compressed DOCP entry: malformed, must return ENTRY_CORRUPT,
    # never throw an IndexOutOfRangeException.
    $shortPak = Join-Path $scratch 'short.pak'
    New-DocpPak $shortPak 'unit.odf' ([byte[]]@(0x78))
    $shortResult = $null
    $shortThrew = $false
    try { $shortResult = Read-DocpPakEntry $shortPak 'unit.odf' 4096 } catch { $shortThrew = $true }
    Check ((-not $shortThrew) -and ($null -ne $shortResult) -and (-not $shortResult.Ok) -and $shortResult.Status -eq 'ENTRY_CORRUPT') 'one-byte compressed DOCP entry is refused as corrupt without throwing'

    # 2. Deflate bomb: declare 1000 unpacked bytes, expand 1 MiB. The bounded
    # reader must stop once the declared size is exceeded.
    $stream = [IO.MemoryStream]::new()
    $deflate = [IO.Compression.DeflateStream]::new($stream, [IO.Compression.CompressionLevel]::Optimal, $true)
    $zeros = [byte[]]::new(1024 * 1024)
    $deflate.Write($zeros, 0, $zeros.Length)
    $deflate.Dispose()
    $rawDeflate = $stream.ToArray()
    $stream.Dispose()
    $bombPayload = [byte[]]@(0x78, 0x9C) + $rawDeflate
    $bombPak = Join-Path $scratch 'bomb.pak'
    New-DocpPak $bombPak 'bomb.odf' $bombPayload
    $bomb = Read-DocpPakEntry $bombPak 'bomb.odf' 4096
    Check ((-not $bomb.Ok) -and $bomb.Status -eq 'ENTRY_CORRUPT' -and ([string]$bomb.Error).Contains('exceeds declared')) 'DOCP deflate bomb is stopped at the declared output bound'

    # 3. RecoveryStore Export must validate manifest artifactName before using
    # it as a destination path; a tampered manifest cannot write outside stage.
    $store = Join-Path $scratch 'store'
    foreach ($sub in @('objects', 'blobs', 'snapshots', 'retained', 'staging')) {
        $null = [IO.Directory]::CreateDirectory((Join-Path $store $sub))
    }
    $artifactBytes = [Text.Encoding]::UTF8.GetBytes('{"recovery":false}')
    $sha = [Security.Cryptography.SHA256]::Create()
    try { $shaHex = ([BitConverter]::ToString($sha.ComputeHash($artifactBytes))).Replace('-', '').ToLowerInvariant() } finally { $sha.Dispose() }
    $shard = Join-Path $store ('objects/' + $shaHex.Substring(0, 2))
    $null = [IO.Directory]::CreateDirectory($shard)
    [IO.File]::WriteAllBytes((Join-Path $shard $shaHex), $artifactBytes)
    $manifest = [ordered]@{
        schema = 'bzmag.recovery-store-snapshot/1'
        artifactSha = $shaHex
        artifactName = '..\outside.bzmag'
        source = 'tampered'
        classification = 'COMPLETE_INDEPENDENT'
        storage = 'embedded'
        blobDir = ''
        members = [pscustomobject]@{}
        dependencies = @()
    }
    [IO.File]::WriteAllText((Join-Path $store ('snapshots/' + $shaHex + '.json')), ($manifest | ConvertTo-Json -Depth 8), [Text.Encoding]::UTF8)
    $dest = Join-Path $scratch 'export-dest'
    $prevPreference = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try {
        $output = & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $storeTool -Action Export -Store $store -Artifact $shaHex -Destination $dest 2>&1
        $exitCode = $LASTEXITCODE
    } finally {
        $ErrorActionPreference = $prevPreference
    }
    $escapedFile = Join-Path $dest 'outside.bzmag'
    Check (($exitCode -ne 0) -and (-not (Test-Path -LiteralPath $escapedFile))) 'RecoveryStore Export refuses a path-traversal artifactName before writing outside stage'
    Check (-not (Test-Path -LiteralPath (Join-Path $scratch 'outside.bzmag'))) 'RecoveryStore Export leaves no escaped file above the destination'

    # 4. RecoveryStore Retain must validate the manifest digest before using it
    # as the retained-marker path; a tampered manifest cannot escape `retained/`.
    $retainManifest = [ordered]@{
        schema = 'bzmag.recovery-store-snapshot/1'
        artifactSha = '..\..\escaped-retain'
        artifactName = 'valid.bzmag'
        source = 'tampered-retain'
        classification = 'COMPLETE_INDEPENDENT'
        storage = 'embedded'
        blobDir = ''
        members = [pscustomobject]@{}
        dependencies = @()
    }
    [IO.File]::WriteAllText((Join-Path $store 'snapshots/tamper-retain.json'), ($retainManifest | ConvertTo-Json -Depth 8), [Text.Encoding]::UTF8)
    $rev = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try {
        $retainOutput = & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $storeTool -Action Retain -Store $store -Artifact '..\..\escaped-retain' 2>&1
        $retainExit = $LASTEXITCODE
    } finally {
        $ErrorActionPreference = $rev
    }
    Check (($retainExit -ne 0) -and (-not (Test-Path -LiteralPath (Join-Path $scratch 'escaped-retain'))) -and (-not (Test-Path -LiteralPath (Join-Path $store 'escaped-retain')))) 'RecoveryStore Retain refuses a path-traversal manifest digest before writing a marker'
} finally {
    if (Test-Path -LiteralPath $scratch) { Remove-Item -LiteralPath $scratch -Recurse -Force -ErrorAction SilentlyContinue }
}

Write-Output "FAILURES: $failures"
if ($failures -ne 0) { exit 1 }
exit 0
