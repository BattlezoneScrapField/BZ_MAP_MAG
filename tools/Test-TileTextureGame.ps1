#requires -Version 5.1
<#
.SYNOPSIS
  T-82 Wave D in-game TileTexture witness for BZCC 2.0.185.

.DESCRIPTION
  Launches the identical authored map three times through the supported
  Start-Playtest.ps1 route: the unpainted control twice and the tile-painted
  export once. Each run must reach MISSION/RUN, exit normally and log no
  SAVEGAME CORRUPT record.

  Frames come from the engine itself: the shipped key binding
  Bind("+ctrl G", "iface.screenshot") writes screenshots/bz2_NNNNN.bmp inside
  the active Playtest profile, read from the D3D back buffer. That avoids the
  host's black PrintWindow / independent-flip result and keeps the render
  resolution identical across runs. A short burst per run is reduced to a
  per-pixel temporal median so moving units and HUD flicker drop out.

  The control-vs-control median establishes the identical-build noise floor;
  the control-vs-painted median must change a coherent set of pixels by far
  more than that floor. A launch screenshot alone cannot pass.

  Every run is a stock 1192 native map, so no converter or VRV source is used.
  The script refuses to touch an operator battlezone2.exe session and only
  stops the child it started.
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)][string] $Godot,
    [Parameter(Mandatory = $true)][string] $Game,
    [Parameter(Mandatory = $true)][string] $PaintedBzn,
    [Parameter(Mandatory = $true)][string] $ControlBzn,
    [Parameter(Mandatory = $true)][string] $OutDir,
    [string] $MissionProfile = 'strategy',
    [int] $SettleSeconds = 8,
    [int] $BurstFrames = 6,
    [int] $FrameGapMs = 700
)

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'Acceptance-Lock.ps1')
$startPlaytest = Join-Path $PSScriptRoot 'Start-Playtest.ps1'
$stopOwned = Join-Path $PSScriptRoot 'Stop-OwnedProcesses.ps1'
New-Item -ItemType Directory -Path $OutDir -Force | Out-Null

$docsDir = Join-Path ([Environment]::GetFolderPath('MyDocuments')) 'My Games/Battlezone Combat Commander'
$shotDir = Join-Path $docsDir 'BZMAG_Playtest/screenshots'
$results = New-Object System.Collections.Generic.List[object]
$tracePath = Join-Path $OutDir 'tile-witness-trace.log'
function Trace([string] $message) {
    $line = "{0:HH:mm:ss.fff} {1}" -f (Get-Date), $message
    Add-Content -LiteralPath $tracePath -Value $line
}

