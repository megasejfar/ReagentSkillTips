<#
    Bygger TrainerData.lua til Reagent Skill Tips: Forevers skill-krav for
    opskrifter, som addonet har samlet op i trænervinduet i spillet
    (ReagentSkillTipsDB.trainerReq i kontoens SavedVariables). Trænernes krav
    ligger på serveren og findes ikke i klientdataene.

        powershell -NoProfile -ExecutionPolicy Bypass -File tools\build-trainer-data.ps1

    Uden -SavedVariables læses alle konti i WoW-mappen
    (_forever_\WTF\Account\<konto>\SavedVariables\ReagentSkillTips.lua).
    Andre spilleres filer gives med -SavedVariables "<fil>;<fil>" (adskilt
    med semikolon, da powershell -File ikke kan tage en liste).

    Krav, der allerede står i TrainerData.lua, beholdes. Et indsamlet krav
    erstatter et gammelt for samme opskrift, og forskellen skrives ud.

    Kun trainerReq og trainerNPCs læses. Udviklingsversioner af 1.10.0 kunne
    gemme recipeDB (krav fra Ackis Recipe List, "All rights reserved"); den
    må aldrig læses eller bygges ind.

    Fra 1.12.0 bygges også tools\manual-requirements.csv ind (krav, som
    forfatteren har slået op i hånden): ns.manualReq (kravet), ns.noOrange
    (opskriften er aldrig orange, "-") og ns.notImplemented ("NYI"). Listen
    bygges helt forfra hver gang. Opskrifterne findes ved navn; gul, grøn og
    grå skal passe med klientdataene i Data.lua (ellers springes rækken
    over), og har flere opskrifter samme navn og tal, får de alle kravet.
#>
param(
    [string]$SavedVariables = "",
    [string]$WowDir = "C:\Program Files (x86)\World of Warcraft",
    [string]$Out = (Join-Path (Split-Path $PSScriptRoot -Parent) "TrainerData.lua"),
    [string]$Manual = (Join-Path $PSScriptRoot "manual-requirements.csv")
)

$ErrorActionPreference = "Stop"
Set-StrictMode -Version 2

$utf8 = New-Object System.Text.UTF8Encoding($false)
$repo = Split-Path $PSScriptRoot -Parent
$Out = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Out)
$profNames = @{ 129 = "First Aid"; 164 = "Blacksmithing"; 165 = "Leatherworking"; 171 = "Alchemy"; 185 = "Cooking";
                186 = "Mining"; 197 = "Tailoring"; 202 = "Engineering"; 333 = "Enchanting"; 356 = "Fishing" }

# --- Opskrifterne i Data.lua (profession, navn, og om kravet er usikkert) ---

$recipes = @{}   # spell -> @{ Prof; Name; Uncertain; Yellow; Grey }
$prof = $null
foreach ($l in [IO.File]::ReadAllLines((Join-Path $repo "Data.lua"), $utf8)) {
    if ($l -match '^R\[(\d+)\] = \{') { $prof = [int]$Matches[1]; continue }
    if ($l -notmatch '^\[(\d+)\]=\{') { continue }
    $id = [int]$Matches[1]
    $name = if ($l -match 'n="((?:[^"\\]|\\.)*)"') { $Matches[1] } else { "spell $id" }
    # Usikkert krav: intet krav (q) eller et krav lånt fra Vanilla (b=true)
    $uncertain = ($l -notmatch ',q=\d+') -or ($l -match 'b=true')
    # Forevers egne gul og grå fra klientdataene (c={gul,grå})
    $yellow = $null; $grey = $null
    if ($l -match 'c=\{(\d+),(\d+)\}') { $yellow = [int]$Matches[1]; $grey = [int]$Matches[2] }
    $recipes[$id] = @{ Prof = $prof; Name = $name; Uncertain = $uncertain; Yellow = $yellow; Grey = $grey }
}
if ($recipes.Count -lt 1000) { throw "Fandt kun $($recipes.Count) opskrifter i Data.lua." }

# --- Krav, der allerede står i TrainerData.lua --------------------------------

