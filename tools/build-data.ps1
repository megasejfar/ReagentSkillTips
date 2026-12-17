<#
    Bygger Data.lua til Reagent Skill Tips ud fra LibProfessionDB's Forever-data.

    Kør det igen, når LibProfessionDB er blevet opdateret:

        powershell -NoProfile -ExecutionPolicy Bypass -File tools\build-data.ps1

    Scriptet læser kun den installerede ProfessionDB-mappe og skriver kun Data.lua.
    Det tager kun de felter med, som addonet bruger, og stopper med en fejl, hvis
    dataformatet ikke er som forventet, i stedet for at skrive en halv fil.

    Den gule og den grå grænse tages fra Forevers egne klientdata
    (SkillLineAbility.csv fra wago.tools), da LibProfessionDB har dem forkert for
    nogle opskrifter. Som standard bruges det build, spillet kører (fra WoW-mappens
    .build.info), så tallene passer til den Forever-version, man spiller.

    Det item, en opskrift laver, og hvor mange den laver, tages fra Forevers
    SpellEffect.csv (effekt 24 = create item) i samme mappe. LibProfessionDB's
    craftedItemId skal passe med den.

    Reagenserne tages fra Forevers SpellReagents.csv i samme mappe (spillets
    build), så de passer, selv om LibProfessionDB er fra et ældre build.
    LibProfessionDB's reagenser var identiske med SpellReagents for alle 2.480
    opskrifter i build 1.60.1.71346. Mangler en opskrift i SpellReagents,
    bruges LibProfessionDB's.
#>
param(
    # Mappen med LibProfessionDB (mappen hedder ProfessionDB)
    [string]$ProfessionDB = "C:\Program Files (x86)\World of Warcraft\_forever_\Interface\AddOns\ProfessionDB",
    # Forever-build for klientdataene (standard: spillets build fra .build.info)
    [string]$ClientBuild = "",
    # Mappen med SkillLineAbility.csv (standard: ..\wago-<ClientBuild> ved siden af repoet)
    [string]$Wago = "",
    # Filen der skrives
    [string]$Out = (Join-Path (Split-Path $PSScriptRoot -Parent) "Data.lua")
)

$ErrorActionPreference = "Stop"
Set-StrictMode -Version 2

# skillLine-id og datafilens navn for hver profession i Forever
$professions = @(
    @{ Id = 129; File = "Firstaid" }
    @{ Id = 164; File = "Blacksmithing" }
    @{ Id = 165; File = "Leatherworking" }
    @{ Id = 171; File = "Alchemy" }
    @{ Id = 185; File = "Cooking" }
    @{ Id = 186; File = "Mining" }
    @{ Id = 197; File = "Tailoring" }
    @{ Id = 202; File = "Engineering" }
    @{ Id = 333; File = "Enchanting" }
    @{ Id = 356; File = "Fishing" }
)

$utf8 = New-Object System.Text.UTF8Encoding($false)
$Out = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Out)

function Read-Lines([string]$path) {
    if (-not (Test-Path -LiteralPath $path)) { throw "Filen findes ikke: $path" }
    return [IO.File]::ReadAllLines($path, $utf8)
}