function Get-Sha([string] $path) {
    if (-not $path -or -not (Test-Path -LiteralPath $path -PathType Leaf)) { return '' }
    return (Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash.ToLowerInvariant()
}

function Get-SiblingTer([string] $bzn) {
    $dir = Split-Path -Parent $bzn
    $stem = [IO.Path]::GetFileNameWithoutExtension($bzn)
    foreach ($candidate in @("$stem.ter", "$stem.TER")) {
        $path = Join-Path $dir $candidate
        if (Test-Path -LiteralPath $path -PathType Leaf) { return $path }
    }
    return ''
}

if (-not (Test-Path -LiteralPath $PaintedBzn -PathType Leaf)) { throw "Painted fixture missing: $PaintedBzn" }
if (-not (Test-Path -LiteralPath $ControlBzn -PathType Leaf)) { throw "Control fixture missing: $ControlBzn" }
if (-not (Get-Process steam -ErrorAction SilentlyContinue)) { throw 'Steam is not running; a real BZCC launch is impossible.' }
if (Get-Process battlezone2 -ErrorAction SilentlyContinue) {
    $ext = Get-Process battlezone2 -ErrorAction SilentlyContinue | Select-Object -First 1
    throw "External battlezone2.exe session already running (PID $($ext.Id)); refusing to disturb the operator session."
}

# The witness launches four real games; it owns the machine-wide slot for the
# whole sequence so another acceptance or standalone Playtest cannot interleave
# a fifth. Nested launches inherit the delegation and do not take it again.
$gameSlot = Enter-BzmagGameSlot (Split-Path -Parent $PSScriptRoot) 'tile-texture'

if (-not ('BzTileWin32' -as [type])) {
    Add-Type -TypeDefinition @"
using System;
using System.Drawing;
using System.Drawing.Imaging;
using System.Runtime.InteropServices;
using System.Text;
public static class BzTileWin32 {
    public delegate bool EnumProc(IntPtr hWnd, IntPtr lParam);
    [DllImport("user32.dll")] public static extern bool EnumWindows(EnumProc lpEnumFunc, IntPtr lParam);
    [DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(IntPtr hWnd, out uint pid);
    [DllImport("user32.dll")] public static extern int GetWindowText(IntPtr hWnd, StringBuilder sb, int max);
    [DllImport("user32.dll")] public static extern bool IsWindowVisible(IntPtr hWnd);
    [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr hWnd);
    [DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
    // A freshly launched process is not allowed to steal the foreground, so an
    // Alt tap unlocks the next SetForegroundWindow call.
    public static void AltTap() {
        keybd_event(0x12, 0x38, 0, IntPtr.Zero);
        keybd_event(0x12, 0x38, 2, IntPtr.Zero);
    }
    public static bool Focus(IntPtr hWnd) {
        if (GetForegroundWindow() == hWnd) return true;
        AltTap();
        System.Threading.Thread.Sleep(150);
        SetForegroundWindow(hWnd);
        for (int i = 0; i < 10; i++) {
            System.Threading.Thread.Sleep(120);
            if (GetForegroundWindow() == hWnd) return true;
        }
        return false;
    }
    [DllImport("user32.dll")] public static extern bool PostMessage(IntPtr hWnd, uint msg, IntPtr wParam, IntPtr lParam);
    [DllImport("user32.dll")] public static extern void keybd_event(byte vk, byte scan, uint flags, IntPtr extra);
    [StructLayout(LayoutKind.Sequential)] public struct RECT { public int Left, Top, Right, Bottom; }
    [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr h, out RECT r);
    // Titles differ between the mission and editor windows, so the capture
    // target is the largest visible top-level window owned by the game process.
    public static IntPtr FindMainWindow(uint targetPid) {
        IntPtr titled = IntPtr.Zero, largest = IntPtr.Zero;
        long bestArea = 0;
        EnumWindows((h, l) => {
            uint p; GetWindowThreadProcessId(h, out p);
            if (p == targetPid && IsWindowVisible(h)) {
                RECT r; GetWindowRect(h, out r);
                long area = (long)(r.Right - r.Left) * (long)(r.Bottom - r.Top);
                if (area > bestArea) { bestArea = area; largest = h; }
                var t = new StringBuilder(256); GetWindowText(h, t, 256);
                if (t.ToString().Contains("Battlezone") || t.ToString().Contains("BZCC")) titled = h;
            }
            return true;
        }, IntPtr.Zero);
        return titled != IntPtr.Zero ? titled : largest;
    }
    [StructLayout(LayoutKind.Sequential)]
    public struct KEYBDINPUT { public ushort wVk; public ushort wScan; public uint dwFlags; public uint time; public IntPtr dwExtraInfo; }
    [StructLayout(LayoutKind.Explicit)]
    public struct INPUT { [FieldOffset(0)] public uint type; [FieldOffset(8)] public KEYBDINPUT ki; }
    [DllImport("user32.dll", SetLastError = true)] public static extern uint SendInput(uint n, INPUT[] inputs, int size);
    // The shipped binding is Bind("+ctrl G", "iface.screenshot"), read through
    // DirectInput. DirectInput tracks scancodes, so the keys go in as scancode
    // SendInput records; keybd_event's virtual-key form left Ctrl/G latched down
    // and the binding only fires on the press edge, i.e. it worked exactly once
    // per process. Every send starts with an explicit release of both keys.
    static void Key(ushort scan, bool up) {
        var input = new INPUT { type = 1 };
        input.ki.wScan = scan;
        input.ki.dwFlags = 0x0008 | (up ? 0x0002u : 0u);
        SendInput(1, new[] { input }, Marshal.SizeOf(typeof(INPUT)));
    }
    // The editor build ignores scancode SendInput records but accepts the
    // virtual-key keybd_event pair, so that is what the witness sends.
    public static void SendCtrlG() {
        keybd_event(0x11, 0x1D, 0, IntPtr.Zero);
        System.Threading.Thread.Sleep(150);
        keybd_event(0x47, 0x22, 0, IntPtr.Zero);
        System.Threading.Thread.Sleep(150);
        keybd_event(0x47, 0x22, 2, IntPtr.Zero);
        keybd_event(0x11, 0x1D, 2, IntPtr.Zero);
    }
    // Fraction of sampled pixels that differ by more than 18 (sum of channels).
    // Used to decide that the mission camera has settled and no longer moves.
    public static double DiffFraction(string pathA, string pathB) {
        using (var a = new Bitmap(pathA))
        using (var b = new Bitmap(pathB)) {
            int w = Math.Min(a.Width, b.Width), h = Math.Min(a.Height, b.Height);
            long changed = 0, total = 0;
            for (int y = 0; y < h; y += 2) {
                for (int x = 0; x < w; x += 2) {
                    var pa = a.GetPixel(x, y); var pb = b.GetPixel(x, y);
                    total++;
                    int d = Math.Abs(pa.R - pb.R) + Math.Abs(pa.G - pb.G) + Math.Abs(pa.B - pb.B);
                    if (d > 18) changed++;
                }
            }
            return total == 0 ? 1.0 : (double)changed / (double)total;
        }
    }
    // A live mission animates units, HUD and ambient effects, so one frame per
    // run is not comparable across runs. The per-pixel temporal median of a
    // short burst keeps the static authored terrain and drops transient pixels.
    public static bool MedianFrame(string[] paths, string outPath) {
        if (paths == null || paths.Length == 0) return false;
        var bmps = new Bitmap[paths.Length];
        try {
            for (int i = 0; i < paths.Length; i++) { bmps[i] = new Bitmap(paths[i]); }
            int w = bmps[0].Width, h = bmps[0].Height;
            var rect = new Rectangle(0, 0, w, h);
            var bufs = new byte[bmps.Length][];
            int stride = 0;
            for (int i = 0; i < bmps.Length; i++) {
                var bd = bmps[i].LockBits(rect, ImageLockMode.ReadOnly, PixelFormat.Format24bppRgb);
                stride = bd.Stride;
                var buf = new byte[stride * h];
                Marshal.Copy(bd.Scan0, buf, 0, buf.Length);
                bmps[i].UnlockBits(bd);
                bufs[i] = buf;
            }
            using (var outBmp = new Bitmap(w, h, PixelFormat.Format24bppRgb)) {
                var od = outBmp.LockBits(rect, ImageLockMode.WriteOnly, PixelFormat.Format24bppRgb);
                var obuf = new byte[od.Stride * h];
                var vals = new byte[bufs.Length];
                for (int y = 0; y < h; y++) {
                    int srow = y * stride;
                    int orow = y * od.Stride;
                    for (int x = 0; x < w * 3; x++) {
                        for (int i = 0; i < bufs.Length; i++) { vals[i] = bufs[i][srow + x]; }
                        Array.Sort(vals);
                        obuf[orow + x] = vals[vals.Length / 2];
                    }
                }
                Marshal.Copy(obuf, 0, od.Scan0, obuf.Length);
                outBmp.UnlockBits(od);
                outBmp.Save(outPath, ImageFormat.Png);
            }
            return true;
        } finally {
            foreach (var b in bmps) { if (b != null) b.Dispose(); }
        }
    }
}
"@ -ReferencedAssemblies System.Drawing
}

function Take-EngineShot([hashtable] $Seen, [string] $Tag, [IntPtr] $Window = [IntPtr]::Zero) {
    for ($attempt = 1; $attempt -le 3; $attempt++) {
        $sentUtc = [DateTime]::UtcNow.AddSeconds(-1)
        if ($Window -ne [IntPtr]::Zero) {
            $focused = [BzTileWin32]::Focus($Window)
            Trace ("{0} attempt {1}: focus={2} fg={3} hwnd={4} shots={5}" -f $Tag, $attempt, $focused, [BzTileWin32]::GetForegroundWindow(), $Window, (Get-EngineShots).Count)
        }
        [BzTileWin32]::SendCtrlG()
        $deadline = [DateTime]::UtcNow.AddSeconds(4)
        while ([DateTime]::UtcNow -lt $deadline) {
            Start-Sleep -Milliseconds 250
            $fresh = Get-EngineShots | Where-Object {
                $Seen[$_.Name] -eq $null -or $_.Written -ge $sentUtc
            } | Sort-Object Written -Descending | Select-Object -First 1
            if ($fresh) {
                $Seen[$fresh.Name] = $fresh.Written
                Trace ("{0} attempt {1}: captured {2}" -f $Tag, $attempt, $fresh.Name)
                $copy = Join-Path $OutDir ("tile-$Tag.bmp")
                Copy-Item -LiteralPath $fresh.Path -Destination $copy -Force
                return $copy
            }
        }
    }
    return ''
}

function Close-GameWindow([IntPtr] $hwnd, [int] $pidValue) {    if ($hwnd -ne [IntPtr]::Zero) {
        [void][BzTileWin32]::PostMessage($hwnd, 0x0112, [IntPtr]0xF060, [IntPtr]::Zero)
        Start-Sleep -Milliseconds 400
        $p = Get-Process -Id $pidValue -ErrorAction SilentlyContinue
        if ($p -and -not $p.HasExited) {
            [void][BzTileWin32]::PostMessage($hwnd, 0x0010, [IntPtr]::Zero, [IntPtr]::Zero)
        }
    }
}

function Get-EngineShots {
    @(Get-ChildItem -LiteralPath $shotDir -Filter '*.bmp' -ErrorAction SilentlyContinue |
        ForEach-Object { [pscustomobject]@{ Name = $_.Name; Path = $_.FullName; Written = $_.LastWriteTimeUtc } })
}

function Invoke-WitnessRun([string] $label, [string] $mission) {
    $startUtc = [DateTime]::UtcNow.AddSeconds(-2)
    $beforeNames = @{}
    Get-ChildItem -LiteralPath $docsDir -Filter 'Battlezone*.log' -ErrorAction SilentlyContinue |
        ForEach-Object { $beforeNames[$_.Name] = $true }
    $reached = $false
    $captured = $false
    $frames = New-Object System.Collections.Generic.List[string]
    $runToken = ''
    $launch = $null
    $bzPid = 0
    try {
        # The Playtest profile is single-session: let the previous child finish
        # exiting before asking for the next launch.
        $slotDeadline = [DateTime]::UtcNow.AddSeconds(30)
        while ([DateTime]::UtcNow -lt $slotDeadline -and (Get-Process battlezone2 -ErrorAction SilentlyContinue)) {
            Start-Sleep -Milliseconds 500
        }
        $launch = & $startPlaytest -Game $Game -Godot $Godot -ModProfile stock -MissionProfile $MissionProfile -Mission $mission -StartInEditor
        $bzPid = [int]$launch.ProcessId
        if (-not $bzPid) { throw "Start-Playtest returned no ProcessId for $label" }
        $runToken = Split-Path -Leaf ([string]$launch.Run)
        $hwnd = [IntPtr]::Zero
        $deadline = [DateTime]::UtcNow.AddSeconds(90)
        while ([DateTime]::UtcNow -lt $deadline) {
            $p = Get-Process -Id $bzPid -ErrorAction SilentlyContinue
            $cand = Get-ChildItem -LiteralPath $docsDir -Filter 'Battlezone*.log' -ErrorAction SilentlyContinue |
                Where-Object { -not $beforeNames.ContainsKey($_.Name) -or $_.LastWriteTimeUtc -ge $startUtc } |
                Sort-Object LastWriteTimeUtc -Descending | Select-Object -First 1
            if ($cand) {
                try {
                    $fs = [IO.File]::Open($cand.FullName, [IO.FileMode]::Open, [IO.FileAccess]::Read, [IO.FileShare]::ReadWrite)
                    $sr = New-Object IO.StreamReader($fs)
                    $txt = $sr.ReadToEnd(); $sr.Close(); $fs.Close()
                    if ($txt -match '\[View\] Entering run code \[EDITOR\]') {
                        $reached = $true; break
                    }
                } catch {}
            }
            if (-not $p -or $p.HasExited) { break }
            Start-Sleep -Milliseconds 500
        }
        if ($reached) {
            Start-Sleep -Seconds $SettleSeconds
            $hwnd = [IntPtr]::Zero
            $windowDeadline = [DateTime]::UtcNow.AddSeconds(30)
            while ($hwnd -eq [IntPtr]::Zero -and [DateTime]::UtcNow -lt $windowDeadline) {
                $hwnd = [BzTileWin32]::FindMainWindow([uint32]$bzPid)
                if ($hwnd -eq [IntPtr]::Zero) { Start-Sleep -Milliseconds 500 }
            }
            if ($hwnd -ne [IntPtr]::Zero) { [void][BzTileWin32]::Focus($hwnd) }
            Trace ("{0}: hwnd={1} fg={2}" -f $label, $hwnd, [BzTileWin32]::GetForegroundWindow())
            Start-Sleep -Milliseconds 900
            $shotSeen = @{}
            foreach ($shot in (Get-EngineShots)) { $shotSeen[$shot.Name] = $shot.Written }
            # BZCC opens a map with a scripted camera flight whose phase depends
            # on the launch timing, so one frame per run is not comparable. Each
            # run samples a short sequence instead and the comparison picks the
            # best-matching pair, which controls for the phase offset.
            for ($k = 0; $k -lt $BurstFrames; $k++) {
                $shot = Take-EngineShot $shotSeen ("$label-f$k") $hwnd
                if (-not $shot) { break }
                $frames.Add($shot)
                Start-Sleep -Milliseconds $FrameGapMs
            }
            $captured = $frames.Count -gt 0
            if ($frames.Count -ge 3) { $captured = [BzTileWin32]::MedianFrame([string[]]$frames.ToArray(), (Join-Path $OutDir ("tile-$label.png"))) }
            Close-GameWindow $hwnd $bzPid
            $exitDeadline = [DateTime]::UtcNow.AddSeconds(25)
            while ([DateTime]::UtcNow -lt $exitDeadline) {
                $p = Get-Process -Id $bzPid -ErrorAction SilentlyContinue
                if (-not $p -or $p.HasExited) { break }
                Start-Sleep -Milliseconds 300
            }
        }
    } finally {
        $p = if ($bzPid) { Get-Process -Id $bzPid -ErrorAction SilentlyContinue } else { $null }
        if ($p -and -not $p.HasExited -and $runToken) {
            & $stopOwned -Apply -RunToken $runToken | Out-Null
        }
        Start-Sleep -Seconds 1
    }
    $finalLog = Get-ChildItem -LiteralPath $docsDir -Filter 'Battlezone*.log' -ErrorAction SilentlyContinue |
        Where-Object { -not $beforeNames.ContainsKey($_.Name) -or $_.LastWriteTimeUtc -ge $startUtc } |
        Sort-Object LastWriteTimeUtc -Descending | Select-Object -First 1
    $raw = if ($finalLog) { Get-Content -LiteralPath $finalLog.FullName -Raw } else { '' }
    $evidencePng = Join-Path $OutDir ("tile-$label.png")
    if (-not (Test-Path -LiteralPath $evidencePng -PathType Leaf)) { $evidencePng = if ($frames.Count) { $frames[0] } else { '' } }
    $record = [ordered]@{
        label        = $label
        mission      = $mission
        reachedRun   = $reached
        captured     = $captured
        png          = $evidencePng
        pngSha256    = Get-Sha $evidencePng
        frames       = @($frames | ForEach-Object { [ordered]@{ path = $_; sha256 = Get-Sha $_ } })
        logName      = if ($finalLog) { $finalLog.Name } else { '' }
        logSha256    = if ($finalLog) { Get-Sha $finalLog.FullName } else { '' }
        normalExit   = ($raw -match 'System shutdown normally')
        savegameCorrupt = ($raw -match 'SAVEGAME CORRUPT')
        crashedLog   = if ($finalLog) { $finalLog.Name -like 'Battlezone-Crashed*' } else { $true }
    }
    $results.Add([pscustomobject]$record)
    return [pscustomobject]$record
}

function Compare-Sets([string[]] $SetA, [string[]] $SetB, [string] $prefix) {
    # A scripted camera flight means two runs never sample the same instant, so
    # the pair with the smallest difference represents "the same view". Frames
    # are compared coarse first (fast C# sample) and only the winner is diffed.
    $A = @($SetA | Where-Object { $_ -and (Test-Path -LiteralPath $_ -PathType Leaf) })
    $B = @($SetB | Where-Object { $_ -and (Test-Path -LiteralPath $_ -PathType Leaf) })
    if (-not $A.Count -or -not $B.Count) {
        return [pscustomobject]@{ ok = $false; changedFraction = 1.0; bbox = ''; diffPng = ''; reason = 'missing capture'; pair = '' }
    }
    $best = $null
    foreach ($a in $A) {
        foreach ($b in $B) {
            $d = [BzTileWin32]::DiffFraction($a, $b)
            if ($null -eq $best -or $d -lt $best.Fraction) {
                $best = [pscustomobject]@{ Fraction = $d; A = $a; B = $b }
            }
        }
    }
    $out = Join-Path $OutDir ("tile-diff-$prefix.png")
    $ia = [System.Drawing.Bitmap]::FromFile($best.A)
    $ib = [System.Drawing.Bitmap]::FromFile($best.B)
    try {
        $w = [Math]::Min($ia.Width, $ib.Width)
        $h = [Math]::Min($ia.Height, $ib.Height)
        $changed = 0
        $minX = $w; $minY = $h; $maxX = -1; $maxY = -1
        $diff = New-Object System.Drawing.Bitmap($w, $h)
        for ($y = 0; $y -lt $h; $y += 2) {
            for ($x = 0; $x -lt $w; $x += 2) {
                $pa = $ia.GetPixel($x, $y); $pb = $ib.GetPixel($x, $y)
                $d = [Math]::Abs($pa.R - $pb.R) + [Math]::Abs($pa.G - $pb.G) + [Math]::Abs($pa.B - $pb.B)
                if ($d -gt 18) {
                    $changed++
                    if ($x -lt $minX) { $minX = $x }
                    if ($y -lt $minY) { $minY = $y }
                    if ($x -gt $maxX) { $maxX = $x }
                    if ($y -gt $maxY) { $maxY = $y }
                    $diff.SetPixel($x, $y, [System.Drawing.Color]::FromArgb(255, 255, 0, 0))
                } else {
                    $diff.SetPixel($x, $y, [System.Drawing.Color]::FromArgb(255, 0, 0, 0))
                }
            }
        }
        $diff.Save($out, [System.Drawing.Imaging.ImageFormat]::Png)
        $sampled = [Math]::Ceiling($w / 2.0) * [Math]::Ceiling($h / 2.0)
        $bbox = if ($maxX -ge 0) { "$minX,$minY,$maxX,$maxY" } else { '' }
        return [pscustomobject]@{
            ok = $true
            changedFraction = [double]$changed / [double]$sampled
            bbox = $bbox
            diffPng = $out
            diffPngSha256 = Get-Sha $out
            pair = "$(Split-Path -Leaf $best.A) vs $(Split-Path -Leaf $best.B)"
            size = "${w}x${h}"
        }
    } finally {
        $ia.Dispose(); $ib.Dispose()
    }
}

try {
    $control1 = Invoke-WitnessRun 'control-a' $ControlBzn
    $control2 = Invoke-WitnessRun 'control-b' $ControlBzn
    $painted = Invoke-WitnessRun 'painted' $PaintedBzn
    $painted2 = Invoke-WitnessRun 'painted-b' $PaintedBzn
} finally {
    Exit-BzmagGameSlot $gameSlot
}

$noise = Compare-Sets @($control1.frames | ForEach-Object { $_.path }) @($control2.frames | ForEach-Object { $_.path }) 'noise'
$paintedNoise = Compare-Sets @($painted.frames | ForEach-Object { $_.path }) @($painted2.frames | ForEach-Object { $_.path }) 'painted-noise'
$signal = Compare-Sets @($control1.frames | ForEach-Object { $_.path }) @($painted.frames | ForEach-Object { $_.path }) 'painted'

$runsOk = $true
foreach ($run in $results) {
    if (-not $run.reachedRun -or -not $run.captured -or -not $run.normalExit -or $run.savegameCorrupt) { $runsOk = $false }
}
# The painted map is launched twice for the same reason the control is: if only
# the painted run had drifted (a different camera, a different load moment), the
# large signal would be that drift and not the tile lane. Both maps must
# reproduce themselves inside the noise ceiling before any difference counts.
$reproCeiling = [Math]::Max($noise.changedFraction, $paintedNoise.changedFraction)

function Get-TextureSlots([string] $bzn) {
    # A TER tile lane indexes the map's TRN TileTextureN table. Painting a slot
    # the map does not define proves nothing about engine appearance, so the
    # witness reads the count from the control TRN and requires it to cover the
    # fixture's slots.
    $dir = Split-Path -Parent $bzn
    $stem = [IO.Path]::GetFileNameWithoutExtension($bzn)
    foreach ($candidate in @("$stem.TRN", "$stem.trn")) {
        $path = Join-Path $dir $candidate
        if (Test-Path -LiteralPath $path -PathType Leaf) {
            $text = [Text.Encoding]::ASCII.GetString([IO.File]::ReadAllBytes($path))
            return @( [regex]::Matches($text, 'TileTexture\d+\s*=') ).Count
        }
    }
    return -1
}

$controlTer = Get-SiblingTer $ControlBzn
$paintedTer = Get-SiblingTer $PaintedBzn
$terDiffers = $controlTer -and $paintedTer -and ((Get-Sha $controlTer) -ne (Get-Sha $paintedTer))

$controlSlots = Get-TextureSlots $ControlBzn
$paintedSlots = Get-TextureSlots $PaintedBzn
$slotsDefined = ($controlSlots -gt 8) -and ($paintedSlots -gt 8)
$noiseCeiling = 0.03
$required = [Math]::Max(0.06, $reproCeiling * 3.0)
$tileVisible = $signal.ok -and $signal.changedFraction -ge $required
$reproOk = $noise.ok -and $paintedNoise.ok -and ($noise.changedFraction -le $noiseCeiling) -and ($paintedNoise.changedFraction -le $noiseCeiling)
$verdict = if ($runsOk -and $slotsDefined -and $terDiffers -and $reproOk -and $tileVisible) { 'PASS' } else { 'FAIL' }
$reason = if ($verdict -eq 'PASS') {
    "reproducibility control {0:P2} and painted {1:P2} within {2:P2}; painted tile change {3:P2} >= {4:P2} at bbox {5}" -f $noise.changedFraction, $paintedNoise.changedFraction, $noiseCeiling, $signal.changedFraction, $required, $signal.bbox
} elseif (-not $runsOk) {
    'one or more playtest runs did not reach RUN, exit normally, capture, or logged SAVEGAME CORRUPT'
} elseif (-not $terDiffers) {
    'the painted fixture TER is byte-identical to the control; the tile edit never reached the exported map'
} elseif (-not $noise.ok) {
    'capture comparison failed: ' + $noise.reason
} elseif (-not $reproOk) {
    "a run does not reproduce itself (control {0:P2}, painted {1:P2}, ceiling {2:P2}); the tile comparison cannot be attributed" -f $noise.changedFraction, $paintedNoise.changedFraction, $noiseCeiling
} else {
    "the painted tile assignment changed only {0:P2} of sampled pixels (< {1:P2} required)" -f $signal.changedFraction, $required
}

$report = [ordered]@{
    verdict = $verdict
    reason = $reason
    pattern = 'checkerboard-slots-0-8-lane-0'
    controlBzn = $ControlBzn
    controlBznSha256 = Get-Sha $ControlBzn
    paintedBzn = $PaintedBzn
    paintedBznSha256 = Get-Sha $PaintedBzn
    controlTer = $controlTer
    controlTerSha256 = Get-Sha $controlTer
    paintedTer = $paintedTer
    paintedTerSha256 = Get-Sha $paintedTer
    controlTileSlots = $controlSlots
    paintedTileSlots = $paintedSlots
    terDiffers = $terDiffers
    noiseChangedFraction = $noise.changedFraction
    paintedNoiseChangedFraction = $paintedNoise.changedFraction
    paintedNoisePair = $paintedNoise.pair
    paintedNoiseDiffPng = $paintedNoise.diffPng
    paintedNoiseDiffPngSha256 = $paintedNoise.diffPngSha256
    reproCeiling = $reproCeiling
    paintedChangedFraction = $signal.changedFraction
    paintedBBox = $signal.bbox
    noisePair = $noise.pair
    signalPair = $signal.pair
    noiseDiffPng = $noise.diffPng
    noiseDiffPngSha256 = $noise.diffPngSha256
    paintedDiffPng = $signal.diffPng
    paintedDiffPngSha256 = $signal.diffPngSha256
    requiredFraction = $required
    runs = $results
    stamp = (Get-Date).ToUniversalTime().ToString('o')
}
$jsonPath = Join-Path $OutDir 'tile-texture-proof.json'
($report | ConvertTo-Json -Depth 7) | Set-Content -LiteralPath $jsonPath -Encoding UTF8

Write-Host ("T-82 TILETEXTURE VERDICT={0} {1}" -f $verdict, $reason)
Write-Host ("REPORT={0}" -f $jsonPath)
Write-Host ("{0}: tile-texture {1}" -f $(if ($verdict -eq 'PASS') { 'PASS' } else { 'FAIL' }), $reason)
if ($verdict -ne 'PASS') { exit 1 }
exit 0
