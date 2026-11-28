<#
.SYNOPSIS
  Connect IQ simulator helpers for README capture scripts: toolchain lookup, strict builds, the
  simulator's native menu and Save dialog, stored-settings cleanup, readiness checks, round masks.

.DESCRIPTION
  Import with "Import-Module <path>\CiqSim.psm1 -Force" from a fresh "powershell -File" process.
  Windows only. The simulator is operated through its Win32 menu (File > Kill App, File > Save Screen
  Capture) and the standard Save dialog. Every cross-process message is posted or times out: a
  blocking SendMessage hung the caller, and two stacked Save dialogs froze the simulator.

  The C# lives in its own namespace (CiqSim), so it never collides with the face's capture script
  (tools/preview/Capture-Previews.ps1), which keeps its own copy of these helpers.
#>

$ErrorActionPreference = "Stop"   # the helpers fail fast however the calling script was started
Add-Type -AssemblyName System.Drawing
if (-not ('CiqSim.Win' -as [type])) {
Add-Type -ReferencedAssemblies System.Drawing @"
using System; using System.Text; using System.Drawing; using System.Drawing.Imaging;
using System.Collections.Generic; using System.Runtime.InteropServices;
namespace CiqSim {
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

    // True when two images have the same size and identical pixels.
    public static bool Same(string a, string b) {
      using (var x = new Bitmap(a))
      using (var y = new Bitmap(b)) {
        if (x.Width != y.Width || x.Height != y.Height) return false;
        for (int j = 0; j < x.Height; j++)
          for (int i = 0; i < x.Width; i++)
            if (x.GetPixel(i, j).ToArgb() != y.GetPixel(i, j).ToArgb()) return false;
        return true;
      }
    }
  }
}
"@
}

# A string setting from VS Code: each folder's .vscode/settings.json in turn (monkeyC.* settings are
# resource-scoped), then the user settings. Commented-out lines are skipped.
function Get-CiqVsCodeSetting([string[]]$Folders, [string]$Name) {
    $files = @($Folders | ForEach-Object { Join-Path $_ ".vscode\settings.json" }) + @(Join-Path $env:APPDATA "Code\User\settings.json")
    foreach ($f in $files) {
        if (-not (Test-Path -LiteralPath $f)) { continue }
        $m = [regex]::Match((Get-Content -LiteralPath $f -Raw), '(?m)^(?!\s*//).*"' + [regex]::Escape($Name) + '"\s*:\s*"((?:[^"\\]|\\.)*)"')
        if ($m.Success) { return [regex]::Unescape($m.Groups[1].Value) }
    }
    return ""
}

# The SDK (from the SDK Manager's current-sdk.cfg), its jar, simulator and shell, the developer key
# and java. -Key and -Java win over VS Code settings; relative paths resolve against the current
# location; java falls back to JAVA_HOME, then PATH.
function Get-CiqToolchain {
    [CmdletBinding()]
    param([string[]]$SettingsFolders, [string]$Key = "", [string]$Java = "")
    $sdk = (Get-Content (Join-Path $env:APPDATA "Garmin\ConnectIQ\current-sdk.cfg") -Raw).Trim()
    if (-not (Test-Path (Join-Path $sdk "bin\monkeybrains.jar"))) { throw "Connect IQ SDK not found at '$sdk'." }
    if ($Key) { $Key = $PSCmdlet.GetUnresolvedProviderPathFromPSPath($Key) } else { $Key = Get-CiqVsCodeSetting $SettingsFolders "monkeyC.developerKeyPath" }
    if (-not $Key -or -not (Test-Path -LiteralPath $Key)) { throw "Developer key not found; pass -Key <path to developer_key>." }
    if ($Java) {
        if ($Java -match '[\\/]') { $Java = $PSCmdlet.GetUnresolvedProviderPathFromPSPath($Java) }
    } else {
        $jp = Get-CiqVsCodeSetting $SettingsFolders "monkeyC.javaPath"
        if ($jp) { $Java = Join-Path $jp "bin\java.exe" }
        elseif ($env:JAVA_HOME) { $Java = Join-Path $env:JAVA_HOME "bin\java.exe" }
        else { $Java = "java" }
    }
    [pscustomobject]@{
        Sdk    = $sdk
        Jar    = (Join-Path $sdk "bin\monkeybrains.jar")
        SimExe = (Join-Path $sdk "bin\simulator.exe")
        Shell  = (Join-Path $sdk "bin\shell.exe")
        Key    = $Key
        Java   = $Java
    }
}