# Læser lib:LoadCore(...) og lib:LoadBorrowed("requiredSkill", ...) fra en _core-fil
function Read-Core([int]$profId, [string]$path) {
    $recipes  = New-Object 'System.Collections.Generic.SortedDictionary[int,object]'
    $borrowed = New-Object 'System.Collections.Generic.HashSet[int]'
    $build = $null; $count = $null
    $state = "outside"          # outside -> core -> done
    $cur = $null; $field = $null; $lineNo = 0

    foreach ($line in (Read-Lines $path)) {
        $lineNo++
        $where = "$path, linje $lineNo"

        if ($state -ne "core") {
            if ($line -match '^-- build (\S+) - (\d+) recipes$') {
                $build = $Matches[1]; $count = [int]$Matches[2]
            } elseif ($line -match "^lib:LoadCore\($profId, \{$") {
                if ($state -eq "done") { throw "Mere end et LoadCore-kald ($where)" }
                $state = "core"
            } elseif ($line -match '^lib:LoadBorrowed\("requiredSkill", "\w+", \{([\d,]*)\}\)$') {
                foreach ($s in $Matches[1].Split(',')) { if ($s) { [void]$borrowed.Add([int]$s) } }
            }
            continue
        }

        # Inde i en indlejret tabel i en opskrift
        if ($field) {
            if ($line -match '^\t\t\t\},?$') {
                $field = $null
            } elseif ($field -eq "difficulty") {
                if ($line -match '^\t\t\t\t(\d+),$') { $cur.D.Add([int]$Matches[1]) }
                else { throw "Uventet linje i difficulty ($where): $line" }
            } elseif ($field -eq "reagents") {
                if ($line -match '^\t\t\t\t\[(\d+)\] = (\d+),$') { $cur.R[[int]$Matches[1]] = [int]$Matches[2] }
                else { throw "Uventet linje i reagents ($where): $line" }
            }
            # Andre indlejrede tabeller (stats o.l.) bruges ikke
            continue
        }

        if ($line -match '^\s*\}\)$') { $state = "done"; continue }

        if ($line -match '^\t\t\[(\d+)\] = \{$') {
            $id = [int]$Matches[1]
            if ($recipes.ContainsKey($id)) { throw "Opskrift $id findes to gange ($where)" }
            $cur = [pscustomobject]@{
                D = New-Object 'System.Collections.Generic.List[int]'
                Q = $null
                R = New-Object 'System.Collections.Generic.SortedDictionary[int,int]'
                N = $null
                P = $null
            }
            $recipes[$id] = $cur
            continue
        }
        if ($line -match '^\t\t\},?$') { $cur = $null; continue }
        if ($null -eq $cur) { throw "Uventet linje uden for en opskrift ($where): $line" }

        if ($line -match '^\t\t\t\["(\w+)"\] = \{$') { $field = $Matches[1]; continue }
        if ($line -match '^\t\t\t\["requiredSkill"\] = (\d+),$') { $cur.Q = [int]$Matches[1]; continue }
        if ($line -match '^\t\t\t\["craftedItemId"\] = (\d+),$') { $cur.P = [int]$Matches[1]; continue }
        # Felter der ikke bruges (teaches, itemId, tomme tabeller ...)
        if ($line -match '^\t\t\t\["\w+"\] = (\{\}|-?\d+|"[^"]*"|true|false),$') { continue }
        throw "Uventet linje ($where): $line"
    }

    if ($state -ne "done") { throw "Fandt ikke en hel LoadCore-blok i $path" }
    if ($null -eq $count) { throw "Fandt ikke linjen '-- build ... recipes' i $path" }
    if ($recipes.Count -ne $count) { throw "$path siger $count opskrifter, men $($recipes.Count) blev læst" }
    foreach ($kv in $recipes.GetEnumerator()) {
        if ($kv.Value.D.Count -ne 4) { throw "Opskrift $($kv.Key) i $path har $($kv.Value.D.Count) skill-grænser, ikke 4" }
    }
    return @{ Recipes = $recipes; Borrowed = $borrowed; Build = $build }
}

# Læser de engelske navne fra lib:LoadNames(...). Navne uden en opskrift
# springes over, ligesom biblioteket selv gør.
function Read-Names([int]$profId, [string]$path, $recipes) {
    $state = "outside"; $id = $null
    foreach ($line in (Read-Lines $path)) {
        if ($state -eq "outside") {
            if ($line -match "^lib:LoadNames\($profId, \{$") { $state = "names" }
            continue
        }
        if ($state -eq "done") { continue }
        if ($line -match '^\s*\}\)$') { $state = "done"; continue }
        if ($line -match '^\t\t\[(\d+)\] = \{$') { $id = [int]$Matches[1]; continue }
        # Navnet er allerede en gyldig Lua-streng og bruges, som det står
        if ($line -match '^\t\t\t\["name"\] = "((?:[^"\\]|\\.)*)",$') {
            if ($null -ne $id -and $recipes.ContainsKey($id)) { $recipes[$id].N = $Matches[1] }
        }
    }
    if ($state -ne "done") { throw "Fandt ikke en hel LoadNames-blok i $path" }
}

