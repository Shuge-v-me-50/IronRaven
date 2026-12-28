[CmdletBinding()]
param(
    [string]$Godot = "",
    [switch]$Render,
    [switch]$Export,
    [switch]$Stress
)
$ErrorActionPreference = "Stop"
$ProjectRoot = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot '..')).Path
if (!$Godot) {
    $installed = Get-Command -Name godot, godot4 -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($installed) { $Godot = $installed.Source }
    elseif (Test-Path -LiteralPath "D:\steam\steamapps\common\Godot Engine\godot.windows.opt.tools.64.exe") {
        $Godot = "D:\steam\steamapps\common\Godot Engine\godot.windows.opt.tools.64.exe"
    }
}
if (!$Godot -or !(Test-Path -LiteralPath $Godot)) {
    throw "Supply the full Godot 4.8 executable path with -Godot."
}
$Godot = (Resolve-Path -LiteralPath $Godot).Path
$LogDir = Join-Path $ProjectRoot '.godot/checks'
New-Item -ItemType Directory -Force -Path $LogDir | Out-Null

function Invoke-IronRavenCheck {
    param(
        [string]$Name, [string[]]$Arguments, [string]$Exe = $Godot,
        [string]$Required = ""
    )
    $watch = [Diagnostics.Stopwatch]::StartNew()
    $output = & $Exe @Arguments 2>&1 | Out-String -Width 260
    $code = $LASTEXITCODE
    $watch.Stop()
    $logPath = Join-Path $LogDir ($Name + ".log")
    $output | Set-Content -LiteralPath $logPath -Encoding utf8
    $summary = ($output -split "`n" | Where-Object { $_ -match "checks|failures|assertions|failed|passed|^INTEGRATION|^CAMPAIGN|^PROGRESS|^CATALOG|^SKILLS|^ALL |^Total|^RESULT" } | Select-Object -Last 1)
    Write-Output ("{0,6:0.00}s    {1,-38} {2}" -f $watch.Elapsed.TotalSeconds, $Name, $summary)
    if ($code -ne 0 -or $output -match "(?im)^(SCRIPT ERROR|ERROR|WARNING):" -or ($Required -and ($output -notmatch $Required))) {
        Write-Output ($output -split "`n" | Select-Object -Last 40)
        throw "Check failed. Read $logPath"
    }
}

$headless = @("--headless", "--audio-driver", "Dummy", "--path", $ProjectRoot)
$graphics = @("--single-window", "--audio-driver", "Dummy", "--rendering-method", "gl_compatibility", "--position", "-8000,-8000", "--path", $ProjectRoot)
Push-Location -LiteralPath $ProjectRoot
try {
    Invoke-IronRavenCheck "Import" ($headless + @("--import"))
    $suite = @(
        "audio/run", "content/catalog_test", "content/progress_test", "content/skills_test",
        "content/campaign_test", "content/camp_test", "content/unit_lab_test", "content/extension_test",
        "content/forge_test", "content/forge_ui_test", "maps/workshop_simulation",
        "combat/run", "combat/ai_trials", "combat/invariant_test", "maps/edit_session_test", "maps/workshop_document",
        "maps/workshop_ranks", "maps/desk_test", "maps/draft_import_test", "maps/drills_test", "combat/rewind_test", "content/camp_expansion", "content/configurable_party",
        "maps/workshop_test", "maps/tilemap_adapter_test", "maps/field_lab_test", "gameplay"
    )
    foreach ($name in $suite) {
        $extra = @()
        if ($name -eq "combat/ai_trials") {
            $extra = @("--", "--journey")
            if ($Stress) { $extra += @("--gear", "--stress") }
        }
        Invoke-IronRavenCheck ($name.Replace('/','_')) ($headless + @("--script", "res://tests/$name.gd", "--quit-after", "2400") + $extra) -Required "\b0 failures|failures=0\b"
    }
    if ($Render) {
        foreach ($size in @("1280x720","1440x810")) {
            Invoke-IronRavenCheck ("Input-" + $size) ($graphics + @("--resolution", $size, "--script","res://tests/gameplay.gd","--quit-after","1800","--","--capture")) -Required "INTEGRATION.*0 failures"
        }
        foreach ($name in @("showcase", "content/camp_test", "content/forge_ui_test", "content/unit_lab_test", "content/extension_test", "maps/field_lab_test", "maps/draft_import_test", "maps/drills_test", "maps/desk_test", "combat/rewind_test", "content/configurable_party", "content/camp_expansion")) {
            $extra = @("--", "--capture")
            if ($name -eq "showcase") { $extra = @("--","home","contracts","camp","workshop","map_ranked","auto_report","unit_list","map_topdown","watch","keep","guide","settings") }
            Invoke-IronRavenCheck ("View-" + $name.Replace('/','_')) ($graphics + @("--resolution","1440x810","--script","res://tests/$name.gd","--quit-after","1800") + $extra)
        }
    }
    if ($Export) {
        $dir = Join-Path $ProjectRoot "build/Windows"
        New-Item -ItemType Directory -Path $dir -Force | Out-Null
        Copy-Item -LiteralPath (Join-Path $ProjectRoot 'docs/licenses/Godot-LICENSE.txt') -Destination $dir
        Copy-Item -LiteralPath (Join-Path $ProjectRoot 'docs/licenses/Godot-COPYRIGHT.txt') -Destination $dir
        $guide = Get-ChildItem -LiteralPath (Join-Path $ProjectRoot "docs") -Filter 'Windows*.txt' -File | Select-Object -First 1
        if ($guide) { Copy-Item -LiteralPath $guide.FullName -Destination (Join-Path $dir "README.txt") }
        $temporary = Join-Path $dir "IronRaven.candidate.exe"
        Invoke-IronRavenCheck "Export" ($headless + @("--export-release", "Windows Desktop", $temporary))
        $bundle = $temporary
        Invoke-IronRavenCheck "Windows-boot" @("--headless","--audio-driver","Dummy","--verbose","--quit-after","15") -Exe $bundle -Required "home.jpg"
        foreach ($name in @("gameplay","combat/invariant_test","combat/rewind_test","content/extension_test","content/configurable_party","content/forge_test","content/forge_ui_test","maps/workshop_simulation","maps/workshop_ranks","maps/drills_test","maps/workshop_document","maps/tilemap_adapter_test")) {
            $runner = Join-Path $ProjectRoot ("tests/" + $name + ".gd")
            Invoke-IronRavenCheck ("Pack-" + $name.Replace('/','_')) @("--headless","--audio-driver","Dummy","--main-pack",$bundle,"--script",$runner,"--quit-after","1200") -Required "0 failures|failures=0"
        }
        $stable = Join-Path $dir 'IronRaven.exe'
        if (Test-Path -LiteralPath $stable) {
            $previous = Join-Path $LogDir 'previous-IronRaven.exe'
            [System.IO.File]::Replace($temporary, $stable, $previous)
        } else {
            Move-Item -LiteralPath $temporary -Destination $stable
        }
    }
    Write-Output "All requested checks passed."
} finally {
    Pop-Location
}
