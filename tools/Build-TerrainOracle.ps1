[CmdletBinding()]
param(
    [Parameter(Mandatory)] [string] $VrvSource,
    [string] $Compiler = 'g++'
)

# build/terrain_oracle.exe is a protected local tool: several oracles decode a
# TER with it as an independent reference. It is not committed (build/ is
# generated), so this script is the reproducible restore path whenever the
# workspace copy is missing. The source is tools/terrain_oracle.cpp and it
# compiles against the VRV checkout's shared terrain reader.
$ErrorActionPreference = 'Stop'
$repo = Split-Path -Parent $PSScriptRoot
$shared = Join-Path (Resolve-Path -LiteralPath $VrvSource).Path 'src/shared'
if (-not (Test-Path -LiteralPath (Join-Path $shared 'TerrainFile.h') -PathType Leaf)) { throw 'The VRV checkout lacks the shared terrain reader.' }
$build = (New-Item -ItemType Directory -Path (Join-Path $repo 'build') -Force).FullName
$result = Join-Path $build 'terrain_oracle.exe'
# No -municode: the oracle defines a narrow main(), unlike the mesh adapter.
& $Compiler -std=c++17 -O2 -static -I $shared (Join-Path $PSScriptRoot 'terrain_oracle.cpp') -o $result
if ($LASTEXITCODE) { throw 'Could not compile the reference TER decoder.' }
$result
