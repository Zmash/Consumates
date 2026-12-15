# Consumates Companion: runs next to the game and does the two things an add-on cannot.
#   1. Sims every raider with the gear they really wear (WoWSims Forever) and hands the values to the add-on.
#   2. Keeps every add-on up to date whose TOC names a GitHub repository (## X-Update: owner/repo).
# Once:  powershell -ExecutionPolicy Bypass -File Companion.ps1 -Install     Undo: -Uninstall
# It comes with the add-on, so an add-on update also updates this script. Updates need GitHub's "gh", logged in.
param([switch]$Install, [switch]$Uninstall, [switch]$Once, [switch]$NoUpdate, [string]$Root)
$ErrorActionPreference = 'Stop'

$SimVersion = '1.0.63'
$SimHash = '24f615553290b3fc6bc6f78f8846067cbc7cc14cc903ebafaedb8d24bb1d144e'
$PollSeconds = 10
$UpdateHours = 6

if (-not $Root) { $Root = (Resolve-Path "$PSScriptRoot\..\..\..\..").Path } # ..._forever_\Interface\AddOns\Consumates\Companion
$AddOns = "$Root\Interface\AddOns"
$Data = "$Root\ConsumatesCompanion"
$SimExe = "$Data\wowsimcli-$SimVersion.exe"
$Link = "$([Environment]::GetFolderPath('Startup'))\Consumates Companion.lnk"
$Utf8 = New-Object Text.UTF8Encoding $false
if (-not (Test-Path -LiteralPath $AddOns)) { throw "No AddOns folder in $Root" }
New-Item -ItemType Directory -Force $Data | Out-Null

function Log($text) {
    $line = "$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')  $text"
    Write-Host $line
    Add-Content -LiteralPath "$Data\log.txt" $line -Encoding UTF8
}

# Item id -> where WoWSims wants it. Items missing here are simply not scored.
$Items = @{
    13452 = 'elixir', 'elixir_of_the_mongoose'; 9206 = 'elixir', 'elixir_of_greater_strength'
    13454 = 'elixir', 'greater_arcane_elixir'; 9155 = 'elixir', 'arcane_elixir'; 250341 = 'elixir', 'greater_mageblood_elixir'
    12217 = 'extra', 'dragonbreath_chili'; 250070 = 'food', 'bear_bruscitti'; 250072 = 'food', 'swiftstrike_steak'
    3824 = 'mh_imbue', 'shadow_oil'; 12643 = 'mh_imbue', 'dense_weightstone'; 12404 = 'oh_imbue', 'dense_sharpening_stone'
    8928 = 'mh_weapon_imbue', 'instant_poison_vi'; 8985 = 'oh_weapon_imbue', 'deadly_poison_iv'
    13444 = 'resource_pot potions', 'major_mana_potion'; 20520 = 'conjured conjured_items', 'dark_rune'
    13512 = 'flask', 'flask_of_supreme_power'; 274273 = 'flask', 'flask_of_natural_accuracy'; 274274 = 'flask', 'flask_of_natural_aggression'
    274275 = 'flask', 'flask_of_natural_precision'; 274276 = 'flask', 'flask_of_natural_swiftness'
}
$Flasks = 13512, 274273, 274274, 274275, 274276
$Races = @{ Scourge = 'undead'; NightElf = 'night_elf' }

function Get-SimExe {
    if (Test-Path -LiteralPath $SimExe) { return }
    Log "Downloading WoWSims $SimVersion"
    [Net.ServicePointManager]::SecurityProtocol = 'Tls12'
    $zip = "$Data\sim.zip"
    $ProgressPreference = 'SilentlyContinue'
    Invoke-WebRequest -UseBasicParsing "https://github.com/wowsims/forever/releases/download/v$SimVersion/wowsimcli_windows_amd64.zip" -OutFile $zip
    if ((Get-FileHash -LiteralPath $zip -Algorithm SHA256).Hash -ne $SimHash) {
        Remove-Item -LiteralPath $zip
        throw 'The WoWSims download does not match its checksum, not using it'
    }
    Expand-Archive -LiteralPath $zip "$Data\sim" -Force
    Move-Item -LiteralPath (Get-ChildItem "$Data\sim" -Recurse -Filter 'wowsimcli*.exe')[0].FullName $SimExe -Force
    Remove-Item -LiteralPath $zip, "$Data\sim" -Recurse
}