$inv = [Globalization.CultureInfo]::InvariantCulture
$result = @{}    # spell -> krav
$npcs = @{}      # npc -> @{ N; Z; X; Y; P; V }
$builds = @{}
if (Test-Path -LiteralPath $Out) {
    # Kun tabellerne ns.trainerReq og ns.trainerNPCs; den manuelle liste
    # (ns.manualReq osv.) bygges forfra fra CSV-filen
    $section = $null
    foreach ($l in [IO.File]::ReadAllLines($Out, $utf8)) {
        if ($l -match '^ns\.(\w+) = \{') { $section = $Matches[1]; continue }
        if ($l -match '^\}') { $section = $null; continue }
        if ($section -eq 'trainerReq' -and $l -match '^\s*\[(\d+)\] = (\d+),') { $result[[int]$Matches[1]] = [int]$Matches[2] }
        elseif ($section -eq 'trainerNPCs' -and $l -match '^\s*\[(\d+)\] = \{ (.*) \},') {
            $id = [int]$Matches[1]; $f = $Matches[2]
            $npcs[$id] = @{
                N = if ($f -match '(?<![a-z])n = "((?:[^"\\]|\\.)*)"') { $Matches[1] } else { $null }
                Z = if ($f -match '(?<![a-z])z = "((?:[^"\\]|\\.)*)"') { $Matches[1] } else { $null }
                X = if ($f -match '(?<![a-z])x = ([\d\.]+)') { [double]::Parse($Matches[1], $inv) } else { $null }
                Y = if ($f -match '(?<![a-z])y = ([\d\.]+)') { [double]::Parse($Matches[1], $inv) } else { $null }
                P = if ($f -match '(?<![a-z])p = (\d+)') { [int]$Matches[1] } else { 0 }
                V = "0"
            }
        }
        elseif ($l -match '^ns\.trainerSource = ".*builds ([^;"]+)') {
            foreach ($b in $Matches[1].Split(',')) { if ($b.Trim()) { $builds[$b.Trim()] = $true } }
        }
    }
}
$before = $result.Count
$npcsBefore = $npcs.Count

# --- Indsamlede krav fra SavedVariables ---------------------------------------

$files = @()
if ($SavedVariables) {
    $files = @($SavedVariables.Split(';') | Where-Object { $_.Trim() } | ForEach-Object { $_.Trim() })
} else {
    $accounts = Join-Path $WowDir "_forever_\WTF\Account"
    if (Test-Path -LiteralPath $accounts) {
        $files = @(Get-ChildItem -LiteralPath $accounts -Directory | ForEach-Object {
            Join-Path $_.FullName "SavedVariables\ReagentSkillTips.lua" } | Where-Object { Test-Path -LiteralPath $_ })
    }
}

