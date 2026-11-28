<#
.SYNOPSIS
  Regenerates the README preview images from the real face running in the Connect IQ simulator.

.DESCRIPTION
  For each scenario in $scenarios below this script:
    1. builds FanFace with tools/preview/preview.jungle layered on top, so the face draws fixed sample
       readings (tools/preview/source/PreviewData.mc) instead of live data, plus the scenario's
       setting overrides (tools/preview/scenarios/<folder>/properties.xml, e.g. quietMode or
       previewDay). The clock and date stay the simulator's own;
    2. kills the app running in the simulator and deletes the simulator's stored settings for
       FanFace (the simulator keeps stored values over a new build's defaults), then loads the build
       and waits until the face's canvas color is back on screen;
    3. saves the simulator's own screen capture (exact device pixels, e.g. 416 x 416);
    4. masks it to the round display with an anti-aliased edge and writes it to docs/.
  When it finishes (or fails) it kills the app and clears FanFace's stored simulator settings again,
  so the next F5 run starts from the face's real defaults.

  Windows only. The simulator is driven through its native menu (File > Kill App, File > Save Screen
  Capture) and the standard Save dialog, which opens every few seconds while the script waits, so
  leave the simulator alone during a run. If a future SDK renames those, capture by hand with
  File > Save Screen Capture and pass the raw PNG through -MaskOnly.

.EXAMPLE
  powershell -NoProfile -ExecutionPolicy Bypass -File tools/preview/Capture-Previews.ps1
  powershell -NoProfile -ExecutionPolicy Bypass -File tools/preview/Capture-Previews.ps1 -Key C:\keys\developer_key -Device epix2pro51mm
  powershell -NoProfile -ExecutionPolicy Bypass -File tools/preview/Capture-Previews.ps1 -MaskOnly shot.png
#>
[CmdletBinding()]
param(
    [string]$Key = "",                  # developer key (DER); default: monkeyC.developerKeyPath in VS Code settings
    [string]$Java = "",                 # java.exe; default: monkeyC.javaPath, then JAVA_HOME, then PATH
    [string]$Device = "epix2pro47mm",
    [string]$OutDir = "",               # default: <repo>/docs
    [string]$Prefix = "preview-v4",     # bump (and update the README image links) when images change,
                                        # so GitHub's image cache serves the new ones
    [int]$TimeoutSec = 60,              # how long to wait for a loaded build to appear on screen
    [string]$MaskOnly = ""              # mask an existing raw capture (PNG path) to <name>.round.png and exit
)

$ErrorActionPreference = "Stop"
$here = Split-Path -Parent $MyInvocation.MyCommand.Path
$repo = (Resolve-Path (Join-Path $here "..\..")).Path

# Scenario name -> folders under tools/preview/scenarios whose properties.xml override setting
# defaults. The output file is <Prefix>.png for the first scenario (the README hero) and
# <Prefix>-<name>.png for the rest.
$scenarios = [ordered]@{
    "quiet"        = @()                         # the default face: quiet mode, a good day, week complete
    "quiet-low"    = @("low-day")                # a low-recovery day in quiet mode (Words): plan word, no verdict color
    "training-low" = @("low-day", "training")    # the same day with quiet mode off: live heart rate, red verdicts
}

# ---------------------------------------------------------------------------------------------
# Native helpers: simulator menu, standard dialogs (all cross-process messages time out), masking
# ---------------------------------------------------------------------------------------------
Add-Type -AssemblyName System.Drawing
Add-Type -ReferencedAssemblies System.Drawing @"
using System; using System.Text; using System.Drawing; using System.Drawing.Imaging;
using System.Collections.Generic; using System.Runtime.InteropServices;
namespace PreviewCapture {
  public static class Win {
    public delegate bool EnumProc(IntPtr h, IntPtr l);
    [DllImport("user32.dll")] static extern IntPtr GetMenu(IntPtr h);
    [DllImport("user32.dll")] static extern int GetMenuItemCount(IntPtr m);
    [DllImport("user32.dll")] static extern IntPtr GetSubMenu(IntPtr m, int pos);
    [DllImport("user32.dll")] static extern uint GetMenuItemID(IntPtr m, int pos);
    [DllImport("user32.dll", CharSet=CharSet.Unicode)] static extern int GetMenuString(IntPtr m, uint id, StringBuilder s, int n, uint flags);
    [DllImport("user32.dll")] static extern bool EnumWindows(EnumProc f, IntPtr l);
    [DllImport("user32.dll")] static extern bool EnumChildWindows(IntPtr p, EnumProc f, IntPtr l);
    [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr h, out uint pid);
    [DllImport("user32.dll")] static extern bool IsWindowVisible(IntPtr h);
    [DllImport("user32.dll")] static extern int GetDlgCtrlID(IntPtr h);
    [DllImport("user32.dll", CharSet=CharSet.Unicode)] static extern int GetClassName(IntPtr h, StringBuilder s, int n);
    [DllImport("user32.dll", CharSet=CharSet.Unicode)] static extern int GetWindowText(IntPtr h, StringBuilder s, int n);
    [DllImport("user32.dll")] public static extern bool PostMessage(IntPtr h, uint msg, IntPtr w, IntPtr l);
    [DllImport("user32.dll", CharSet=CharSet.Unicode)] static extern IntPtr SendMessageTimeout(IntPtr h, uint msg, IntPtr w, string l, uint flags, uint ms, out IntPtr res);

    static string Cls(IntPtr h) { var c = new StringBuilder(64); GetClassName(h, c, 64); return c.ToString(); }

    // Command id of a menu item given its path, e.g. "File > Save Screen Capture"; -1 if absent.
    public static int MenuId(IntPtr wnd, string path) {
      var parts = path.Split('>'); IntPtr m = GetMenu(wnd);
      for (int p = 0; p < parts.Length && m != IntPtr.Zero; p++) {
        string want = parts[p].Trim(); int n = GetMenuItemCount(m); IntPtr next = IntPtr.Zero; int id = -1;
        for (int i = 0; i < n; i++) {
          var sb = new StringBuilder(256); GetMenuString(m, (uint)i, sb, 256, 0x400);
          string label = sb.ToString().Replace("&", ""); int tab = label.IndexOf('\t'); if (tab >= 0) label = label.Substring(0, tab);
          if (label == want) { next = GetSubMenu(m, i); id = (int)GetMenuItemID(m, i); break; }
        }
        if (p == parts.Length - 1) return (next == IntPtr.Zero) ? id : -1;
        m = next;
      }
      return -1;
    }

    // A visible standard dialog (#32770) of the process with this exact title.
    public static IntPtr Dialog(uint pid, string title) {
      IntPtr found = IntPtr.Zero;
      EnumWindows((h, l) => { uint p; GetWindowThreadProcessId(h, out p);
        if (p == pid && IsWindowVisible(h) && Cls(h) == "#32770") { var t = new StringBuilder(256); GetWindowText(h, t, 256); if (t.ToString() == title) { found = h; return false; } }
        return true; }, IntPtr.Zero);
      return found;
    }

    public static IntPtr Child(IntPtr dlg, string cls, int id) {
      IntPtr found = IntPtr.Zero;
      EnumChildWindows(dlg, (h, l) => { if (Cls(h) == cls && GetDlgCtrlID(h) == id) { found = h; return false; } return true; }, IntPtr.Zero);
      return found;
    }

    public static void SetText(IntPtr h, string s) { IntPtr r; SendMessageTimeout(h, 0x000C, IntPtr.Zero, s, 0x2, 3000, out r); }
    public static void Command(IntPtr wnd, int id) { PostMessage(wnd, 0x0111, (IntPtr)id, IntPtr.Zero); }  // WM_COMMAND
    public static void Click(IntPtr h) { PostMessage(h, 0x00F5, IntPtr.Zero, IntPtr.Zero); }               // BM_CLICK
  }

  public static class Img {
    // Round display: everything outside the inscribed circle becomes transparent, with a 1 px
    // anti-aliased edge (alpha = pixel coverage, from the distance of the pixel center). The input
    // is drawn pixel for pixel, whatever DPI its file declares.
    public static void Mask(string src, string dst) {
      using (var input = new Bitmap(src))
      using (var bmp = new Bitmap(input.Width, input.Height, PixelFormat.Format32bppArgb)) {
        using (var g = Graphics.FromImage(bmp)) { g.DrawImage(input, new Rectangle(0, 0, input.Width, input.Height)); }
        var rect = new Rectangle(0, 0, bmp.Width, bmp.Height);
        var data = bmp.LockBits(rect, ImageLockMode.ReadWrite, PixelFormat.Format32bppArgb);
        var buf = new byte[data.Stride * bmp.Height];
        Marshal.Copy(data.Scan0, buf, 0, buf.Length);
        double cx = bmp.Width / 2.0, cy = bmp.Height / 2.0, r = Math.Min(cx, cy);
        for (int y = 0; y < bmp.Height; y++) {
          for (int x = 0; x < bmp.Width; x++) {
            double dx = x + 0.5 - cx, dy = y + 0.5 - cy, d = Math.Sqrt(dx * dx + dy * dy);
            double a = Math.Max(0.0, Math.Min(1.0, r - d + 0.5));
            buf[y * data.Stride + x * 4 + 3] = (byte)Math.Round(a * 255);
          }
        }
        Marshal.Copy(buf, 0, data.Scan0, buf.Length);
        bmp.UnlockBits(data);
        bmp.Save(dst, ImageFormat.Png);
      }
    }
  }
}
"@

if ($MaskOnly) {
    $src = (Resolve-Path -LiteralPath $MaskOnly).Path     # relative to the PowerShell location
    $dst = [System.IO.Path]::ChangeExtension($src, ".round.png")
    [PreviewCapture.Img]::Mask($src, $dst)
    Write-Host "masked $dst"
    exit 0
}

if ($OutDir) { $OutDir = $PSCmdlet.GetUnresolvedProviderPathFromPSPath($OutDir) } else { $OutDir = Join-Path $repo "docs" }
New-Item -ItemType Directory -Force -Path $OutDir | Out-Null

# ---------------------------------------------------------------------------------------------
# Toolchain: SDK from the SDK Manager's current-sdk.cfg; java and key from params or VS Code
# ---------------------------------------------------------------------------------------------
function Get-VsCodeSetting([string]$name) {
    # workspace settings first (monkeyC.* are resource-scoped), then user settings
    foreach ($f in @((Join-Path $repo ".vscode\settings.json"), (Join-Path $env:APPDATA "Code\User\settings.json"))) {
        if (-not (Test-Path -LiteralPath $f)) { continue }
        $m = [regex]::Match((Get-Content -LiteralPath $f -Raw), '(?m)^(?!\s*//).*"' + [regex]::Escape($name) + '"\s*:\s*"((?:[^"\\]|\\.)*)"')
        if ($m.Success) { return [regex]::Unescape($m.Groups[1].Value) }
    }
    return ""
}

$sdk = (Get-Content (Join-Path $env:APPDATA "Garmin\ConnectIQ\current-sdk.cfg") -Raw).Trim()
if (-not (Test-Path (Join-Path $sdk "bin\monkeybrains.jar"))) { throw "Connect IQ SDK not found at '$sdk'." }
# Relative -Key / -Java paths resolve against the PowerShell location, as -OutDir does (the build later
# runs from the repo root, so they must be absolute by then); a bare "java" stays a PATH lookup.
if ($Key) { $Key = $PSCmdlet.GetUnresolvedProviderPathFromPSPath($Key) } else { $Key = Get-VsCodeSetting "monkeyC.developerKeyPath" }
if (-not $Key -or -not (Test-Path -LiteralPath $Key)) { throw "Developer key not found; pass -Key <path to developer_key>." }
if ($Java) {
    if ($Java -match '[\\/]') { $Java = $PSCmdlet.GetUnresolvedProviderPathFromPSPath($Java) }
} else {
    $jp = Get-VsCodeSetting "monkeyC.javaPath"
    if ($jp) { $Java = Join-Path $jp "bin\java.exe" }
    elseif ($env:JAVA_HOME) { $Java = Join-Path $env:JAVA_HOME "bin\java.exe" }
    else { $Java = "java" }
}
$jar = Join-Path $sdk "bin\monkeybrains.jar"
$simExe = Join-Path $sdk "bin\simulator.exe"
$work = Join-Path $repo "bin\preview"
New-Item -ItemType Directory -Force -Path $work | Out-Null

# The face's canvas color (devices.json, shared with RealSizePreview.ps1) tells the face apart from the
# simulator's black idle screen while a build loads.
$devices = Get-Content (Join-Path $here "devices.json") -Raw | ConvertFrom-Json
$geo = if ($devices.$Device) { $devices.$Device } else { $devices.default }
$script:page = [System.Drawing.ColorTranslator]::FromHtml($geo.pageColor)

# ---------------------------------------------------------------------------------------------
# 1. Build one PRG per scenario
# ---------------------------------------------------------------------------------------------
foreach ($name in $scenarios.Keys) {
    # Paths relative to the generated jungle (bin/preview/<name>.jungle): ASCII, no quoting needed,
    # wherever the repo lives. A folder that does not exist would be dropped silently, so check.
    $dirs = @($scenarios[$name] | ForEach-Object {
        if (-not (Test-Path -LiteralPath (Join-Path $here "scenarios\$_"))) { throw "Scenario folder not found: tools/preview/scenarios/$_" }
        "../../tools/preview/scenarios/$_"
    })
    $jungle = Join-Path $work "$name.jungle"
    $line = if ($dirs.Count) { "base.resourcePath = `$(base.resourcePath);" + ($dirs -join ";") } else { "# no setting overrides" }
    Set-Content -Path $jungle -Value $line -Encoding ascii
    Write-Host "build $name"
    Push-Location $repo
    try {
        & $Java "-Dfile.encoding=UTF-8" -cp $jar com.garmin.monkeybrains.Monkeybrains -o (Join-Path $work "$name.prg") `
            -f "monkey.jungle;barrels.jungle;tools/preview/preview.jungle;bin/preview/$name.jungle" -y $Key -d $Device -w -l 3
        if ($LASTEXITCODE -ne 0) { throw "build failed for scenario '$name'" }
    } finally { Pop-Location }
}

# ---------------------------------------------------------------------------------------------
# 2-4. Load each build into the simulator, capture, mask
# ---------------------------------------------------------------------------------------------
function Get-Simulator {
    $p = Get-Process -Name simulator -ErrorAction SilentlyContinue |
        Where-Object { $_.MainWindowHandle -ne 0 -and $_.Path -ieq $simExe } | Select-Object -First 1
    if ($p) { return $p }
    Start-Process -FilePath $simExe -WorkingDirectory $work | Out-Null
    for ($i = 0; $i -lt 60; $i++) {
        Start-Sleep -Milliseconds 500
        $p = Get-Process -Name simulator -ErrorAction SilentlyContinue |
            Where-Object { $_.MainWindowHandle -ne 0 -and $_.Path -ieq $simExe } | Select-Object -First 1
        if ($p) { Start-Sleep -Seconds 3; return $p }
    }
    throw "The simulator did not start."
}

function Invoke-Menu($sim, [string]$path) {
    $id = [PreviewCapture.Win]::MenuId($sim.MainWindowHandle, $path)
    if ($id -lt 0) { throw "Simulator menu item not found: $path" }
    [PreviewCapture.Win]::Command($sim.MainWindowHandle, $id)
}

function Wait-Dialog($sim, [string]$title, [int]$timeoutMs) {
    for ($t = 0; $t -le $timeoutMs; $t += 150) {
        $d = [PreviewCapture.Win]::Dialog([uint32]$sim.Id, $title)
        if ($d -ne [IntPtr]::Zero) { return $d }
        Start-Sleep -Milliseconds 150
    }
    throw "The simulator's '$title' dialog did not appear."
}

function Save-Capture($sim, [string]$path) {
    if (Test-Path -LiteralPath $path) { Remove-Item -LiteralPath $path -Force }
    Invoke-Menu $sim "File > Save Screen Capture"
    # A simulator that has only just started can drop the first menu command; ask once more.
    try { $dlg = Wait-Dialog $sim "Save Screenshot" 8000 }
    catch { Invoke-Menu $sim "File > Save Screen Capture"; $dlg = Wait-Dialog $sim "Save Screenshot" 8000 }
    Start-Sleep -Milliseconds 300
    $edit = [PreviewCapture.Win]::Child($dlg, "Edit", 1001)
    $save = [PreviewCapture.Win]::Child($dlg, "Button", 1)
    if ($edit -eq [IntPtr]::Zero -or $save -eq [IntPtr]::Zero) { throw "Unexpected Save Screenshot dialog layout." }
    [PreviewCapture.Win]::SetText($edit, $path)
    [PreviewCapture.Win]::Click($save)
    for ($t = 0; $t -lt 60 -and -not (Test-Path -LiteralPath $path); $t++) { Start-Sleep -Milliseconds 150 }
    if (-not (Test-Path -LiteralPath $path)) { throw "The simulator did not write $path." }
    Start-Sleep -Milliseconds 300
}

# True once the face is drawing: canvas color at a background point left of the stats panel
# (the simulator's idle screen there is black, and so is the face's always-on view).
function Test-FaceUp([string]$path) {
    $b = New-Object System.Drawing.Bitmap $path
    try { $c = $b.GetPixel([int]($b.Width * 0.1), [int]($b.Height / 2)) } finally { $b.Dispose() }
    $p = $script:page
    return ([math]::Abs($c.R - $p.R) + [math]::Abs($c.G - $p.G) + [math]::Abs($c.B - $p.B)) -le 12
}

# The simulator's virtual device keeps app settings in GARMIN/APPS/SETTINGS/*.SET and prefers them over
# a new build's defaults. Delete FanFace's file (the one naming its quietMode and showSeconds keys) so each
# scenario's defaults apply; other apps' settings are left alone.
$script:settingsDir = Join-Path $env:TEMP "com.garmin.connectiq\GARMIN\APPS\SETTINGS"
function Get-StoredSettings {
    if (-not (Test-Path -LiteralPath $script:settingsDir)) { return @() }
    @(Get-ChildItem -LiteralPath $script:settingsDir -Filter *.SET -File | Where-Object {
        $text = [System.Text.Encoding]::ASCII.GetString([System.IO.File]::ReadAllBytes($_.FullName))
        $text.Contains("quietMode") -and $text.Contains("showSeconds")
    })
}
function Clear-StoredSettings {
    foreach ($f in Get-StoredSettings) {
        Remove-Item -LiteralPath $f.FullName -Force
        Write-Host "  cleared simulator settings $($f.Name)"
    }
}

function Stop-App($sim) {
    Invoke-Menu $sim "File > Kill App"
    Start-Sleep -Milliseconds 1500
}

$sim = $null
try {
    $names = @($scenarios.Keys)
    for ($i = 0; $i -lt $names.Count; $i++) {
        $name = $names[$i]
        $sim = Get-Simulator
        Stop-App $sim                                   # the previous build must be gone before we wait for this one
        Clear-StoredSettings                            # so this scenario's setting defaults apply

        $prg = Join-Path $work "$name.prg"
        $err = Join-Path $work "$name.monkeydo.err"
        $md = Start-Process -FilePath $Java -WindowStyle Hidden -PassThru -RedirectStandardError $err -ArgumentList @(
            "-Dfile.encoding=UTF-8", "-cp", "`"$jar`"", "com.garmin.monkeybrains.monkeydodeux.MonkeyDoDeux",
            "-f", "`"$prg`"", "-d", $Device, "-s", "`"$(Join-Path $sdk 'bin\shell.exe')`"")
        $null = $md.Handle                              # keep the handle so ExitCode is readable later

        $probe = Join-Path $work "$name.probe.png"
        $clock = [System.Diagnostics.Stopwatch]::StartNew()
        $up = $false
        while (-not $up -and $clock.Elapsed.TotalSeconds -lt $TimeoutSec) {
            Start-Sleep -Seconds 2
            if ($md.HasExited -and $md.ExitCode -ne 0) {
                throw "monkeydo failed for '$name' (exit $($md.ExitCode)): $((Get-Content -LiteralPath $err -Raw -ErrorAction SilentlyContinue))"
            }
            Save-Capture $sim $probe
            $up = Test-FaceUp $probe
        }
        if (-not $up) {
            throw "Scenario '$name' did not appear in the simulator within $TimeoutSec s. Is the simulator in sleep or always-on display mode?"
        }
        if ((Get-StoredSettings).Count -eq 0) {
            Write-Warning "No FanFace settings found in $($script:settingsDir); the simulator may store them elsewhere, so this scenario's setting defaults may not have applied."
        }
        Start-Sleep -Milliseconds 1500                  # let the first frames settle
        $raw = Join-Path $work "$name.raw.png"
        Save-Capture $sim $raw
        if (-not (Test-FaceUp $raw)) { throw "Scenario '$name': the final capture is not the awake face." }

        $file = if ($i -eq 0) { "$Prefix.png" } else { "$Prefix-$name.png" }
        $dst = Join-Path $OutDir $file
        [PreviewCapture.Img]::Mask($raw, $dst)
        Write-Host "wrote $dst"
    }
} finally {
    # Leave the simulator as the face's real defaults would: no preview build running, no stored
    # scenario settings for the next F5 run to inherit.
    if ($sim) { try { Stop-App $sim } catch { Write-Warning "could not stop the simulator's app: $_" } }
    Clear-StoredSettings
}