function Invoke-Sim($template, [int[]]$ids) {
    $slots = @{}
    foreach ($id in $ids) {
        if (-not $Items.ContainsKey($id)) { continue }
        foreach ($slot in $Items[$id][0] -split ' ') { $slots[$slot] = @($slots[$slot]) + $Items[$id][1] | Where-Object { $_ } }
    }
    $lines = foreach ($slot in $slots.Keys | Sort-Object) { "  $slot $($slots[$slot] -join ', ')" }
    [IO.File]::WriteAllText("$Data\run.siml", $template.Replace('{{consumables}}', ($lines -join "`n")), $Utf8)
    $ErrorActionPreference = 'Continue' # its warnings on stderr are no failure
    $out = (& $SimExe sim --infile "$Data\run.siml" 2>"$Data\run.err") -join ''
    $ErrorActionPreference = 'Stop'
    if ($out -notmatch '^\{"raidMetrics":\{"dps":\{"avg":([\d.]+)') {
        throw "WoWSims: $($out.Substring(0, [Math]::Min(300, $out.Length))) $(Get-Content -LiteralPath "$Data\run.err" -TotalCount 5)"
    }
    [double]::Parse($Matches[1], [Globalization.CultureInfo]::InvariantCulture)
}

# Export: SIM1;name;spec;race;level;talents;slot=item:enchant:suffix,...;item:normal:cheap,...
function Invoke-Character([string]$export) {
    $null, $name, $spec, $race, $null, $talents, $gear, $list = $export -split ';'
    $file = "$PSScriptRoot\$spec.siml"
    if (-not (Test-Path -LiteralPath $file)) { return $null } # healers: nothing to score
    $raceName = if ($Races[$race]) { $Races[$race] } else { $race.ToLower() }
    $rows = foreach ($g in $gear -split ',') {
        $slot, $spec_ = $g -split '='
        $id, $enchant, $suffix = $spec_ -split ':'
        $json = "{`"id`":$id" + $(if ($enchant -ne '0') { ",`"enchant`":$enchant" }) + $(if ($suffix -ne '0') { ",`"randomSuffix`":$suffix" }) + '}'
        "  $slot ``$json``"
    }
    $template = [IO.File]::ReadAllText($file).Replace('{{gear}}', ($rows -join "`n")).Replace('{{race}}', $raceName).Replace('{{talents}}', $talents)
    $normal = @(); $cheap = @()
    foreach ($e in $list -split ',') {
        [int]$id, [int]$n, [int]$c = $e -split ':'
        if ($n) { $normal += $id }
        if ($c) { $cheap += $id }
    }
    Log "Simming $name ($spec)"
    $dps = @{}
    $base = Invoke-Sim $template @()
    $full = Invoke-Sim $template $normal
    $less = Invoke-Sim $template $cheap
    # an item is worth what the full list loses without it
    foreach ($id in $normal | Where-Object { $Items.ContainsKey($_) }) { $dps[$id] = $full - (Invoke-Sim $template @($normal | Where-Object { $_ -ne $id })) }
    foreach ($id in $cheap | Where-Object { $_ -notin $normal -and $Items.ContainsKey($_) }) { $dps[$id] = $less - (Invoke-Sim $template @($cheap | Where-Object { $_ -ne $id })) }
    $best = 0
    foreach ($id in $Flasks) {
        $dps[$id] = (Invoke-Sim $template @($normal + $id)) - $full
        $best = [Math]::Max($best, $dps[$id])
    }
    $f = { param($n) ([double]$n).ToString('0.0', [Globalization.CultureInfo]::InvariantCulture) }
    $values = foreach ($id in $dps.Keys | Sort-Object) { "[$id] = $(& $f $dps[$id])" }
    Log "Done: $name, $(& $f $base) DPS without, $(& $f ($full + $best)) with everything"
    "`t[`"$name|$spec`"] = { export = `"$export`", version = `"$SimVersion`", base = $(& $f $base), Normal = $(& $f ($full + $best)), Cheap = $(& $f $less), dps = { $($values -join ', ') } },"
}