# --- Læs alle professions --------------------------------------------------

$libVersion = $null
foreach ($l in (Read-Lines (Join-Path $ProfessionDB "ProfessionDB_Camelot.toc"))) {
    if ($l -match '^## Version:\s*(.+)$') { $libVersion = $Matches[1].Trim() }
}
if (-not $libVersion) { throw "Fandt ikke '## Version:' i ProfessionDB_Camelot.toc" }

$all = @(); $builds = @{}
foreach ($p in $professions) {
    $core = Read-Core $p.Id (Join-Path $ProfessionDB "Data\Forever\_core\$($p.File).lua")
    Read-Names $p.Id (Join-Path $ProfessionDB "Data\Forever\enUS\$($p.File).lua") $core.Recipes
    $builds[$core.Build] = $true
    $all += @{ Id = $p.Id; File = $p.File; Core = $core }
}
if ($builds.Count -ne 1) { throw "Datafilerne er fra forskellige builds: $($builds.Keys -join ', ')" }
$build = @($builds.Keys)[0]
$source = "LibProfessionDB $libVersion, Forever build $build"

# --- Forevers egne skill-grænser (SkillLineAbility) --------------------------
# TrivialSkillLineRankLow er den gule grænse og TrivialSkillLineRankHigh den grå
# (bekræftet i spillet med opskrifterne nedenfor). Grøn er midten.

if (-not $ClientBuild) {
    # WoW-mappen er fire niveauer over ProfessionDB (AddOns, Interface, _forever_, World of Warcraft)
    $wowDir = $ProfessionDB
    for ($i = 0; $i -lt 4; $i++) { $wowDir = Split-Path $wowDir -Parent }
    $buildInfo = Join-Path $wowDir ".build.info"
    if (Test-Path -LiteralPath $buildInfo) {
        $biLines = @(Get-Content -LiteralPath $buildInfo)
        $hdr = @($biLines[0].Split('|') | ForEach-Object { $_.Split('!')[0] })
        $pi = [array]::IndexOf($hdr, "Product"); $vi = [array]::IndexOf($hdr, "Version")
        foreach ($l in ($biLines | Select-Object -Skip 1)) {
            $f = $l.Split('|')
            if ($pi -ge 0 -and $vi -ge 0 -and $f.Count -gt [Math]::Max($pi, $vi) -and $f[$pi] -eq "wowf") { $ClientBuild = $f[$vi] }
        }
    }
    if (-not $ClientBuild) { $ClientBuild = $build }
}
if (-not $Wago) { $Wago = Join-Path (Split-Path (Split-Path $PSScriptRoot -Parent) -Parent) "wago-$ClientBuild" }
$slaPath = Join-Path $Wago "SkillLineAbility.csv"
if (-not (Test-Path -LiteralPath $slaPath)) {
    throw "Mangler $slaPath. Hent SkillLineAbility som CSV fra wago.tools for build $ClientBuild."
}
$source = "$source; skill levels from Forever client build $ClientBuild"
$clientTiers = @{}   # "skillLine:spell" -> @(gul, grå)
foreach ($row in (Import-Csv -LiteralPath $slaPath -Encoding UTF8)) {
    $low = [int]$row.TrivialSkillLineRankLow; $high = [int]$row.TrivialSkillLineRankHigh
    if ($low -gt 0 -and $high -ge $low) { $clientTiers["$($row.SkillLine):$($row.Spell)"] = @($low, $high) }
}
foreach ($check in @(@(129, 7929, 180, 240, "Heavy Silk Bandage"), @(129, 7928, 150, 210, "Silk Bandage"), @(197, 3839, 110, 120, "Bolt of Silk Cloth"))) {
    $t = $clientTiers["$($check[0]):$($check[1])"]
    if (-not $t -or $t[0] -ne $check[2] -or $t[1] -ne $check[3]) {
        throw "Krydstjek fejlede: $($check[4]) skal være gul $($check[2]) / grå $($check[3]) i $slaPath (build $ClientBuild)."
    }
}

