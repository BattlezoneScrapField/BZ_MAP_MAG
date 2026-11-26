[CmdletBinding(SupportsShouldProcess)]
param(
    [switch] $Apply,
    [string] $DocumentsRoot
)

# Safely removes legacy per-run BZMAG-<32hex> profile folders under
# "My Documents\My Games\Battlezone Combat Commander\".
#
# Dry run by default; pass -Apply to delete matching folders.
# Never deletes:
#   - BZMAG_Playtest (the single reusable Playtest profile)
#   - VRV, pilots, saved, EditorSaves, Battlezone*.log, or any other folder
#   - Reparse points / junctions / symlinks

$ErrorActionPreference = 'Stop'

$usingDefaultDocs = [string]::IsNullOrWhiteSpace($DocumentsRoot)
$targetRoot = if ($usingDefaultDocs) {
    Join-Path ([Environment]::GetFolderPath('MyDocuments')) 'My Games/Battlezone Combat Commander'
} else {
    $DocumentsRoot
}

if (-not (Test-Path -LiteralPath $targetRoot -PathType Container)) {
    return
}
$rootItem = Get-Item -LiteralPath $targetRoot -Force
if ($rootItem.Attributes -band [IO.FileAttributes]::ReparsePoint) {
    throw "Refusing to scan reparse point: $($rootItem.FullName)"
}
if ($usingDefaultDocs -and $Apply -and (Get-Process battlezone2 -ErrorAction SilentlyContinue)) {
    throw 'Close Battlezone before cleaning legacy Playtest profile folders.'
}

$legacy = @(Get-ChildItem -LiteralPath $rootItem.FullName -Directory -Force |
    Where-Object {
        -not ($_.Attributes -band [IO.FileAttributes]::ReparsePoint) -and
        $_.Name -match '^BZMAG-[0-9a-f]{32}$'
    } | Sort-Object Name)

$knownConfigExtensions = @('.cfg', '.ini', '.log')
$knownConfigFiles = @('localizationitems.txt', 'userprefs')
$knownEmptyDirs = @('pilots', 'saved', 'editorsaves', 'cache', 'logs', 'data', 'gamestats', 'screenshots')
$knownNestedEmptyDirs = @('data/bindata')
$userDataExtensions = @('.sav', '.plt', '.bzn', '.ter', '.trn', '.wat', '.sky', '.odf', '.lua', '.inf', '.png', '.jpg', '.bmp', '.tga')

$removedCount = 0
$removedBytes = 0L

foreach ($folder in $legacy) {
    $checked = Get-Item -LiteralPath $folder.FullName -Force
    if ($checked.Parent.FullName -ne $rootItem.FullName -or ($checked.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
        throw "Could not verify legacy profile folder $($folder.FullName)."
    }
    $stack = [System.Collections.Generic.Stack[string]]::new()
    $stack.Push($checked.FullName)
    $hasLink = $false
    $bytes = 0L
    $fileCount = 0
    $saveFiles = [System.Collections.Generic.List[string]]::new()
    $unexpectedFiles = [System.Collections.Generic.List[string]]::new()
    while ($stack.Count -gt 0) {
        $cur = $stack.Pop()
        foreach ($entry in Get-ChildItem -LiteralPath $cur -Force -ErrorAction SilentlyContinue) {
            if ($entry.Attributes -band [IO.FileAttributes]::ReparsePoint) {
                $hasLink = $true
                break
            }
            $rel = $entry.FullName.Substring($checked.FullName.Length).TrimStart('\', '/')
            $relNorm = $rel.Replace('\', '/').ToLowerInvariant()
            if ($entry.PSIsContainer) {
                if (-not ($relNorm -in $knownEmptyDirs) -and -not ($relNorm -in $knownNestedEmptyDirs)) {
                    $unexpectedFiles.Add($rel + '/')
                }
                $stack.Push($entry.FullName)
            } else {
                $fileCount++
                $bytes += [long]$entry.Length
                $ext = $entry.Extension.ToLowerInvariant()
                $inUserDir = $relNorm.StartsWith('saved/') -or $relNorm.StartsWith('editorsaves/') -or $relNorm.StartsWith('pilots/') -or $relNorm.StartsWith('screenshots/')
                if ($inUserDir -or ($ext -in $userDataExtensions)) {
                    $saveFiles.Add($rel)
                } elseif (-not ($ext -in $knownConfigExtensions) -and -not ($relNorm -in $knownConfigFiles)) {
                    $unexpectedFiles.Add($rel)
                }
            }
        }
        if ($hasLink) { break }
    }
    if ($hasLink) {
        Write-Warning "Skipping $($checked.Name): contains a reparse point."
        continue
    }
    $safeToRemove = ($saveFiles.Count -eq 0) -and ($unexpectedFiles.Count -eq 0)
    if (-not $safeToRemove) {
        Write-Warning "Preserving $($checked.Name): contains user/unexpected content (saves=$($saveFiles.Count), unexpected=$($unexpectedFiles.Count))."
    } elseif ($Apply -and $PSCmdlet.ShouldProcess($checked.FullName, 'Remove legacy BZMAG Playtest profile folder')) {
        Remove-Item -LiteralPath $checked.FullName -Recurse -Force
        $removedCount++
        $removedBytes += $bytes
    }
    [pscustomobject]@{
        Profile = $checked.Name
        KiB = [Math]::Round($bytes / 1KB, 1)
        FileCount = $fileCount
        SaveFiles = $saveFiles.Count
        UnexpectedFiles = $unexpectedFiles.Count
        SafeToRemove = $safeToRemove
        Present = Test-Path -LiteralPath $checked.FullName
    }
}

if ($Apply) {
    Write-Host ("Removed {0} legacy BZMAG-* profile folder(s) ({1:N2} MiB)." -f $removedCount, ($removedBytes / 1MB))
}