# Teksten inde i blokken, der starter ved $start (lige efter '{'), til den matchende '}'
function Get-Block([string]$text, [int]$start) {
    $depth = 1; $i = $start; $inStr = $false
    while ($i -lt $text.Length -and $depth -gt 0) {
        $ch = $text[$i]
        if ($inStr) {
            if ($ch -eq '\') { $i++ } elseif ($ch -eq '"') { $inStr = $false }
        } elseif ($ch -eq '"') { $inStr = $true
        } elseif ($ch -eq '{') { $depth++
        } elseif ($ch -eq '}') { $depth-- }
        $i++
    }
    if ($depth -ne 0) { throw "Ufærdig tabel i SavedVariables." }
    return $text.Substring($start, $i - 1 - $start)
}

$collected = @{}   # spell -> @{ R; Build; File }
$skipped = New-Object 'System.Collections.Generic.List[string]'
foreach ($f in $files) {
    $text = [IO.File]::ReadAllText($f, $utf8)
    $m = [regex]::Match($text, 'ReagentSkillTipsDB = \{')
    if (-not $m.Success) { continue }
    $db = Get-Block $text ($m.Index + $m.Length)
    $m2 = [regex]::Match($db, '\["trainerReq"\] = \{')
    if (-not $m2.Success) { continue }
    $block = Get-Block $db ($m2.Index + $m2.Length)
    foreach ($e in [regex]::Matches($block, '\[(\d+)\] = \{([^{}]*)\}')) {
        $spell = [int]$e.Groups[1].Value; $fields = $e.Groups[2].Value
        $r = if ($fields -match '\["r"\] = (\d+)') { [int]$Matches[1] } else { 0 }
        $p = if ($fields -match '\["p"\] = (\d+)') { [int]$Matches[1] } else { 0 }
        $v = if ($fields -match '\["v"\] = "([^"]*)"') { $Matches[1] } else { "?" }
        $rec = $recipes[$spell]
        if (-not $rec) { $skipped.Add("  $spell (kravet $r): findes ikke i Data.lua"); continue }
        if ($p -and $p -ne $rec.Prof) { $skipped.Add("  $spell $($rec.Name): profession $p, men Data.lua siger $($rec.Prof)"); continue }
        if ($r -lt 1 -or $r -gt 450) { $skipped.Add("  $spell $($rec.Name): kravet $r er ikke et skill-tal"); continue }
        $old = $collected[$spell]
        if ($old -and $old.R -ne $r) {
            # To filer er uenige: det nyeste build vinder
            $newer = [version]($v -replace '[^\d\.]', '') -gt [version]($old.Build -replace '[^\d\.]', '')
            Write-Warning "$($rec.Name) ($spell): $($old.R) i $($old.File) ($($old.Build)), $r i $f ($v)"
            if (-not $newer) { continue }
        }
        $collected[$spell] = @{ R = $r; Build = $v; File = $f }
    }

    # Trænerne selv (navn, zone, position, profession)
    $m3 = [regex]::Match($db, '\["trainerNPCs"\] = \{')
    if ($m3.Success) {
        $nblock = Get-Block $db ($m3.Index + $m3.Length)
        foreach ($e in [regex]::Matches($nblock, '\[(\d+)\] = \{([^{}]*)\}')) {
            $id = [int]$e.Groups[1].Value; $fields = $e.Groups[2].Value
            $npc = @{
                N = if ($fields -match '\["n"\] = "((?:[^"\\]|\\.)*)"') { $Matches[1] } else { $null }
                Z = if ($fields -match '\["z"\] = "((?:[^"\\]|\\.)*)"') { $Matches[1] } else { $null }
                X = if ($fields -match '\["x"\] = ([\d\.]+)') { [double]::Parse($Matches[1], $inv) } else { $null }
                Y = if ($fields -match '\["y"\] = ([\d\.]+)') { [double]::Parse($Matches[1], $inv) } else { $null }
                P = if ($fields -match '\["p"\] = (\d+)') { [int]$Matches[1] } else { 0 }
                V = if ($fields -match '\["v"\] = "([^"]*)"') { $Matches[1] } else { "0" }
            }
            if (-not $npc.N -or -not $profNames.ContainsKey($npc.P)) { continue }
            $old = $npcs[$id]
            # Den nyeste registrering vinder (en træner kan være flyttet)
            if ($old -and $old.V -ne "0" -and [version]($old.V -replace '[^\d\.]', '') -gt [version]($npc.V -replace '[^\d\.]', '')) { continue }
            $npcs[$id] = $npc
            if ($npc.V -and $npc.V -ne "0") { $builds[$npc.V] = $true }
        }
    }
}

$new = 0; $changed = New-Object 'System.Collections.Generic.List[string]'
foreach ($kv in $collected.GetEnumerator()) {
    $spell = $kv.Key; $r = $kv.Value.R
    if ($result.ContainsKey($spell)) {
        if ($result[$spell] -ne $r) { $changed.Add("  $($recipes[$spell].Name) ($spell): $($result[$spell]) -> $r") }
    } else { $new++ }
    $result[$spell] = $r
    $builds[$kv.Value.Build] = $true
}

# --- Krav slået op i hånden (tools\manual-requirements.csv) -------------------

$manualReq = @{}   # spell -> krav
$noOrange = @{}    # spell -> $true (aldrig orange, "-")
$nyi = @{}         # spell -> $true (ikke implementeret i Forever)
$manualNotes = New-Object 'System.Collections.Generic.List[string]'
$manualRows = 0
$byName = @{}      # navn -> spells
foreach ($kv in $recipes.GetEnumerator()) {
    $n = $kv.Value.Name -replace '\\"', '"'
    if (-not $byName.ContainsKey($n)) { $byName[$n] = New-Object 'System.Collections.Generic.List[int]' }
    $byName[$n].Add($kv.Key)
}
if (Test-Path -LiteralPath $Manual) {
    $lineNo = 0
    foreach ($l in [IO.File]::ReadAllLines($Manual, $utf8)) {
        $lineNo++
        $l = $l.Trim()
        if (-not $l -or $l.StartsWith('#') -or $l -match '^recipe\s*,') { continue }
        $cols = @($l.Split(',') | ForEach-Object { $_.Trim() })
        $name = $cols[0]
        $o = if ($cols.Count -gt 1) { $cols[1] } else { "" }
        $where = "  linje ${lineNo}: $name"
        if (-not $byName.ContainsKey($name)) { $manualNotes.Add("$where findes ikke i Data.lua (sprunget over)"); continue }
        $cands = @($byName[$name])

        # NYI uden tal gælder alle opskrifter med navnet. Med tal (som bevares i
        # listen) gælder rækken kun de opskrifter, tallene passer på.
        $levels = @($cols | Select-Object -Skip 2 | Where-Object { $_ })
        if ($o -eq 'NYI' -and $levels.Count -eq 0) {
            if ($cands.Count -gt 1) { $manualNotes.Add("$where har $($cands.Count) opskrifter med navnet; alle markeres som NYI") }
            foreach ($s in $cands) { $nyi[$s] = $true }
            $manualRows++
            continue
        }

        # Gul, grøn og grå skal passe med klientdataene (grøn er midten)
        $nums = @()
        foreach ($c in $cols[2..([Math]::Max(2, $cols.Count - 1))]) {
            if ($c -match '^\d+$') { $nums += [int]$c } else { $nums = $null; break }
        }
        if (-not $nums -or $nums.Count -ne 3) { $manualNotes.Add("$where skal have gul, grøn og grå som tre tal (sprunget over)"); continue }
        $match = @($cands | Where-Object {
            $r = $recipes[$_]
            $null -ne $r.Yellow -and $r.Yellow -eq $nums[0] -and $r.Grey -eq $nums[2] -and
                [Math]::Floor(($r.Yellow + $r.Grey) / 2) -eq $nums[1]
        })
        if ($match.Count -eq 0) {
            $ours = @($cands | ForEach-Object { $r = $recipes[$_]
                if ($null -ne $r.Yellow) { "$_ = $($r.Yellow)/$([Math]::Floor(($r.Yellow + $r.Grey) / 2))/$($r.Grey)" } else { "$_ uden klientdata" } }) -join ", "
            $manualNotes.Add("$where har $($nums -join '/'), men klientdataene siger $ours (sprunget over)")
            continue
        }
        if ($match.Count -gt 1) { $manualNotes.Add("$where passer med $($match.Count) opskrifter; alle får kravet") }

        if ($o -eq 'NYI') {
            foreach ($s in $match) { $nyi[$s] = $true }
        } elseif ($o -eq '-') {
            foreach ($s in $match) { $noOrange[$s] = $true }
        } elseif ($o -match '^\d+$' -and [int]$o -ge 1 -and [int]$o -le 450) {
            $req = [int]$o
            if ($req -gt $nums[0]) { $manualNotes.Add("$where har kravet $req over den gule grænse $($nums[0]); opskriften vises som aldrig orange (-)") }
            foreach ($s in $match) {
                $manualReq[$s] = $req
                if ($result.ContainsKey($s) -and $result[$s] -ne $req) {
                    $manualNotes.Add("$where har kravet $req, men trænerne siger $($result[$s]); trænerens krav bruges")
                }
            }
        } else {
            $manualNotes.Add("$where har orange '$o' (skal være et tal, - eller NYI; sprunget over)")
            continue
        }
        $manualRows++
    }
}
$manualSource = "tools/manual-requirements.csv: $($manualReq.Count) requirements, $($noOrange.Count) never orange, $($nyi.Count) not yet implemented"

# --- Skriv TrainerData.lua ----------------------------------------------------

$buildList = @($builds.Keys | Where-Object { $_ -and $_ -ne "?" } | Sort-Object)
$source = "Collected at WoW: Forever trainers"
if ($buildList.Count) { $source += ", builds " + ($buildList -join ", ") }
$source += "; $($result.Count) recipes"

$sb = New-Object System.Text.StringBuilder
function W([string]$s) { [void]$sb.Append($s).Append("`n") }
W "-- Reagent Skill Tips - skill requirements from WoW: Forever's trainers"
W "--"
W "-- GENERATED by tools/build-trainer-data.ps1 from the requirements Reagent Skill"
W "-- Tips collected in the game at profession trainers. Do not edit this file by"
W "-- hand. Run the script again instead."
W "--"
W "-- [spellID] = the skill a trainer requires for the recipe. WoW: Forever's"
W "-- client data does not have these (they are on the server)."
W ""
W "local _, ns = ..."
W "ns.trainerSource = `"$source`""
W "ns.trainerReq = {"
$byProf = $result.Keys | Group-Object { $recipes[$_].Prof } | Sort-Object { $profNames[[int]$_.Name] }
foreach ($g in $byProf) {
    W ("    -- " + $profNames[[int]$g.Name])
    foreach ($spell in ($g.Group | Sort-Object { $recipes[$_].Name }, { $_ })) {
        W ("    [{0}] = {1}, -- {2}" -f $spell, $result[$spell], ($recipes[$spell].Name -replace '\\"', '"'))
    }
}
W "}"
W ""
W "-- Trainers that players have visited: name, zone, position (0-100) and profession"
W "ns.trainerNPCs = {"
foreach ($id in ($npcs.Keys | Sort-Object { $profNames[$npcs[$_].P] }, { $npcs[$_].N })) {
    $npc = $npcs[$id]
    $fields = @("n = `"$($npc.N)`"")
    if ($npc.Z) { $fields += "z = `"$($npc.Z)`"" }
    if ($null -ne $npc.X -and $null -ne $npc.Y) { $fields += "x = " + $npc.X.ToString("0.0", $inv); $fields += "y = " + $npc.Y.ToString("0.0", $inv) }
    $fields += "p = $($npc.P)"
    W ("    [{0}] = {{ {1} }}," -f $id, ($fields -join ", "))
}
W "}"

# Den manuelle liste, grupperet pr. profession og sorteret efter navn
function Write-SpellTable([string]$var, [hashtable]$table, [string]$comment, [scriptblock]$value) {
    W ""
    W "-- $comment"
    W "ns.$var = {"
    foreach ($g in ($table.Keys | Group-Object { $recipes[$_].Prof } | Sort-Object { $profNames[[int]$_.Name] })) {
        W ("    -- " + $profNames[[int]$g.Name])
        foreach ($spell in ($g.Group | Sort-Object { $recipes[$_].Name }, { $_ })) {
            W ("    [{0}] = {1}, -- {2}" -f $spell, (& $value $spell), ($recipes[$spell].Name -replace '\\"', '"'))
        }
    }
    W "}"
}
W ""
W "-- Skill levels looked up by hand by the author (tools/manual-requirements.csv)."
W "-- A requirement collected at a trainer (ns.trainerReq) wins over these."
W "ns.manualSource = `"$manualSource`""
Write-SpellTable "manualReq" $manualReq "[spellID] = the skill requirement" { param($s) $manualReq[$s] }
Write-SpellTable "noOrange" $noOrange "Recipes that are never orange: they start at the yellow level (shown as -)" { param($s) "true" }
Write-SpellTable "notImplemented" $nyi "Recipes that are not yet implemented in WoW: Forever (NYI)" { param($s) "true" }
[IO.File]::WriteAllText($Out, $sb.ToString(), $utf8)

# --- Rapport -----------------------------------------------------------------

$uncertain = @($recipes.Keys | Where-Object { $recipes[$_].Uncertain })
$covered = @($uncertain | Where-Object { $result.ContainsKey($_) })
$coveredAll = @($uncertain | Where-Object { $result.ContainsKey($_) -or $manualReq.ContainsKey($_) -or $noOrange.ContainsKey($_) -or $nyi.ContainsKey($_) })
"Read $($files.Count) SavedVariables file(s): $($collected.Count) collected requirements"
"TrainerData.lua: $before before, $new new, $($changed.Count) changed, $($result.Count) in all"
"Trainers with a location: $npcsBefore before, $($npcs.Count) now"
if ($changed.Count) { "Changed:"; $changed }
if ($skipped.Count) { "Skipped:"; $skipped }
"Manual list: $manualRows rows -> $manualSource"
if ($manualNotes.Count) { "Manual list notes:"; $manualNotes }
"Recipes in Data.lua with a missing or Vanilla requirement: $($uncertain.Count), covered by trainers: $($covered.Count), by trainers or the manual list: $($coveredAll.Count)"
"Source: $source"
"Wrote $Out"
