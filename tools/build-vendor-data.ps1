<#
    Bygger VendorData.lua til Reagent Skill Tips: normalprisen for reagenser, som
    vendors sælger uden begrænsning. Addonet bruger den, når Auctionator endnu
    ikke har set itemet hos en vendor (Auctionator gemmer selv de priser, man ser).

        powershell -NoProfile -ExecutionPolicy Bypass -File tools\build-vendor-data.ps1

    Hvilke items vendors sælger, står ikke i klientdataene. Listen $VendorItems
    nedenfor vedligeholdes derfor i hånden. Den første liste er de reagenser,
    Auctionator havde set hos Forever-vendors med ubegrænset lager (2026-12-01).
    Prisen tages fra Forevers ItemSparse.csv (wago.tools) for spillets build:
    BuyPrice / VendorStackCount = pris pr. stk. i kobber, uden reputation-rabat.

    Med -AuctionatorCache <Auctionator.lua fra WTF\...\SavedVariables> skriver
    scriptet også reagenser, Auctionator kender vendor-priser for, men som ikke
    står på listen endnu (de tilføjes ikke automatisk).
#>
param(
    # Forever-build for klientdataene (standard: spillets build fra .build.info)
    [string]$Build = "",
    # Mappen med ItemSparse.csv (standard: ..\wago-<Build> ved siden af repoet)
    [string]$Wago = "",
    # Valgfri: Auctionators SavedVariables-fil, til at finde nye vendor-reagenser
    [string]$AuctionatorCache = "",
    [string]$WowDir = "C:\Program Files (x86)\World of Warcraft",
    [string]$Out = (Join-Path (Split-Path $PSScriptRoot -Parent) "VendorData.lua")
)

$ErrorActionPreference = "Stop"
Set-StrictMode -Version 2

# Reagenser, som vendors sælger uden begrænsning
$VendorItems = @(
    159, 1179, 1205, 1645, 1708, 2320, 2321, 2324, 2325, 2594, 2596, 2604, 2605,
    2678, 2692, 2723, 2880, 3371, 3372, 3466, 3713, 3857, 4289, 4291, 4340, 4341,
    4342, 4399, 4400, 4470, 4536, 4605, 6217, 6260, 6261, 6530, 8343, 8766, 8925,
    10284, 10290, 10647, 10648, 11291, 14341, 16583, 17034, 17035, 18256, 18567,
    247786, 272941
)

# Krydstjek: kendte priser pr. stk. (set hos Forever-vendors uden rabat)
$Checks = @{ 2320 = 10; 2321 = 100; 3372 = 40; 8925 = 500; 14341 = 5000 }

$utf8 = New-Object System.Text.UTF8Encoding($false)
$inv = [Globalization.CultureInfo]::InvariantCulture
$repo = Split-Path $PSScriptRoot -Parent
$Out = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Out)

if (-not $Build) {
    $buildInfo = Join-Path $WowDir ".build.info"
    if (-not (Test-Path -LiteralPath $buildInfo)) { throw "Fandt ikke $buildInfo. Angiv -Build." }
    $biLines = @(Get-Content -LiteralPath $buildInfo)
    $hdr = @($biLines[0].Split('|') | ForEach-Object { $_.Split('!')[0] })
    $pi = [array]::IndexOf($hdr, "Product"); $vi = [array]::IndexOf($hdr, "Version")
    foreach ($l in ($biLines | Select-Object -Skip 1)) {
        $f = $l.Split('|')
        if ($pi -ge 0 -and $vi -ge 0 -and $f.Count -gt [Math]::Max($pi, $vi) -and $f[$pi] -eq "wowf") { $Build = $f[$vi] }
    }
    if (-not $Build) { throw "Fandt ikke produktet wowf i $buildInfo. Angiv -Build." }
}
if (-not $Wago) { $Wago = Join-Path (Split-Path $repo -Parent) "wago-$Build" }
$isPath = Join-Path $Wago "ItemSparse.csv"
if (-not (Test-Path -LiteralPath $isPath)) { throw "Mangler $isPath. Hent ItemSparse som CSV fra wago.tools for build $Build." }