# --- Det item, opskriften laver, og antallet (SpellEffect) --------------------
# Effekt 24 (create item): EffectItemType er itemet og EffectBasePointsF antallet
# (0 betyder 1). Variance > 0 betyder, at antallet varierer omkring tallet.

$sePath = Join-Path $Wago "SpellEffect.csv"
if (-not (Test-Path -LiteralPath $sePath)) {
    throw "Mangler $sePath. Hent SpellEffect som CSV fra wago.tools for build $ClientBuild."
}
$creates = @{}   # spell -> liste af @(item, antal, varierer)
foreach ($row in (Import-Csv -LiteralPath $sePath -Encoding UTF8)) {
    if ($row.Effect -ne '24' -or $row.DifficultyID -ne '0') { continue }
    $item = [int]$row.EffectItemType
    if ($item -le 0) { continue }
    $n = [int][math]::Round([double]::Parse($row.EffectBasePointsF, [Globalization.CultureInfo]::InvariantCulture))
    if ($n -lt 1) { $n = 1 }
    $varies = [double]::Parse($row.Variance, [Globalization.CultureInfo]::InvariantCulture) -gt 0
    $spell = [int]$row.SpellID
    if (-not $creates.ContainsKey($spell)) { $creates[$spell] = New-Object 'System.Collections.Generic.List[object]' }
    $creates[$spell].Add(@($item, $n, $varies))
}

# Finder opskriftens item: LibProfessionDB's craftedItemId skal være en af
# opskriftens create item-effekter. Mangler craftedItemId, bruges effekten,
# hvis der kun er én.
function Get-Product([int]$spell, $recipe) {
    $list = $creates[$spell]
    if ($recipe.P) {
        if (-not $list) { return @($recipe.P, 1, $false) }
        foreach ($c in $list) { if ($c[0] -eq $recipe.P) { return $c } }
        throw "Opskrift ${spell}: LibProfessionDB siger item $($recipe.P), men SpellEffect siger $(($list | ForEach-Object { $_[0] }) -join '/')."
    }
    if ($list -and $list.Count -eq 1) { return $list[0] }
    return $null
}

foreach ($check in @(@(171, 3452, 3827, 1, "Mana Potion"), @(129, 7929, 6451, 1, "Heavy Silk Bandage"), @(202, 19800, 15997, 200, "Thorium Shells"), @(202, 3931, 4365, 2, "Coarse Dynamite"))) {
    $p = $all | Where-Object { $_.Id -eq $check[0] } | Select-Object -First 1
    $rec = $null
    if ($p -and $p.Core.Recipes.ContainsKey([int]$check[1])) { $rec = $p.Core.Recipes[[int]$check[1]] }
    $prod = if ($rec) { Get-Product $check[1] $rec } else { $null }
    if (-not $prod -or $prod[0] -ne $check[2] -or $prod[1] -ne $check[3]) {
        throw "Krydstjek fejlede: $($check[4]) skal lave $($check[3]) x item $($check[2]) i $sePath (build $ClientBuild)."
    }
}
$source = "$source; crafted items from client build $ClientBuild"

# --- Reagenserne (SpellReagents) ----------------------------------------------