$Export = '\["sim"\] = "(SIM1;[^;"\\|]+;[A-Z]+;[A-Za-z]+;\d+;[\d-]*;[a-z0-9_=:,]+;[\d:,]+)"'
$script:results = @{} # "name|spec" -> line of Data.lua
$script:failed = @{}

function Read-Results {
    $file = "$AddOns\Consumates_Sim\Data.lua"
    if (-not (Test-Path -LiteralPath $file)) { return }
    foreach ($line in [IO.File]::ReadAllLines($file)) {
        if ($line -match '^\t\["([^"]+)"\]') { $script:results[$Matches[1]] = $line }
    }
}

function Write-Results {
    $dir = "$AddOns\Consumates_Sim"
    New-Item -ItemType Directory -Force $dir | Out-Null
    $toc = "## Interface: 16001`n## Title: Consumates Sim values`n## Notes: Written by the Consumates Companion.`n## Version: $SimVersion`n`nData.lua`n"
    [IO.File]::WriteAllText("$dir\Consumates_Sim.toc", $toc, $Utf8)
    $lines = $script:results.Keys | Sort-Object | ForEach-Object { $script:results[$_] }
    [IO.File]::WriteAllText("$dir\Data.lua", "ConsumatesSim = {`n$($lines -join "`n")`n}`n", $Utf8)
}

function Update-Sims {
    foreach ($file in Get-ChildItem "$Root\WTF\Account\*\SavedVariables\Consumates.lua" -ErrorAction SilentlyContinue) {
        foreach ($m in [regex]::Matches([IO.File]::ReadAllText($file.FullName), $Export)) {
            $export = $m.Groups[1].Value
            $parts = $export -split ';'
            $key = "$($parts[1])|$($parts[2])"
            $known = $script:results[$key]
            if ($script:failed[$export] -or ($known -and $known.Contains("export = `"$export`", version = `"$SimVersion`""))) { continue }
            try {
                Get-SimExe
                $line = Invoke-Character $export
                if ($line) { $script:results[$key] = $line; Write-Results } else { $script:failed[$export] = $true }
            } catch {
                $script:failed[$export] = $true # tried again when the gear changes or the companion restarts
                Log "Sim failed for ${key}: $_"
            }
        }
    }
}

function Get-TocField($folder, $field) {
    $toc = "$AddOns\$folder\$folder.toc"
    if (Test-Path -LiteralPath $toc) {
        $m = Select-String -LiteralPath $toc -Pattern "^## ${field}:\s*(.+)$" | Select-Object -First 1
        if ($m) { return $m.Matches[0].Groups[1].Value.Trim() }
    }
}

