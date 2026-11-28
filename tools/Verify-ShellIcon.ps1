#Requires -Version 5.1
<#
.SYNOPSIS
    Verify the real Windows shell icon of a packaged executable.

.DESCRIPTION
    Verify-ExeIcon.py proves the PE RT_GROUP_ICON/RT_ICON bytes match the source
    .ico. That is not yet what Explorer, the taskbar, Alt+Tab or the Start menu
    draw: the shell picks a size, may scale a frame, and renders through its own
    handler. This probe asks the shell itself (SHGetFileInfo + SHGFI_ICON) for
    the large and small icon of the packaged EXE and for the same variants of
    the source .ico file, then compares the two bitmaps pixel by pixel. Both
    sides travel the same shell path, so a byte-identical packed icon must
    render byte-identically.

    Read-only: it never edits the executable or the icon. PNG witnesses of both
    sides are written to the evidence folder.

.PARAMETER Exe
    Packaged executable; defaults to <repo>/BZ_MAP_MAG.exe.

.PARAMETER Icon
    Source icon; defaults to <repo>/app/assets/icon.ico.

.PARAMETER EvidenceDir
    Folder for the PNG witnesses. Defaults to a temp folder.

.PARAMETER Tolerance
    Allowed fraction of differing pixels (default 0 = the shell must render both
    identically). Raise only for a documented DPI/monitor reason.

.EXAMPLE
    powershell -NoProfile -ExecutionPolicy Bypass -File tools/Verify-ShellIcon.ps1
#>
[CmdletBinding()]
param(
    [string] $Exe = '',
    [string] $Icon = '',
    [string] $EvidenceDir = '',
    [ValidateRange(0.0, 1.0)] [double] $Tolerance = 0.0
)

$ErrorActionPreference = 'Stop'

if ([string]::IsNullOrWhiteSpace($Exe)) { $Exe = Join-Path (Split-Path -Parent $PSScriptRoot) 'BZ_MAP_MAG.exe' }
if ([string]::IsNullOrWhiteSpace($Icon)) { $Icon = Join-Path (Split-Path -Parent $PSScriptRoot) 'app/assets/icon.ico' }
if ([string]::IsNullOrWhiteSpace($EvidenceDir)) {
    $EvidenceDir = Join-Path ([IO.Path]::GetTempPath()) ('bzmag-shell-icon-' + [guid]::NewGuid().ToString('N'))
}
if (-not (Test-Path -LiteralPath $Exe -PathType Leaf)) { throw "Executable not found: $Exe" }
if (-not (Test-Path -LiteralPath $Icon -PathType Leaf)) { throw "Icon not found: $Icon" }
# SHGetFileInfo needs a native absolute path; forward slashes and relative paths
# silently return no icon on some shells/drives.
$Exe = (Resolve-Path -LiteralPath $Exe).Path -replace '/', '\'
$Icon = (Resolve-Path -LiteralPath $Icon).Path -replace '/', '\'
$null = New-Item -ItemType Directory -Path $EvidenceDir -Force

Add-Type -AssemblyName System.Drawing
Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;

public static class BzmagShellIcon {
    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
    public struct SHFILEINFO {
        public IntPtr hIcon;
        public int iIcon;
        public uint dwAttributes;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 260)] public string szDisplayName;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 80)] public string szTypeName;
    }

    [DllImport("shell32.dll", CharSet = CharSet.Unicode)]
    public static extern IntPtr SHGetFileInfo(string pszPath, uint dwFileAttributes,
        ref SHFILEINFO psfi, uint cbFileInfo, uint uFlags);

    [DllImport("user32.dll")]
    public static extern bool DestroyIcon(IntPtr hIcon);
}
'@

$SHGFI_ICON = 0x00000100
$SHGFI_LARGEICON = 0x00000000
$SHGFI_SMALLICON = 0x00000001