$srPath = Join-Path $Wago "SpellReagents.csv"
if (-not (Test-Path -LiteralPath $srPath)) {
    throw "Mangler $srPath. Hent SpellReagents som CSV fra wago.tools for build $ClientBuild."
}
$clientReagents = @{}   # spell -> SortedDictionary[item, antal]
foreach ($row in (Import-Csv -LiteralPath $srPath -Encoding UTF8)) {
    $list = New-Object 'System.Collections.Generic.SortedDictionary[int,int]'
    for ($i = 0; $i -lt 8; $i++) {
        $item = [int]$row."Reagent_$i"; $count = [int]$row."ReagentCount_$i"
        if ($item -gt 0 -and $count -gt 0) { $list[$item] = $count }
    }
    if ($list.Count -gt 0) { $clientReagents[[int]$row.SpellID] = $list }
}
foreach ($check in @(@(7929, "4306=2", "Heavy Silk Bandage"), @(3452, "3356=1,3372=1,3820=1", "Mana Potion"))) {
    $got = $clientReagents[[int]$check[0]]
    $txt = if ($got) { ($got.GetEnumerator() | ForEach-Object { "$($_.Key)=$($_.Value)" }) -join "," } else { "" }
    if ($txt -ne $check[1]) { throw "Krydstjek fejlede: $($check[2]) skal have reagenserne $($check[1]) i $srPath, men har '$txt'." }
}
$source = "$source; reagents from client build $ClientBuild"

# --- Krav lånt fra en "tvilling" -----------------------------------------------
# Forever har genudgivet nogle opskrifter under nye id'er (fx Obsidian, Icebane
# og Sylvan), og de nye versioner har intet krav i data. Har en anden opskrift i
# samme profession samme navn og samme gul/grå (Forevers klientdata) og et kendt
# krav, lånes det: b=true, så det vises med * (ikke bekræftet for den nye version).

$twinKnown = @{}
foreach ($p in $all) {
    foreach ($kv in $p.Core.Recipes.GetEnumerator()) {
        $r = $kv.Value; $ct = $clientTiers["$($p.Id):$($kv.Key)"]
        if ($r.N -and $ct -and $null -ne $r.Q -and -not $p.Core.Borrowed.Contains($kv.Key)) {
            $twinKnown["$($p.Id)|$($r.N)|$($ct[0])/$($ct[1])"] = $r.Q
        }
    }
}
$twinCount = 0
foreach ($p in $all) {
    foreach ($kv in $p.Core.Recipes.GetEnumerator()) {
        $r = $kv.Value; $ct = $clientTiers["$($p.Id):$($kv.Key)"]
        if (-not $r.N -or -not $ct) { continue }
        if ($null -ne $r.Q -and -not $p.Core.Borrowed.Contains($kv.Key)) { continue }
        $twinQ = $twinKnown["$($p.Id)|$($r.N)|$($ct[0])/$($ct[1])"]
        if ($null -eq $twinQ) { continue }
        $r.Q = $twinQ
        [void]$p.Core.Borrowed.Add($kv.Key)
        $twinCount++
    }
}
$bsCore = ($all | Where-Object { $_.Id -eq 164 } | Select-Object -First 1).Core
if (-not $bsCore.Recipes.ContainsKey(1214257) -or $bsCore.Recipes[1214257].Q -ne 300 -or -not $bsCore.Borrowed.Contains(1214257)) {
    throw "Krydstjek fejlede: Black Grasp of the Destroyer (1214257) skal låne kravet 300 fra 27589."
}

# --- Skriv Data.lua ---------------------------------------------------------

$sb = New-Object System.Text.StringBuilder
function W([string]$s) { [void]$sb.Append($s).Append("`n") }

