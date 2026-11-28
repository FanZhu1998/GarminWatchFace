<#
.SYNOPSIS
  Regenerates the companion app's README images from the real app running in the Connect IQ simulator.

.DESCRIPTION
  For each scene in $scenes below this script:
    1. builds the app with preview/preview.jungle layered on top, plus the scene's setting overrides
       (preview/scenarios/<folder>/properties.xml). A preview build runs the app to the scene's
       moment (previewAtMs) and stops there: no timer, no vibration and no storage, so every capture
       of a scene is the same image;
    2. kills the app running in the simulator and deletes the simulator's stored settings for this
       app (the simulator keeps stored values over a new build's defaults), then loads the build and
       waits until two captures in a row show the page color at the probe point and match exactly;
    3. saves the simulator's own screen capture (exact device pixels, e.g. 416 x 416);
    4. masks it to the round display with an anti-aliased edge and writes it to docs/.
  When it finishes (or fails) it kills the app and clears this app's stored simulator settings
  again. FanFace's stored settings are never touched.

  Windows only; the simulator helpers are in tools/preview/CiqSim.psm1. A Save dialog opens every
  few seconds while the script waits, so leave the simulator alone during a run. If a future SDK
  renames the menus, capture by hand with File > Save Screen Capture and pass the PNG to -MaskOnly.

.EXAMPLE
  powershell -NoProfile -ExecutionPolicy Bypass -File companion/preview/Capture-Previews.ps1
  powershell -NoProfile -ExecutionPolicy Bypass -File companion/preview/Capture-Previews.ps1 -Key C:\keys\developer_key
  powershell -NoProfile -ExecutionPolicy Bypass -File companion/preview/Capture-Previews.ps1 -MaskOnly shot.png
#>
[CmdletBinding()]
param(
    [string]$Key = "",                  # developer key (DER); default: monkeyC.developerKeyPath in VS Code settings
    [string]$Java = "",                 # java.exe; default: monkeyC.javaPath, then JAVA_HOME, then PATH
    [string]$Device = "epix2pro47mm",
    [string]$OutDir = "",               # default: <repo>/docs
    [string]$Prefix = "companion-v1",   # bump (and update the README image links) when images change,
                                        # so GitHub's image cache serves the new ones
    [int]$TimeoutSec = 60,              # how long to wait for a loaded build to hold still on screen
    [string]$MaskOnly = ""              # mask an existing raw capture (PNG path) to <name>.round.png and exit
)

$ErrorActionPreference = "Stop"
$here = Split-Path -Parent $MyInvocation.MyCommand.Path          # companion/preview
$project = (Resolve-Path (Join-Path $here "..")).Path            # companion
$repo = (Resolve-Path (Join-Path $here "..\..")).Path
Import-Module (Join-Path $repo "tools\preview\CiqSim.psm1") -Force

# Scene name -> folders under preview/scenarios whose properties.xml override setting defaults. The
# output file is <Prefix>.png for the first scene (the README hero) and <Prefix>-<name>.png for the
# rest. Dark's session draws a black screen, so it has no image.
$scenes = [ordered]@{
    "breathe" = @()            # Breathe, 2.6 s into a breath in (previewAtMs in preview/resources)
    "start"   = @("start")     # the start card for Breathe
    "left"    = @("left")      # Brief, breathing out, with the time-left arc on
    "note"    = @("note")      # Note, showing its second word
    "sit"     = @("sit")       # Sit after twelve minutes, no caption
}
# This app's stored simulator settings are the .SET files naming both keys (FanFace has neither).
$keys = @("modesShown", "exhaleTaps")

if ($MaskOnly) {
    $src = (Resolve-Path -LiteralPath $MaskOnly).Path     # relative to the PowerShell location
    $dst = [System.IO.Path]::ChangeExtension($src, ".round.png")
    ConvertTo-CiqRoundPng $src $dst
    Write-Host "masked $dst"
    exit 0
}

if ($OutDir) { $OutDir = $PSCmdlet.GetUnresolvedProviderPathFromPSPath($OutDir) } else { $OutDir = Join-Path $repo "docs" }
New-Item -ItemType Directory -Force -Path $OutDir | Out-Null
$tool = Get-CiqToolchain -SettingsFolders @($project, $repo) -Key $Key -Java $Java
$work = Join-Path $project "bin\preview"
New-Item -ItemType Directory -Force -Path $work | Out-Null

# In every scene the probe point (0.1 W, 0.5 H) shows the page: it lies outside the breath ring and
# inside the outer time circle. The page color comes from devices.json (shared with RealSizePreview).
$devices = Get-Content (Join-Path $repo "tools\preview\devices.json") -Raw | ConvertFrom-Json
$geo = if ($devices.$Device) { $devices.$Device } else { $devices.default }
$page = [System.Drawing.ColorTranslator]::FromHtml($geo.pageColor)

# ---------------------------------------------------------------------------------------------
# 1. Build one PRG per scene. The companion- prefix keeps them apart from the face's builds in the
#    simulator's app storage.
# ---------------------------------------------------------------------------------------------
foreach ($name in $scenes.Keys) {
    New-CiqScenarioJungle -Path (Join-Path $work "companion-$name.jungle") -Folders $scenes[$name] `
        -Root (Join-Path $here "scenarios") -Prefix "../../preview/scenarios/"
    Write-Host "build $name"
    Invoke-CiqBuild -Tool $tool -ProjectDir $project -Out (Join-Path $work "companion-$name.prg") -Device $Device `
        -Jungles "monkey.jungle;barrels.jungle;preview/preview.jungle;bin/preview/companion-$name.jungle"
}

# ---------------------------------------------------------------------------------------------
# 2-4. Load each build into the simulator, wait for a still frame, capture, mask
# ---------------------------------------------------------------------------------------------
$sim = $null
try {
    $names = @($scenes.Keys)
    for ($i = 0; $i -lt $names.Count; $i++) {
        $name = $names[$i]
        $sim = Get-CiqSimulator -Tool $tool -WorkDir $work
        Stop-CiqApp $sim                                # the previous build must be gone before we wait for this one
        Clear-CiqStoredSettings $keys                   # so this scene's setting defaults apply
        $err = Join-Path $work "companion-$name.monkeydo.err"
        $md = Start-CiqPrg -Tool $tool -Prg @((Join-Path $work "companion-$name.prg")) -Device $Device -ErrLog $err
        Wait-CiqScreen -Sim $sim -Proc $md -Probe (Join-Path $work "companion-$name.probe.png") -ErrLog $err `
            -X 0.1 -Y 0.5 -Color $page -TimeoutSec $TimeoutSec -Stable
        if ((Get-CiqStoredSettings $keys).Count -eq 0) {
            Write-Warning "No settings for this app found in the simulator's storage; it may store them elsewhere, so this scene's setting defaults may not have applied."
        }
        $raw = Join-Path $work "companion-$name.raw.png"
        Save-CiqCapture $sim $raw
        $file = if ($i -eq 0) { "$Prefix.png" } else { "$Prefix-$name.png" }
        $dst = Join-Path $OutDir $file
        ConvertTo-CiqRoundPng $raw $dst
        Write-Host "wrote $dst"
    }
} finally {
    # Leave the simulator as the app's real defaults would: nothing running, no stored scene settings.
    if ($sim) { try { Stop-CiqApp $sim } catch { Write-Warning "could not stop the simulator's app: $_" } }
    Clear-CiqStoredSettings $keys
}