# A strict build (-w -l 3), run from ProjectDir so the jungle list resolves there.
function Invoke-CiqBuild($Tool, [string]$ProjectDir, [string]$Jungles, [string]$Out, [string]$Device) {
    Push-Location $ProjectDir
    try {
        & $Tool.Java "-Dfile.encoding=UTF-8" -cp $Tool.Jar com.garmin.monkeybrains.Monkeybrains -o $Out `
            -f $Jungles -y $Tool.Key -d $Device -w -l 3
        if ($LASTEXITCODE -ne 0) { throw "build failed: $Out" }
    } finally { Pop-Location }
}

# Writes a scenario jungle in ASCII: one line adding Prefix+folder for each folder to the resource
# path (Prefix is relative to the jungle), or a comment when there are none. The compiler drops a
# missing folder silently, so each must exist under Root.
function New-CiqScenarioJungle([string]$Path, [string[]]$Folders, [string]$Root, [string]$Prefix) {
    $dirs = @($Folders | Where-Object { $_ } | ForEach-Object {
        if (-not (Test-Path -LiteralPath (Join-Path $Root $_))) { throw "Scenario folder not found: $(Join-Path $Root $_)" }
        $Prefix + $_
    })
    $line = if ($dirs.Count) { "base.resourcePath = `$(base.resourcePath);" + ($dirs -join ";") } else { "# no setting overrides" }
    Set-Content -Path $Path -Value $line -Encoding ascii
}

# The running simulator of this SDK, or a new one started in WorkDir.
function Get-CiqSimulator($Tool, [string]$WorkDir) {
    $find = {
        Get-Process -Name simulator -ErrorAction SilentlyContinue |
            Where-Object { $_.MainWindowHandle -ne 0 -and $_.Path -ieq $Tool.SimExe } | Select-Object -First 1
    }
    $p = & $find
    if ($p) { return $p }
    Start-Process -FilePath $Tool.SimExe -WorkingDirectory $WorkDir | Out-Null
    for ($i = 0; $i -lt 60; $i++) {
        Start-Sleep -Milliseconds 500
        $p = & $find
        if ($p) { Start-Sleep -Seconds 3; return $p }
    }
    throw "The simulator did not start."
}

function Invoke-CiqMenu($Sim, [string]$Path) {
    $id = [CiqSim.Win]::MenuId($Sim.MainWindowHandle, $Path)
    if ($id -lt 0) { throw "Simulator menu item not found: $Path" }
    [CiqSim.Win]::Command($Sim.MainWindowHandle, $id)
}

# Kill App leaves a black screen with Garmin's triangle; it relaunches nothing.
function Stop-CiqApp($Sim) {
    Invoke-CiqMenu $Sim "File > Kill App"
    Start-Sleep -Milliseconds 1500
}

function Wait-CiqDialog($Sim, [string]$Title, [int]$TimeoutMs) {
    for ($t = 0; $t -le $TimeoutMs; $t += 150) {
        $d = [CiqSim.Win]::Dialog([uint32]$Sim.Id, $Title)
        if ($d -ne [IntPtr]::Zero) { return $d }
        Start-Sleep -Milliseconds 150
    }
    throw "The simulator's '$Title' dialog did not appear."
}

# The simulator's own screen capture (exact device pixels) to Path. Never opens a second Save dialog
# while one is up.
function Save-CiqCapture($Sim, [string]$Path) {
    if (Test-Path -LiteralPath $Path) { Remove-Item -LiteralPath $Path -Force }
    Invoke-CiqMenu $Sim "File > Save Screen Capture"
    # A simulator that has only just started can drop the first menu command; ask once more.
    try { $dlg = Wait-CiqDialog $Sim "Save Screenshot" 8000 }
    catch { Invoke-CiqMenu $Sim "File > Save Screen Capture"; $dlg = Wait-CiqDialog $Sim "Save Screenshot" 8000 }
    Start-Sleep -Milliseconds 300
    $edit = [CiqSim.Win]::Child($dlg, "Edit", 1001)
    $save = [CiqSim.Win]::Child($dlg, "Button", 1)
    if ($edit -eq [IntPtr]::Zero -or $save -eq [IntPtr]::Zero) { throw "Unexpected Save Screenshot dialog layout." }
    [CiqSim.Win]::SetText($edit, $Path)
    [CiqSim.Win]::Click($save)
    for ($t = 0; $t -lt 60 -and -not (Test-Path -LiteralPath $Path); $t++) { Start-Sleep -Milliseconds 150 }
    if (-not (Test-Path -LiteralPath $Path)) { throw "The simulator did not write $Path." }
    Start-Sleep -Milliseconds 300
}

# Loads PRGs into the simulator with MonkeyDoDeux (the first is the foreground app). Returns the
# process; its handle is kept so ExitCode can be read later.
function Start-CiqPrg($Tool, [string[]]$Prg, [string]$Device, [string]$ErrLog) {
    $md = Start-Process -FilePath $Tool.Java -WindowStyle Hidden -PassThru -RedirectStandardError $ErrLog -ArgumentList @(
        "-Dfile.encoding=UTF-8", "-cp", "`"$($Tool.Jar)`"", "com.garmin.monkeybrains.monkeydodeux.MonkeyDoDeux",
        "-f", "`"$($Prg -join ';')`"", "-d", $Device, "-s", "`"$($Tool.Shell)`"")
    $null = $md.Handle
    return $md
}

# The simulator keeps app settings in GARMIN/APPS/SETTINGS/*.SET and prefers them over a new build's
# defaults. An app's file is the one that names all of Keys; other apps' files are left alone.
$script:SettingsDir = Join-Path $env:TEMP "com.garmin.connectiq\GARMIN\APPS\SETTINGS"

function Get-CiqStoredSettings([string[]]$Keys) {
    # With no keys every app's file would match, and Clear would delete them all.
    $Keys = @($Keys | Where-Object { $_ })
    if ($Keys.Count -eq 0) { throw "Get-CiqStoredSettings: pass the setting keys that only this app has." }
    if (-not (Test-Path -LiteralPath $script:SettingsDir)) { return @() }
    @(Get-ChildItem -LiteralPath $script:SettingsDir -Filter *.SET -File | Where-Object {
        $text = [System.Text.Encoding]::ASCII.GetString([System.IO.File]::ReadAllBytes($_.FullName))
        $hit = $true
        foreach ($k in $Keys) { if (-not $text.Contains($k)) { $hit = $false } }
        $hit
    })
}

function Clear-CiqStoredSettings([string[]]$Keys) {
    foreach ($f in Get-CiqStoredSettings $Keys) {
        Remove-Item -LiteralPath $f.FullName -Force
        Write-Host "  cleared simulator settings $($f.Name)"
    }
}

# True when the pixel at (X, Y), as fractions of the image, is within Tolerance (sum of absolute RGB
# differences) of Color.
function Test-CiqPixel([string]$Path, [double]$X, [double]$Y, [System.Drawing.Color]$Color, [int]$Tolerance = 12) {
    $b = New-Object System.Drawing.Bitmap $Path
    try { $c = $b.GetPixel([int]($b.Width * $X), [int]($b.Height * $Y)) } finally { $b.Dispose() }
    return ([math]::Abs($c.R - $Color.R) + [math]::Abs($c.G - $Color.G) + [math]::Abs($c.B - $Color.B)) -le $Tolerance
}

# Waits until a probe capture shows Color at (X, Y); with -Stable, also until it is pixel-identical
# to the probe two seconds before (a frozen scene draws the same frame every time). Fails fast when
# monkeydo exits with an error.
function Wait-CiqScreen($Sim, $Proc, [string]$Probe, [string]$ErrLog, [double]$X, [double]$Y,
                        [System.Drawing.Color]$Color, [int]$TimeoutSec, [switch]$Stable) {
    $prev = [System.IO.Path]::ChangeExtension($Probe, ".prev.png")
    if (Test-Path -LiteralPath $prev) { Remove-Item -LiteralPath $prev -Force }
    $clock = [System.Diagnostics.Stopwatch]::StartNew()
    while ($clock.Elapsed.TotalSeconds -lt $TimeoutSec) {
        Start-Sleep -Seconds 2
        if ($Proc.HasExited -and $Proc.ExitCode -ne 0) {
            throw "monkeydo failed (exit $($Proc.ExitCode)): $((Get-Content -LiteralPath $ErrLog -Raw -ErrorAction SilentlyContinue))"
        }
        Save-CiqCapture $Sim $Probe
        if (Test-CiqPixel $Probe $X $Y $Color) {
            if (-not $Stable) { return }
            if ((Test-Path -LiteralPath $prev) -and [CiqSim.Img]::Same($prev, $Probe)) { return }
        }
        Copy-Item -LiteralPath $Probe -Destination $prev -Force
    }
    throw "The app did not hold still on screen within $TimeoutSec s. Is the simulator in sleep or always-on display mode?"
}

function ConvertTo-CiqRoundPng([string]$Src, [string]$Dst) {
    [CiqSim.Img]::Mask($Src, $Dst)
}

Export-ModuleMember -Function Get-CiqToolchain, Invoke-CiqBuild, New-CiqScenarioJungle, Get-CiqSimulator,
    Invoke-CiqMenu, Stop-CiqApp, Save-CiqCapture, Start-CiqPrg, Get-CiqStoredSettings, Clear-CiqStoredSettings,
    Test-CiqPixel, Wait-CiqScreen, ConvertTo-CiqRoundPng