# Unpacks a release over an installed add-on. Returns $false when the ZIP is not what it should be.
function Install-Release($zip, $addon, $version) {
    $ErrorActionPreference = 'Stop'
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $archive = [IO.Compression.ZipFile]::OpenRead($zip)
    try { $names = @($archive.Entries | ForEach-Object { $_.FullName.Replace('\', '/') }) } finally { $archive.Dispose() }
    $bad = $names | Where-Object { $_ -match '(^|/)\.\.(/|$)|:' -or $_ -notmatch "^$([regex]::Escape($addon))(_[A-Za-z0-9]+)?/" }
    if ($bad -or "$addon/$addon.toc" -notin $names) { Log "$addon ${version}: unexpected files in the ZIP, skipped"; return $false }
    $new = "$Data\new"
    if (Test-Path -LiteralPath $new) { Remove-Item -LiteralPath $new -Recurse -Force }
    Expand-Archive -LiteralPath $zip $new
    foreach ($folder in Get-ChildItem -LiteralPath $new -Directory) {
        $target = "$AddOns\$($folder.Name)"
        $backup = "$Data\backup\$($folder.Name)"
        if (Test-Path -LiteralPath $backup) { Remove-Item -LiteralPath $backup -Recurse -Force }
        if (Test-Path -LiteralPath $target) {
            New-Item -ItemType Directory -Force "$Data\backup" | Out-Null
            Copy-Item -LiteralPath $target $backup -Recurse
        }
        New-Item -ItemType Directory -Force $target | Out-Null
        try { Copy-Item "$($folder.FullName)\*" $target -Recurse -Force } catch {
            if (Test-Path -LiteralPath $backup) { Copy-Item "$backup\*" $target -Recurse -Force }
            throw
        }
        # files the new version no longer has
        Get-ChildItem -LiteralPath $target -Recurse -File | Where-Object { -not (Test-Path -LiteralPath ($folder.FullName + $_.FullName.Substring($target.Length))) } |
            Remove-Item -Force
    }
    Log "$addon updated to $version, /reload loads it"
    return $true
}

function Update-AddOns {
    if (-not (Get-Command gh -ErrorAction SilentlyContinue)) { return Log 'No updates: GitHub CLI "gh" is missing (winget install GitHub.cli, then gh auth login)' }
    $ErrorActionPreference = 'Continue'
    foreach ($dir in Get-ChildItem -LiteralPath $AddOns -Directory) {
        $addon = $dir.Name
        $repo = Get-TocField $addon 'X-Update'
        if ($repo -notmatch '^[\w.-]+/[\w.-]+$') { continue }
        $tag = gh release view -R $repo --json tagName --jq .tagName 2>$null
        $have = Get-TocField $addon 'Version'
        if ($LASTEXITCODE -or $tag -notmatch '^v?(\d+(\.\d+)+)$') { Log "${addon}: no release readable at $repo"; continue }
        $version = $Matches[1]
        if ([version]$version -le [version]$have) { continue } # never back to an older one
        $down = "$Data\download"
        if (Test-Path -LiteralPath $down) { Remove-Item -LiteralPath $down -Recurse -Force }
        gh release download $tag -R $repo -p "$addon-*.zip" -D $down 2>$null
        $zip = Get-ChildItem $down -Filter *.zip -ErrorAction SilentlyContinue | Select-Object -First 1
        if (-not $zip) { Log "$addon ${version}: the release has no $addon ZIP"; continue }
        try { if ((Install-Release $zip.FullName $addon $version) -and $addon -eq 'Consumates') { $script:restart = $true } } catch { Log "$addon ${version}: $_" }
    }
}

if ($Uninstall) {
    if (Test-Path -LiteralPath $Link) { Remove-Item -LiteralPath $Link }
    Log 'No longer starts with Windows'
    return
}
$arguments = "-NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File `"$PSCommandPath`""
if ($Install) {
    if (-not (Test-Path -LiteralPath "$AddOns\Consumates_Sim")) { Write-Results }
    Get-SimExe
    $shortcut = (New-Object -ComObject WScript.Shell).CreateShortcut($Link)
    $shortcut.TargetPath = 'powershell.exe'
    $shortcut.Arguments = $arguments
    $shortcut.WindowStyle = 7
    $shortcut.Save()
    Start-Process powershell.exe $arguments -WindowStyle Hidden
    Log 'Installed. It runs now and starts with Windows.'
    return
}

$single = New-Object Threading.Mutex $false, 'ConsumatesCompanion'
try { $mine = $single.WaitOne(15000) } catch [Threading.AbandonedMutexException] { $mine = $true }
if (-not $mine) { return Log 'Already running' }
(Get-Process -Id $PID).PriorityClass = 'BelowNormal' # the game comes first, WoWSims inherits this
try {
    Read-Results
    $script:restart = $false
    $nextUpdate = Get-Date
    while ($true) {
        try {
            if (-not $NoUpdate -and (Get-Date) -ge $nextUpdate) {
                $nextUpdate = (Get-Date).AddHours($UpdateHours)
                Update-AddOns
                if ($script:restart -and -not $Once) { Start-Process powershell.exe $arguments -WindowStyle Hidden; break } # the new script takes over
            }
            Update-Sims
        } catch { Log "Error: $_" }
        if ($Once) { break }
        Start-Sleep -Seconds $PollSeconds
    }
} finally { $single.ReleaseMutex() }