# Reagenserne i Data.lua (for at advare om items, ingen opskrift bruger)
$reagents = @{}
foreach ($l in [IO.File]::ReadAllLines((Join-Path $repo "Data.lua"), $utf8)) {
    $m = [regex]::Match($l, 'r=\{([^}]*)\}')
    if ($m.Success) { foreach ($x in [regex]::Matches($m.Groups[1].Value, '\[(\d+)\]=\d+')) { $reagents[[int]$x.Groups[1].Value] = $true } }
}
if ($reagents.Count -lt 100) { throw "Fandt kun $($reagents.Count) reagenser i Data.lua. Byg Data.lua først." }

$items = @{}
foreach ($row in (Import-Csv -LiteralPath $isPath -Encoding UTF8)) { $items[[int]$row.ID] = $row }

$prices = New-Object 'System.Collections.Generic.SortedDictionary[int,object]'
foreach ($id in ($VendorItems | Sort-Object -Unique)) {
    $row = $items[$id]
    if (-not $row) { throw "Item $id findes ikke i $isPath." }
    $buy = [int]$row.BuyPrice
    if ($buy -le 0) { throw "Item $id ($($row.Display_lang)) har ingen BuyPrice i $isPath." }
    $stack = [Math]::Max(1, [int]$row.VendorStackCount)
    if (-not $reagents.ContainsKey($id)) { Write-Warning "Item $id ($($row.Display_lang)) bruges ikke som reagens i Data.lua." }
    $unit = [double]$buy / $stack   # (kommaet i @(...) binder stærkere end /)
    $prices[$id] = @($unit, $row.Display_lang)
}
foreach ($kv in $Checks.GetEnumerator()) {
    if (-not $prices.ContainsKey($kv.Key) -or $prices[$kv.Key][0] -ne $kv.Value) {
        throw "Krydstjek fejlede: item $($kv.Key) skal koste $($kv.Value) kobber pr. stk. i $isPath."
    }
}

# --- Skriv VendorData.lua ----------------------------------------------------

$source = "WoW: Forever client data (ItemSparse), build $Build; $($prices.Count) vendor reagents"
$sb = New-Object System.Text.StringBuilder
function W([string]$s) { [void]$sb.Append($s).Append("`n") }
W "-- Reagent Skill Tips - vendor prices for WoW: Forever"
W "--"
W "-- GENERATED by tools/build-vendor-data.ps1 from $source."
W "-- Do not edit this file by hand. Run the script again instead."
W "--"
W "-- Reagents that vendors sell without a limit, with the normal price per item"
W "-- in copper (BuyPrice / VendorStackCount, without reputation discounts)."
W "-- Only used when Auctionator has not seen the item at a vendor yet."
W ""
W "local _, ns = ..."
W "ns.vendorSource = `"$source`""
W "ns.vendorPrices = {"
foreach ($kv in $prices.GetEnumerator()) {
    $price = $kv.Value[0].ToString("0.###", $inv)
    W ("    [{0}] = {1}, -- {2}" -f $kv.Key, $price, $kv.Value[1])
}
W "}"
[IO.File]::WriteAllText($Out, $sb.ToString(), $utf8)

"Vendor reagents: $($prices.Count)"
"Source: $source"
"Wrote $Out ($([math]::Round((Get-Item -LiteralPath $Out).Length / 1KB, 1)) KB)"

# --- Nye kandidater fra Auctionators vendor-cache -----------------------------

if ($AuctionatorCache) {
    $t = [IO.File]::ReadAllText($AuctionatorCache, $utf8)
    $m = [regex]::Match($t, 'AUCTIONATOR_VENDOR_PRICE_CACHE = \{(.*?)\n\}', 'Singleline')
    if (-not $m.Success) { throw "Fandt ikke AUCTIONATOR_VENDOR_PRICE_CACHE i $AuctionatorCache." }
    $new = @()
    foreach ($e in [regex]::Matches($m.Groups[1].Value, '\["(\d+)"\]\s*=\s*([\d\.]+)')) {
        $id = [int]$e.Groups[1].Value
        if ($reagents.ContainsKey($id) -and -not $prices.ContainsKey($id)) {
            $name = if ($items[$id]) { $items[$id].Display_lang } else { "?" }
            $new += "  $id  $name (Auctionator: $($e.Groups[2].Value))"
        }
    }
    if ($new.Count) { "Reagenser med vendor-pris i Auctionator, som ikke er på listen:"; $new }
    else { "Auctionator kender ingen vendor-reagenser, som ikke er på listen." }
}
