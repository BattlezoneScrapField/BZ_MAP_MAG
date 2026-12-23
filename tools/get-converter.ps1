# Puts the map converter into app\bin. It goes into the exe and turns maps of newer versions
# of the game into ones that 2.0.185 reads.
# For a newer converter change the version and the SHA-256 of its exe.
$version = '1.0.0'
$checksum = 'e2d06385a79eb37cfebe7202b904e85fa2cca3d688a0649d5202d91364552458'
$ErrorActionPreference = 'Stop'
$name = 'BZN_Map_Compatibility_Converter.exe'
$file = Join-Path (Split-Path $PSScriptRoot) "app\bin\$name"
# Only .NET: the cmdlets for this are missing when PowerShell 7 has started Windows PowerShell.
function Test-Converter {
    if (![IO.File]::Exists($file)) { return $false }
    $hash = [Security.Cryptography.SHA256]::Create().ComputeHash([IO.File]::ReadAllBytes($file))
    [BitConverter]::ToString($hash).Replace('-', '') -eq $checksum
}
if (Test-Converter) { exit 0 }
[IO.Directory]::CreateDirectory((Split-Path $file)) | Out-Null
[Net.ServicePointManager]::SecurityProtocol = 'Tls12'
(New-Object Net.WebClient).DownloadFile("https://github.com/vacterro/bz-map-converter/releases/download/v$version/$name", $file)
if (!(Test-Converter)) {
    [IO.File]::Delete($file)
    Write-Host "The converter $version has another checksum than expected."
    exit 1
}
Write-Host "Fetched the converter $version"