W "-- Reagent Skill Tips - recipe data for WoW: Forever"
W "--"
W "-- GENERATED by tools/build-data.ps1 from $source."
W "-- Do not edit this file by hand. Run the script again instead."
W "--"
W "-- One line per recipe, keyed by the recipe's spell ID:"
W "--   n = English name (only used if the game cannot look up the name)"
W "--   d = { orange, yellow, green, grey } skill levels from LibProfessionDB"
W "--   c = { yellow, grey } from WoW: Forever's own client data (SkillLineAbility,"
W "--       build $ClientBuild); green is halfway. Used instead of d when present."
W "--   q = required skill (missing when unknown)"
W "--   b = true when q is borrowed (from Vanilla, or from a recipe with the same"
W "--       name and skill levels) and not confirmed for Forever"
W "--   r = { [itemID] = count } reagents (from WoW: Forever's SpellReagents, build $ClientBuild)"
W "--   p = itemID of the item the recipe makes (from WoW: Forever's SpellEffect)"
W "--   m = how many items one craft makes (missing when 1)"
W "--   a = true when that number varies (m is the average)"
W "--"
W "-- The recipe data comes from LibProfessionDB, used under its license:"
W "--"
foreach ($l in (Read-Lines (Join-Path $ProfessionDB "LICENSE"))) { W (("-- " + $l).TrimEnd()) }
W ""
W "local _, ns = ..."
W "ns.dataSource = `"$source`""
W "local R = {}"
W "ns.recipes = R"

$total = 0; $totalBorrowed = 0; $noName = 0; $withClient = 0
$withProduct = 0; $makesMore = 0; $reagentsFromLib = 0; $reagentsChanged = 0
$summary = @()
foreach ($p in $all) {
    $recipes = $p.Core.Recipes; $borrowed = $p.Core.Borrowed
    W ""
    W ("R[{0}] = {{ -- {1}, {2} recipes" -f $p.Id, $p.File, $recipes.Count)
    foreach ($kv in $recipes.GetEnumerator()) {
        $r = $kv.Value
        $parts = New-Object 'System.Collections.Generic.List[string]'
        if ($r.N) { $parts.Add('n="' + $r.N + '"') } else { $noName++ }
        $parts.Add('d={' + ($r.D -join ',') + '}')
        $ct = $clientTiers["$($p.Id):$($kv.Key)"]
        if ($ct) { $parts.Add("c={$($ct[0]),$($ct[1])}"); $withClient++ }
        if ($null -ne $r.Q) {
            $parts.Add("q=$($r.Q)")
            if ($borrowed.Contains($kv.Key)) { $parts.Add('b=true'); $totalBorrowed++ }
        }
        # Forevers egne reagenser for spillets build; ellers LibProfessionDB's
        $libText = ($r.R.GetEnumerator() | ForEach-Object { "$($_.Key)=$($_.Value)" }) -join ","
        $use = $clientReagents[$kv.Key]
        if ($use) {
            $useText = ($use.GetEnumerator() | ForEach-Object { "$($_.Key)=$($_.Value)" }) -join ","
            if ($useText -ne $libText) { $reagentsChanged++ }
        } else {
            $use = $r.R
            if ($r.R.Count -gt 0) { $reagentsFromLib++ }
        }
        $reagents = @(); foreach ($x in $use.GetEnumerator()) { $reagents += "[$($x.Key)]=$($x.Value)" }
        $parts.Add('r={' + ($reagents -join ',') + '}')
        $prod = Get-Product $kv.Key $r
        if ($prod) {
            $parts.Add("p=$($prod[0])"); $withProduct++
            if ($prod[1] -ne 1) { $parts.Add("m=$($prod[1])"); $makesMore++ }
            if ($prod[2]) { $parts.Add('a=true') }
        }
        W ("[{0}]={{{1}}}," -f $kv.Key, ($parts -join ','))
    }
    W "}"
    $total += $recipes.Count
    $summary += "{0,-15} {1,4} recipes" -f $p.File, $recipes.Count
}

[IO.File]::WriteAllText($Out, $sb.ToString(), $utf8)

$summary
"Total: $total recipes, $totalBorrowed with a borrowed requirement, $noName without an English name"
"Forever client levels (yellow/grey): $withClient recipes, $($total - $withClient) without"
"Crafted items: $withProduct recipes make an item, $makesMore of them more than one"
"Requirements borrowed from a recipe with the same name and skill levels: $twinCount"
"Reagents: from Forever's SpellReagents, $reagentsChanged differ from LibProfessionDB, $reagentsFromLib only in LibProfessionDB"
"Source: $source"
"Wrote $Out ($([math]::Round((Get-Item -LiteralPath $Out).Length / 1KB)) KB)"