function Get-ShellIconBitmap([string] $Path, [uint32] $Flags) {
    $info = New-Object BzmagShellIcon+SHFILEINFO
    $ret = [BzmagShellIcon]::SHGetFileInfo($Path, 0, [ref]$info,
        [uint32][System.Runtime.InteropServices.Marshal]::SizeOf($info), [uint32]($SHGFI_ICON -bor $Flags))
    if ($ret -eq [IntPtr]::Zero -or $info.hIcon -eq [IntPtr]::Zero) {
        throw "SHGetFileInfo returned no icon for '$Path' (flags $Flags)."
    }
    try {
        $icon = [System.Drawing.Icon]::FromHandle($info.hIcon)
        return $icon.ToBitmap()
    } finally {
        $null = [BzmagShellIcon]::DestroyIcon($info.hIcon)
    }
}

$failures = 0
$rows = @()
foreach ($variant in @(
    @{ Name = 'large'; Flags = [uint32]$SHGFI_LARGEICON },
    @{ Name = 'small'; Flags = [uint32]$SHGFI_SMALLICON })) {
    $exeBitmap = Get-ShellIconBitmap $Exe $variant.Flags
    $icoBitmap = Get-ShellIconBitmap $Icon $variant.Flags
    try {
        $exePng = Join-Path $EvidenceDir ('shell-icon-exe-' + $variant.Name + '.png')
        $icoPng = Join-Path $EvidenceDir ('shell-icon-source-' + $variant.Name + '.png')
        $exeBitmap.Save($exePng, [System.Drawing.Imaging.ImageFormat]::Png)
        $icoBitmap.Save($icoPng, [System.Drawing.Imaging.ImageFormat]::Png)

        if ($exeBitmap.Width -ne $icoBitmap.Width -or $exeBitmap.Height -ne $icoBitmap.Height) {
            $failures += 1
            $rows += [pscustomobject]@{
                variant = $variant.Name
                size = "$($exeBitmap.Width)x$($exeBitmap.Height) vs $($icoBitmap.Width)x$($icoBitmap.Height)"
                differing = 'size-mismatch'; ratio = 1.0; verdict = 'FAIL'
                exePng = $exePng; icoPng = $icoPng
                exeSha = (Get-FileHash -LiteralPath $exePng -Algorithm SHA256).Hash.ToLowerInvariant()
            }
            continue
        }

        $differing = 0
        for ($y = 0; $y -lt $exeBitmap.Height; $y++) {
            for ($x = 0; $x -lt $exeBitmap.Width; $x++) {
                $a = $exeBitmap.GetPixel($x, $y)
                $b = $icoBitmap.GetPixel($x, $y)
                if ($a.A -ne $b.A -or $a.R -ne $b.R -or $a.G -ne $b.G -or $a.B -ne $b.B) {
                    $differing += 1
                }
            }
        }
        $total = $exeBitmap.Width * $exeBitmap.Height
        $ratio = [double]$differing / [double]$total
        $ok = $ratio -le $Tolerance
        if (-not $ok) { $failures += 1 }
        $rows += [pscustomobject]@{
            variant = $variant.Name
            size = "$($exeBitmap.Width)x$($exeBitmap.Height)"
            differing = $differing
            ratio = $ratio
            verdict = $(if ($ok) { 'PASS' } else { 'FAIL' })
            exePng = $exePng
            icoPng = $icoPng
            exeSha = (Get-FileHash -LiteralPath $exePng -Algorithm SHA256).Hash.ToLowerInvariant()
        }
    } finally {
        $exeBitmap.Dispose()
        $icoBitmap.Dispose()
    }
}

Write-Output ("exe={0}" -f $Exe)
Write-Output ("icon={0}" -f $Icon)
foreach ($row in $rows) {
    Write-Output ("{0,-5} size={1,-9} differing={2,-6} ({3,7:P2}) verdict={4} exePng={5} sha256={6}" -f
        $row.variant, $row.size, $row.differing, $row.ratio, $row.verdict, $row.exePng, $row.exeSha)
}
Write-Output ("SHELL ICON: {0}" -f $(if ($failures -eq 0) { 'PASS' } else { "FAIL ($failures variant(s))" }))
if ($failures -gt 0) { exit 1 }
exit 0
