--[[
    Reagent Skill Tips  (WoW: Forever)
    Author: Fenthras

    Copyright (c) 2026 Fenthras. This program is free software: you can
    redistribute it and/or modify it under the terms of the GNU General
    Public License version 3 as published by the Free Software Foundation.
    It is distributed WITHOUT ANY WARRANTY; see the LICENSE file for details.
    Versions up to and including 1.10.1 were released under the MIT License.

    Viser i item-tooltippen for et reagens:
      * hvilke professions det bruges i (med ikoner)
      * hvilke opskrifter det bruges i
      * opskrifternes skill-grænser (orange / gul / grøn / grå)
      * opskriftsnavnet farvet efter din karakters skill
        (rød = for lav skill, orange, gul, grøn, grå)

    Og for et item, der kan craftes ("Crafted with"):
      * hvilken profession der laver det, og hvilke reagenser der skal til
      * med Auctionator installeret: hvad det koster at crafte, hvad det
        koster at købe, og hvad der er billigst

    Opskriftsdata ligger i Data.lua, som er bygget ud fra LibProfessionDB
    (alle Forevers opskrifter læst fra spillets egne filer). Addonet har
    ingen afhængigheder af andre addons. Auctionator er valgfri og bruges
    kun til priser gennem dens offentlige API.
]]

local ADDON_NAME, ns = ...

-- Versionen læses fra "## Version:" i .toc-filen, så den altid passer
local VERSION = "?"
do
    local getMeta = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
    if getMeta then
        local ok, v = pcall(getMeta, ADDON_NAME or "ReagentSkillTips", "Version")
        if ok and type(v) == "string" and v ~= "" then VERSION = v end
    end
end
local PREFIX = "|cff33ff99Reagent Skill Tips:|r "

-- Slash-kommandoen registreres først, så /rst svarer selv hvis
-- resten af filen skulle fejle under indlæsning.
local SlashHandler
local loadErrors = {}
SLASH_REAGENTSKILLTIPS1 = "/rst"
SLASH_REAGENTSKILLTIPS2 = "/reagentskilltips"
SlashCmdList.REAGENTSKILLTIPS = function(msg)
    if SlashHandler then
        SlashHandler(msg)
    else
        print(PREFIX .. "the addon did not finish loading. Turn on Lua errors with /console scriptErrors 1 and /reload.")
    end
end

local DEFAULTS = {
    enabled          = true,  -- vis info i tooltip
    showUnlearned    = true,  -- vis også professions karakteren ikke har
    maxPerProfession = 6,     -- antal opskrifter pr. profession uden Shift
    showCounts       = true,  -- vis antal (x2) hvis en opskrift bruger flere
    hideGrey         = false, -- skjul grå opskrifter i egne professions (også med Shift)
    compact          = false, -- kun ikonlinjen uden Shift
    hideNumbers      = false, -- skjul de fire skill-tal
    showKnown        = true,  -- flueben ved kendte, kryds ved ukendte opskrifter
    sortBy           = "default", -- sortering: default, name, orange, yellow, green, grey
    sortDesc         = false, -- faldende rækkefølge
    tooltipTransparency = 0,  -- baggrundens gennemsigtighed i tooltips med reagent-info (0-100 %)
    showClassSpells  = true,  -- class-spells i tooltippen
    onlyMyClass      = false, -- kun egen class (når class-spells vises)
    showEvents       = true,  -- event-quests (fx Darkmoon Faire) i tooltippen
    showCrafted      = true,  -- "Crafted with" på items, der kan craftes
    showPrices       = true,  -- priser fra Auctionator i "Crafted with"
    showMinimap      = true,  -- vis knappen ved minimap
    minimapAngle     = 220,   -- knappens placering rundt om minimap (grader)
    debug            = false,
}
local MAX_LINES = 30          -- øvre grænse for maxPerProfession

local L = {
    REAGENT_FOR = "Reagent for:",
    NOT_LEARNED = "not learned",
    MORE        = "+%d more (hold Shift)",
    YOUR_CLASS  = "your class",
    LEVEL       = "level %d",
    ALL_GREY    = "all recipes are grey for you",
    SCAN_HINT   = "Open your profession window once to mark known recipes.",
    NO_DATA     = "the recipe data (Data.lua) was not loaded. Reinstall Reagent Skill Tips.",
    CRAFTED_WITH  = "Crafted with %s",
    CRAFTED_ICONS = "Crafted with:",
    MAKES         = "Makes %d per craft",
    MAKES_ABOUT   = "Makes about %d per craft",
    CRAFT_COST    = "Craft cost",
    BUY_PRICE     = "Buy price",
    AT_LEAST      = "at least",
    NO_PRICE      = "no price",
    NO_PRICES     = "no prices yet - scan the AH",
    NOT_ON_AH     = "not seen on AH",
    CRAFT_SAVES   = "Crafting saves",
    BUY_SAVES     = "Buying saves",
    BUY_SAVES_MIN = "Buying saves at least",
    SRC_AH        = "AH",
    SRC_VENDOR    = "vendor",
    PRICES_TODAY  = "Prices from Auctionator, scanned today",
    PRICES_DAY    = "Prices from Auctionator, scanned 1 day ago",
    PRICES_DAYS   = "Prices from Auctionator, scanned %d days ago",
    PRICES_OLD    = "Prices from Auctionator, over 3 weeks old",
}

-- Farver (samme som Blizzards profession-farver) + rød for "kan ikke endnu"
local COLOR = {
    red    = "ff1a1a",
    orange = "ff8040",
    yellow = "ffff00",
    green  = "40bf40",
    grey   = "808080",
    white  = "ffffff",
}

-- skillLine-id -> ikon og engelsk reservenavn
local PROFESSIONS = {
    [129] = { name = "First Aid",      icon = "Interface\\Icons\\Spell_Holy_SealOfSacrifice" },
    [164] = { name = "Blacksmithing",  icon = "Interface\\Icons\\Trade_BlackSmithing" },
    [165] = { name = "Leatherworking", icon = "Interface\\Icons\\Trade_LeatherWorking" },
    [171] = { name = "Alchemy",        icon = "Interface\\Icons\\Trade_Alchemy" },
    [182] = { name = "Herbalism",      icon = "Interface\\Icons\\Trade_Herbalism" },
    [185] = { name = "Cooking",        icon = "Interface\\Icons\\INV_Misc_Food_15" },
    [186] = { name = "Mining",         icon = "Interface\\Icons\\Trade_Mining" },
    [197] = { name = "Tailoring",      icon = "Interface\\Icons\\Trade_Tailoring" },
    [202] = { name = "Engineering",    icon = "Interface\\Icons\\Trade_Engineering" },
    [333] = { name = "Enchanting",     icon = "Interface\\Icons\\Trade_Engraving" },
    [356] = { name = "Fishing",        icon = "Interface\\Icons\\Trade_Fishing" },
    [393] = { name = "Skinning",       icon = "Interface\\Icons\\INV_Misc_Pelt_Wolf_01" },
}
local UNKNOWN_ICON = "Interface\\Icons\\INV_Misc_QuestionMark"
-- Blizzards ready check-ikoner: grønt flueben og rødt kryds
local ICON_KNOWN   = "|TInterface\\RaidFrame\\ReadyCheck-Ready:12:12|t"
local ICON_UNKNOWN = "|TInterface\\RaidFrame\\ReadyCheck-NotReady:12:12|t"
-- Eget ikon (64x64 TGA, rundt med gennemsigtige hjørner)
local MINIMAP_ICON = "Interface\\AddOns\\" .. (ADDON_NAME or "ReagentSkillTips") .. "\\Media\\MinimapIcon"

-- Skill-grænser bekræftet for Forever. De bruges i stedet for bibliotekets
-- tal, som for nogle opskrifter er pladsholdere eller lånt fra Vanilla.
-- [skillLine] = { [opskriftens navn] = { orange, gul, grøn, grå } }
local CONFIRMED = {
    [197] = {
        ["Bolt of Silk Cloth"] = { 100, 110, 115, 120 },   -- Forever-database, 13. nov. 2026
    },
}

-- Reserve til indstillingerne, hvis opskriftsdataene ikke kan indlæses
local DEFAULT_PROFS = { 171, 164, 185, 333, 202, 129, 165, 186, 197 }

local S = { hiddenProfs = {}, known = {}, scannedProfs = {} }   -- gemmes pr. karakter
for k, v in pairs(DEFAULTS) do S[k] = v end
-- Gemmes for hele kontoen (ReagentSkillTipsDB): trainerReq[spellID] =
-- { r = krav, p = skillLine, v = build, n = træner }, samlet op hos trænere
-- i spillet, og trainerNPCs[npcID] = { n = navn, z = zone, x, y, p, v }
local ADB = { trainerReq = {}, trainerNPCs = {} }

local allEntries = {}              -- alle opskrifter (til /rst trainer)
local index                        -- [itemID] = { {e = opskrift, n = antal}, ... }
local products                     -- [itemID] = { {e = opskrift, m = antal pr. craft, a = varierer, r = reagenser}, ... }
local recipeCount, reagentCount, productCount = 0, 0, 0
local placeholderCount, droppedCount = 0, 0   -- til /rst status
local indexProfs = {}              -- professions der har opskrifter med reagenser
local recipeProf = {}              -- [spellID] = skillLine (alle opskrifter)
local recipeByName = {}            -- [navn] = { spellID, ... } (reserve til Classic-API)
local profNameCache = {}           -- profession-navne slået op i spillet
local shownOn = {}                 -- tooltips hvor vi har tilføjet linjer

------------------------------------------------------------------------
-- Hjælpefunktioner
------------------------------------------------------------------------

local function Print(msg) print(PREFIX .. tostring(msg)) end

local function ProfName(p, localNames)
    if localNames and localNames[p] then return localNames[p] end
    if profNameCache[p] then return profNameCache[p] end
    if C_TradeSkillUI and C_TradeSkillUI.GetTradeSkillDisplayName then
        local ok, name = pcall(C_TradeSkillUI.GetTradeSkillDisplayName, p)
        if ok and type(name) == "string" and name ~= "" then
            profNameCache[p] = name
            return name
        end
    end
    return PROFESSIONS[p] and PROFESSIONS[p].name or ("Profession " .. tostring(p))
end

local function IconString(p, size)
    local icon = PROFESSIONS[p] and PROFESSIONS[p].icon or UNKNOWN_ICON
    return string.format("|T%s:%d:%d:0:0:64:64:5:59:5:59|t", icon, size, size)
end

------------------------------------------------------------------------
-- Opskriftsdata. Data.lua bygges af tools/build-data.ps1 ud fra
-- LibProfessionDB og har én post pr. opskrift (nøgle = opskriftens spell-id):
--   n = engelsk navn, d = {orange, gul, grøn, grå}, q = skill-krav,
--   b = true hvis kravet er lånt fra Vanilla, r = { [itemID] = antal }
------------------------------------------------------------------------

-- Opskriftens navn på spillerens eget sprog. Det engelske navn fra
-- Data.lua bruges kun, hvis spillet ikke kan slå navnet op.
local function RecipeName(id, recipe)
    local name
    if C_Spell and C_Spell.GetSpellName then
        local ok, n = pcall(C_Spell.GetSpellName, id)
        if ok then name = n end
    end
    if (type(name) ~= "string" or name == "") and GetSpellInfo then
        local ok, n = pcall(GetSpellInfo, id)
        if ok then name = n end
    end
    if type(name) ~= "string" or name == "" then name = recipe.n end
    if type(name) ~= "string" then name = "Recipe " .. tostring(id) end
    return name
end

-- Spillets build ("1.60.1.71346")
local function GameBuild()
    if not GetBuildInfo then return "?" end
    local version, build = GetBuildInfo()
    if version and build then return tostring(version) .. "." .. tostring(build) end
    return tostring(version or "?")
end

-- Forevers eget skill-krav for opskriften, som det står hos træneren.
-- Først det, der er samlet op på denne konto, ellers det indbyggede
-- (TrainerData.lua, bygget af tools/build-trainer-data.ps1).
local function TrainerReq(id)
    local t = ADB.trainerReq[id]
    if type(t) == "table" and type(t.r) == "number" and t.r > 0 then return t.r end
    local built = ns and ns.trainerReq and ns.trainerReq[id]
    if type(built) == "number" and built > 0 then return built end
    return nil
end

-- Krav, som forfatteren har slået op i hånden (fra 1.12.0; TrainerData.lua,
-- bygget fra tools/manual-requirements.csv). Trænerens krav vinder.
local function ManualReq(id)
    local v = ns and ns.manualReq and ns.manualReq[id]
    if type(v) == "number" and v > 0 then return v end
    return nil
end

-- Opskriften er aldrig orange; den starter ved den gule grænse ("-").
-- MakeEntry sætter det også, når et kendt krav ligger over den gule grænse.
local function NoOrange(id)
    return ns and ns.noOrange and ns.noOrange[id] == true or false
end

-- Opskriften er ikke implementeret i Forever endnu (NYI)
local function NotImplemented(id)
    return ns and ns.notImplemented and ns.notImplemented[id] == true or false
end

local function MakeEntry(profId, id, recipe)
    local name = RecipeName(id, recipe)

    -- Bekræftede Forever-tal går forud for bibliotekets
    local fixed = CONFIRMED[profId] and CONFIRMED[profId][name]
    if fixed then
        return {
            profId = profId, id = id, name = name,
            tiers = { fixed[1], fixed[2], fixed[3], fixed[4] },
            orange = fixed[1], yellow = fixed[2], learnReq = fixed[1],
            starred = false, placeholder = false, dropped = false, confirmed = true,
        }
    end

    local d = recipe.d
    local lib = (type(d) == "table" and d[2] and d[3] and d[4]) and d or nil   -- bibliotekets {orange, gul, grøn, grå}
    local req = recipe.q
    local borrowed = req ~= nil and recipe.b == true
    -- Kravet set hos en træner i Forever går forud for bibliotekets
    -- (som ofte mangler eller er lånt fra Vanilla). Orange er kravet.
    -- Derefter krav slået op i hånden, og opskrifter, der aldrig er orange.
    local trainer = TrainerReq(id)
    local manual = not trainer and ManualReq(id) or nil
    local known = trainer or manual
    local noOrange = not known and NoOrange(id)

    -- I Forever er den grønne grænse altid midten mellem gul og grå
    -- (bekræftet med Bolt of Silk Cloth og Heavy Silk Bandage). Bibliotekets
    -- gule tal er derimod tit regnet ud som midten mellem orange og grøn.
    local tiers, orange, yellow
    local placeholder, dropped = false, false
    local client = recipe.c   -- Forevers egne { gul, grå } fra klientdata (SkillLineAbility)
    if lib and type(client) == "table" and client[1] and client[2] then
        -- Forevers egne tal: gul og grå fra klientdata, grøn er midten.
        -- Orange (kravet) kommer stadig fra biblioteket.
        yellow = client[1]
        local grey = client[2]
        local green = math.floor((yellow + grey) / 2)
        placeholder = (req == nil or borrowed) and lib[1] == 1
        if placeholder then orange = req else orange = lib[1] end
        -- Et lånt Vanilla-krav over den gule grænse passer ikke til Forever
        -- (Bolt of Silk Cloth), og et krav over den grå grænse kan ikke passe.
        -- Forevers egne krav beholdes ellers, så opskriften er rød, indtil
        -- man kan lære den.
        if req and ((borrowed and req > yellow) or req > grey) then
            req, borrowed, dropped = nil, false, true
        end
        if known then
            orange, req, borrowed, dropped, placeholder = known, known, false, false, false
        elseif noOrange then
            -- Aldrig orange: kan læres ved den gule grænse (rød indtil da)
            orange, req, borrowed, dropped, placeholder = nil, yellow, false, false, false
        end
        -- Ligger kravet over den gule grænse, er opskriften aldrig orange
        -- ("-"). Er kravet ukendt, og er det kun bibliotekets orange tal,
        -- der ligger over gul, vides det ikke ("?").
        if orange and orange > yellow then
            orange = nil
            if req and req > yellow then noOrange = true end
        end
        tiers = { orange, yellow, green, grey }
    elseif lib then
        -- Uden Forevers egne tal: bibliotekets tal rettet efter Forevers regler
        local grey = lib[4]
        -- Bibliotekets regel: orange er kun en pladsholder, når requiredSkill
        -- mangler eller er lånt fra Vanilla, OG difficulty[1] == 1.
        placeholder = (req == nil or borrowed) and lib[1] == 1
        if placeholder then
            -- For pladsholder-opskrifter er bibliotekets "grønne" tal Forevers
            -- gule grænse (Bolt of Silk Cloth: 110), og grøn er midten mellem
            -- gul og grå (115).
            yellow = lib[3]
            local green = math.floor((yellow + grey) / 2)
            -- Kravet kan ikke ligge over den gule grænse. Gør et lånt
            -- Vanilla-krav det, passer det ikke til Forever og ignoreres.
            if req and req > yellow then
                req, borrowed, dropped = nil, false, true
            end
            orange = req
            tiers = { orange, yellow, green, grey }
        else
            -- Almindelige opskrifter: grøn og grå er rigtige, og gul regnes
            -- tilbage som 2 x grøn - grå (Heavy Silk Bandage: 180, ikke 195).
            -- Bibliotekets gule tal beholdes, hvis det passer med formlen.
            local green = lib[3]
            orange = lib[1]
            local y = 2 * green - grey
            if lib[2] == y or lib[2] == y + 1 then y = lib[2] end
            yellow = math.max(orange, math.min(y, green))
            tiers = { orange, yellow, green, grey }
        end
        if known then
            orange, req, borrowed, dropped, placeholder = known, known, false, false, false
            if yellow and orange > yellow then orange, noOrange = nil, true end
            tiers[1] = orange
        elseif noOrange then
            orange, req, borrowed, dropped, placeholder = nil, yellow, false, false, false
            tiers[1] = nil
        end
    end

    return {
        profId      = profId,
        id          = id,
        name        = name,
        tiers       = tiers,                  -- rettede tal {orange, gul, grøn, grå}
        orange      = orange,                 -- hvor opskriften bliver orange (kan være nil)
        yellow      = yellow,                 -- hvor den bliver gul (nil = ukendt)
        learnReq    = req or orange,          -- skill der skal til for at bruge den
        starred     = borrowed and true or false,
        placeholder = placeholder,
        dropped     = dropped,
        fromTrainer = trainer ~= nil,        -- kravet er Forevers eget (set hos en træner)
        fromManual  = manual ~= nil,         -- kravet er slået op i hånden
        noOrange    = noOrange and true or false, -- aldrig orange (vises som "-")
        -- Ikke implementeret i Forever endnu (vises ikke i tooltips). Lærer en
        -- træner den fra sig, er den implementeret alligevel.
        nyi         = trainer == nil and NotImplemented(id),
    }
end

local function SortKey(e)
    if e.orange then return e.orange end
    if e.yellow then return e.yellow end
    if e.tiers then return e.tiers[3] end
    return 9999
end

-- Sortering af opskrifter ("Sort recipes by" og knappen ved siden af).
-- "default" er rækkefølgen fra før 1.11.0: skill-kravet, og hvor det er
-- ukendt, det gule niveau. Ukendte tal står altid sidst, også faldende, og
-- ved lige tal sorteres efter navn.
local SORT_TIER = { orange = 1, yellow = 2, green = 3, grey = 4 }

local function NormSortBy(v)
    if v == "name" or SORT_TIER[v] then return v end
    return "default"
end

local function SortSetting()
    return NormSortBy(S.sortBy), S.sortDesc and true or false
end

local function SortValue(e, by)
    if by == "default" then
        local k = SortKey(e)
        if k ~= 9999 then return k end
        return nil
    end
    local t = SORT_TIER[by]
    return t and e.tiers and e.tiers[t] or nil
end

local function LowerName(e)
    return string.lower(e.name or "")
end

local function RecipeLess(a, b, by, desc)
    if by == "name" then
        local na, nb = LowerName(a), LowerName(b)
        if na ~= nb then
            if desc then return na > nb end
            return na < nb
        end
        return a.id < b.id
    end
    local va, vb = SortValue(a, by), SortValue(b, by)
    if va ~= vb then
        if va == nil then return false end
        if vb == nil then return true end
        if desc then return va > vb end
        return va < vb
    end
    local na, nb = LowerName(a), LowerName(b)
    if na ~= nb then return na < nb end
    return a.id < b.id
end

local function BuildIndex()
    local data = ns and ns.recipes
    if type(data) ~= "table" then return false, L.NO_DATA end

    local newIndex, recipes, reagents, profs = {}, 0, 0, {}
    local newProducts, nProducts = {}, 0
    local placeholders, dropped = 0, 0
    local profOf, byName, entries = {}, {}, {}
    for profId, list in pairs(data) do
        for id, recipe in pairs(list) do
            local entry = MakeEntry(profId, id, recipe)
            entries[#entries + 1] = entry
            recipes = recipes + 1
            if entry.placeholder then placeholders = placeholders + 1 end
            if entry.dropped then dropped = dropped + 1 end
            profOf[id] = profId
            local same = byName[entry.name]
            if not same then same = {}; byName[entry.name] = same end
            same[#same + 1] = id
            -- Opskrifter, der ikke er implementeret (NYI), vises ikke i
            -- tooltips, hverken under "Reagent for" eller "Crafted with". De
            -- står kun i entries (listen under Developer options).
            local shown = not entry.nyi
            for itemID, count in pairs(shown and recipe.r or {}) do
                local uses = newIndex[itemID]
                if not uses then
                    uses = {}
                    newIndex[itemID] = uses
                    reagents = reagents + 1
                end
                uses[#uses + 1] = { e = entry, n = count }
                profs[profId] = true
            end
            -- Det item, opskriften laver ("Crafted with")
            if shown and type(recipe.p) == "number" and type(recipe.r) == "table" and next(recipe.r) then
                local made = newProducts[recipe.p]
                if not made then
                    made = {}
                    newProducts[recipe.p] = made
                    nProducts = nProducts + 1
                end
                made[#made + 1] = { e = entry, m = recipe.m or 1, a = recipe.a and true or false, r = recipe.r }
            end
        end
    end
    for _, list in pairs(newProducts) do
        table.sort(list, function(a, b)
            local ka, kb = SortKey(a.e), SortKey(b.e)
            if ka ~= kb then return ka < kb end
            return a.e.name < b.e.name
        end)
    end

    for _, list in pairs(newIndex) do
        table.sort(list, function(a, b)
            local ka, kb = SortKey(a.e), SortKey(b.e)
            if ka ~= kb then return ka < kb end
            return a.e.name < b.e.name
        end)
    end

    if recipes == 0 then return false, L.NO_DATA end
    index, recipeCount, reagentCount, indexProfs = newIndex, recipes, reagents, profs
    products, productCount = newProducts, nProducts
    placeholderCount, droppedCount = placeholders, dropped
    recipeProf, recipeByName, allEntries = profOf, byName, entries
    return true
end

local lastError
local function EnsureIndex()
    if index then return true end
    local ok, built, why = pcall(BuildIndex)
    if not ok then why = built; built = false end
    if not built then
        if S.debug and why ~= lastError then Print(why) end
        lastError = why
        return false, why
    end
    return true
end

-- Opskrifter uden Forevers eget krav (ukendt eller lånt fra Vanilla), pr.
-- profession og sorteret efter skill. Bruges af /rst trainer og
-- oversigten under Developer options. Opskrifter med et krav slået op i
-- hånden, som aldrig er orange ("-") eller ikke er implementeret (NYI),
-- mangler ikke noget.
local function MissingByProfession()
    local byProf = {}
    if not EnsureIndex() then return byProf end
    for _, e in ipairs(allEntries) do
        if not e.fromTrainer and not e.fromManual and not e.noOrange and not e.nyi and not e.confirmed
            and (not e.learnReq or e.starred) then
            local list = byProf[e.profId]
            if not list then list = {}; byProf[e.profId] = list end
            list[#list + 1] = e
        end
    end
    for _, list in pairs(byProf) do
        table.sort(list, function(a, b)
            local ka, kb = SortKey(a), SortKey(b)
            if ka ~= kb then return ka < kb end
            return a.name < b.name
        end)
    end
    return byProf
end

-- Opskrifter, der ikke er implementeret i Forever endnu (NYI), sorteret
-- efter profession og navn. Vises under Developer options.
local function NotImplementedList()
    local list = {}
    if not EnsureIndex() then return list end
    for _, e in ipairs(allEntries) do
        if e.nyi then list[#list + 1] = e end
    end
    table.sort(list, function(a, b)
        if a.profId ~= b.profId then return ProfName(a.profId) < ProfName(b.profId) end
        return a.name < b.name
    end)
    return list
end

-- Krav og trænere, der er samlet op på kontoen, men ikke er bygget ind i
-- denne version (TrainerData.lua) endnu. Tallet starter forfra, når en ny
-- version har dem med.
local function NewCollected()
    local reqs, npcs = 0, 0
    local built = ns and ns.trainerReq or {}
    local manual = ns and ns.manualReq or {}
    for id, t in pairs(ADB.trainerReq) do
        if type(t) == "table" and type(t.r) == "number" and built[id] ~= t.r and manual[id] ~= t.r then
            reqs = reqs + 1
        end
    end
    local builtNpcs = ns and ns.trainerNPCs or {}
    for id, npc in pairs(ADB.trainerNPCs) do
        if type(npc) == "table" and not builtNpcs[id] then npcs = npcs + 1 end
    end
    return reqs, npcs
end

------------------------------------------------------------------------
-- Karakterens skill
------------------------------------------------------------------------

local function GetPlayerSkills()
    local skills, names = {}, {}

    -- Moderne API (Forever deler UI-kode med moderne WoW)
    if GetProfessions and GetProfessionInfo then
        local profs = { GetProfessions() }
        for i = 1, select("#", GetProfessions()) do
            local idx = profs[i]
            if idx then
                local name, _, rank, _, _, _, skillLine = GetProfessionInfo(idx)
                if type(skillLine) == "number" and type(rank) == "number" then
                    skills[skillLine] = rank
                    names[skillLine] = name
                end
            end
        end
    end

    -- Supplement: professions der ikke kom med ovenfor (fx First Aid)
    if C_TradeSkillUI and C_TradeSkillUI.GetProfessionInfoBySkillLineID then
        for id in pairs(PROFESSIONS) do
            if not skills[id] then
                local ok, info = pcall(C_TradeSkillUI.GetProfessionInfoBySkillLineID, id)
                if ok and type(info) == "table" and type(info.skillLevel) == "number" and info.skillLevel > 0 then
                    skills[id] = info.skillLevel
                    if type(info.professionName) == "string" then names[id] = info.professionName end
                end
            end
        end
    end

    -- Reserve: Classic-API
    if next(skills) == nil and GetNumSkillLines and GetSkillLineInfo then
        for i = 1, GetNumSkillLines() do
            local name, isHeader, _, rank = GetSkillLineInfo(i)
            if name and not isHeader then
                for id, p in pairs(PROFESSIONS) do
                    if name == p.name or name == profNameCache[id] then
                        skills[id] = rank
                        names[id] = name
                    end
                end
            end
        end
    end

    return skills, names
end

local function DifficultyColor(e, skill)
    if not skill then return COLOR.white end
    if e.learnReq and skill < e.learnReq then return COLOR.red end
    local t = e.tiers
    if not t then return COLOR.white end
    if skill < t[3] then
        if e.yellow and skill >= e.yellow then return COLOR.yellow end
        -- Ukendt krav: vi kan ikke afgøre om den er rød, orange eller gul
        if not e.learnReq then return COLOR.white end
        -- Kendt krav, men ukendt gul grænse: vises som orange
        return COLOR.orange
    end
    if skill < t[4] then return COLOR.green end
    return COLOR.grey
end

-- De fire skill-tal som almindelig tekst (chatten, /rst item og
-- tooltippen i oversigten under Developer options)
-- Det orange tal: kravet, "-" hvis opskriften aldrig er orange (den er gul
-- eller højere, når den kan læres), eller "?" hvis det ikke kendes
local function OrangeText(e)
    if e.orange then return tostring(e.orange) end
    if e.noOrange then return "-" end
    return "?"
end

local function TierText(e)
    local t = e.tiers
    if not t then return "|cff808080?|r" end
    local o = OrangeText(e)
    local y = e.yellow and tostring(e.yellow) or "?"
    if e.starred then o = o .. "*" end
    return string.format("|cff%s%s|r  |cff%s%s|r  |cff%s%d|r  |cff%s%d|r",
        COLOR.orange, o, COLOR.yellow, y, COLOR.green, t[3], COLOR.grey, t[4])
end

-- Skill-tallene i kolonner i rigtige tooltips (fra 1.10.2). Tooltippens
-- skrift har ikke lige brede cifre, og én tekst kan ikke højrestilles i
-- flere kolonner. Derfor står hvert tal i sit eget tekstfelt (FontString)
-- på tooltippen, højrestillet mod en fast kolonnekant regnet fra linjens
-- højre kant, og "*" står i sit eget felt lige efter det orange tal.
-- Linjens højre tekst er kun en usynlig pladsholder
-- (Interface\Common\spacer), så tooltippen bliver bred nok. Felterne
-- genbruges og skjules, når tooltippen ryddes (OnTooltipCleared).
local SPACER_TEX = "Interface\\Common\\spacer"
local tierPools = {}   -- [tooltip] = { used = antal, rows = { {5 felter}, ... }, metrics = {} }

local function HideTierRow(row)
    for _, fs in ipairs(row) do
        fs:Hide()
        fs:ClearAllPoints()
    end
end

local function HideTierCells(tooltip)
    local pool = tierPools[tooltip]
    if not pool then return end
    for _, row in ipairs(pool.rows) do HideTierRow(row) end
    pool.used = 0
end

local function TierPool(tooltip)
    local pool = tierPools[tooltip]
    if pool then return pool end
    pool = { used = 0, rows = {}, metrics = {} }
    tierPools[tooltip] = pool
    if tooltip.HookScript then
        pcall(tooltip.HookScript, tooltip, "OnTooltipCleared", HideTierCells)
    end
    return pool
end

-- Samme skrift og skygge som linjens højre tekst
local function MatchFont(fs, ref)
    local font, size, flags = ref:GetFont()
    if font and size then fs:SetFont(font, size, flags or "") end
    if ref.GetShadowOffset then
        local sx, sy = ref:GetShadowOffset()
        if sx then fs:SetShadowOffset(sx, sy) end
        local r, g, b, a = ref:GetShadowColor()
        if r then fs:SetShadowColor(r, g, b, a) end
    end
end

-- Kolonnebredde (tre af de bredeste cifre), stjernens bredde, mellemrum og
-- hvor bred pladsholder-teksturen tegnes pr. enhed. Måles én gang pr. skrift.
local function TierMetrics(pool, fs)
    local font, size, flags = fs:GetFont()
    local key = tostring(font) .. ":" .. tostring(size) .. ":" .. tostring(flags)
    local m = pool.metrics[key]
    if m then return m end
    local widest = 0
    for d = 0, 9 do
        fs:SetText(tostring(d))
        widest = math.max(widest, fs:GetStringWidth() or 0)
    end
    if widest <= 0 then return nil end
    fs:SetText("*")
    local star = fs:GetStringWidth() or 0
    if star <= 0 then star = widest * 0.6 end
    fs:SetText("|T" .. SPACER_TEX .. ":1:100|t")
    local k = (fs:GetStringWidth() or 0) / 100
    if k < 0.2 or k > 5 then k = 1 end
    m = { col = widest * 3, star = star, gap = widest, k = k }
    pool.metrics[key] = m
    return m
end

local function PlaceTierCells(tooltip, right, e, row)
    for _, fs in ipairs(row) do MatchFont(fs, right) end
    local m = TierMetrics(TierPool(tooltip), row[1])
    if not m then return false end
    local t = e.tiers
    local cells = {
        { OrangeText(e), COLOR.orange },
        { e.yellow and tostring(e.yellow) or "?", COLOR.yellow },
        { tostring(t[3]), COLOR.green },
        { tostring(t[4]), COLOR.grey },
    }
    -- Højre kant for hver kolonne, regnet fra linjens højre kant; der er
    -- altid plads til "*" efter det orange tal
    local step = m.col + m.gap
    local x = { -(3 * step + m.star), -2 * step, -step, 0 }
    for i = 1, 4 do
        local fs = row[i]
        fs:ClearAllPoints()
        fs:SetPoint("RIGHT", right, "RIGHT", x[i], 0)
        fs:SetText("|cff" .. cells[i][2] .. cells[i][1] .. "|r")
        fs:Show()
    end
    local star = row[5]
    star:ClearAllPoints()
    if e.starred then
        star:SetPoint("LEFT", right, "RIGHT", x[1], 0)
        star:SetText("|cff" .. COLOR.orange .. "*|r")
        star:Show()
    else
        star:Hide()
    end
    local total = 4 * m.col + 3 * m.gap + m.star
    right:SetText(string.format("|T%s:1:%d|t", SPACER_TEX, math.ceil(total / m.k) + 1))
    return true
end

-- Tilføjer en opskriftslinje med skill-tallene. Kolonner kun i rigtige
-- tooltips; ellers (chatten) almindelig tekst.
local function AddTierLine(tooltip, left, e)
    tooltip:AddDoubleLine(left, TierText(e))
    if not e.tiers or not tooltip.CreateFontString or not tooltip.NumLines then return end
    local name = tooltip.GetName and tooltip:GetName()
    if not name then return end
    local right = _G[name .. "TextRight" .. tooltip:NumLines()]
    if not right or not right.GetFont then return end
    local pool = TierPool(tooltip)
    local idx = pool.used + 1
    local row = pool.rows[idx]
    if not row then
        row = {}
        for i = 1, 5 do row[i] = tooltip:CreateFontString(nil, "ARTWORK", "GameTooltipText") end
        for i = 1, 4 do row[i]:SetJustifyH("RIGHT") end
        row[5]:SetJustifyH("LEFT")
        pool.rows[idx] = row
    end
    local ok, placed = pcall(PlaceTierCells, tooltip, right, e, row)
    if ok and placed then
        pool.used = idx
    else
        -- Noget gik galt: tilbage til almindelig tekst på linjen
        HideTierRow(row)
        right:SetText(TierText(e))
        if not ok and S and S.debug then Print(placed) end
    end
end

------------------------------------------------------------------------
-- Class-spells. ClassData.lua bygges af tools/build-class-data.ps1 ud fra
-- Forevers egne klientdata: [itemID] = { { s = spell, c = class, l = level, n = antal } }
------------------------------------------------------------------------

local CLASS_ICON_FILE = "Interface\\GLUES\\CHARACTERCREATE\\UI-CHARACTERCREATE-CLASSES"

local function ClassIcon(token, size)
    local c = CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[token]
    if not c then return "" end
    local function px(v) return math.floor(v * 256 + 0.5) end
    return string.format("|T%s:%d:%d:0:0:256:256:%d:%d:%d:%d|t", CLASS_ICON_FILE, size, size,
        px(c[1]), px(c[2]), px(c[3]), px(c[4]))
end

local function ClassName(token)
    local name = LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[token]
    if type(name) == "string" then return name end
    return token:sub(1, 1) .. token:sub(2):lower()
end

local function ClassColorHex(token)
    local c = (CUSTOM_CLASS_COLORS and CUSTOM_CLASS_COLORS[token]) or (RAID_CLASS_COLORS and RAID_CLASS_COLORS[token])
    if c and c.r then
        local function hex(v) return math.floor(v * 255 + 0.5) end
        return string.format("%02x%02x%02x", hex(c.r), hex(c.g), hex(c.b))
    end
    return "ffd100"
end

local function PlayerClass()
    if not UnitClass then return nil end
    local _, token = UnitClass("player")
    return token
end

-- Itemets class-spells, samlet pr. class og spellnavn (ranks bliver til én
-- linje med det laveste level). Resultatet gemmes, da det ikke ændrer sig.
local classCache = {}
local function ClassUses(itemID)
    local data = ns and ns.classReagents and ns.classReagents[itemID]
    if not data then return nil end
    if classCache[itemID] then return classCache[itemID] end

    local byClass, list = {}, {}
    for _, u in ipairs(data) do
        local c = byClass[u.c]
        if not c then
            c = { token = u.c, spells = {}, byName = {} }
            byClass[u.c] = c
            list[#list + 1] = c
        end
        local name = RecipeName(u.s, { n = "Spell " .. u.s })
        local sp = c.byName[name]
        if not sp then
            sp = { name = name, level = u.l, minN = u.n or 1, maxN = u.n or 1 }
            c.byName[name] = sp
            c.spells[#c.spells + 1] = sp
        else
            if u.l and (not sp.level or u.l < sp.level) then sp.level = u.l end
            sp.minN = math.min(sp.minN, u.n or 1)
            sp.maxN = math.max(sp.maxN, u.n or 1)
        end
    end
    for _, c in ipairs(list) do
        table.sort(c.spells, function(a, b)
            if (a.level or 0) ~= (b.level or 0) then return (a.level or 0) < (b.level or 0) end
            return a.name < b.name
        end)
    end
    classCache[itemID] = list
    return list
end

------------------------------------------------------------------------
-- Event-quests. EventData.lua er en håndskrevet liste:
-- ns.events[key] = { name, iconItem } og
-- ns.eventReagents[itemID] = { { e = event, q = quest, t = navn, n = antal } }
------------------------------------------------------------------------

local function EventIcon(key, size)
    local ev = ns and ns.events and ns.events[key]
    local icon
    if ev and ev.iconItem then
        if C_Item and C_Item.GetItemIconByID then
            local ok, v = pcall(C_Item.GetItemIconByID, ev.iconItem)
            if ok then icon = v end
        end
        if not icon and GetItemIcon then
            local ok, v = pcall(GetItemIcon, ev.iconItem)
            if ok then icon = v end
        end
    end
    icon = icon or UNKNOWN_ICON
    return string.format("|T%s:%d:%d:0:0:64:64:5:59:5:59|t", tostring(icon), size, size)
end

local function EventName(key)
    local ev = ns and ns.events and ns.events[key]
    return ev and ev.name or tostring(key)
end

-- Questens navn på spillerens sprog, ellers det engelske navn fra listen.
-- Gemmes ikke, da spillet først kender navnet, når questen er hentet.
local function QuestName(id, fallback)
    local title
    if C_QuestLog and C_QuestLog.GetTitleForQuestID then
        local ok, v = pcall(C_QuestLog.GetTitleForQuestID, id)
        if ok then title = v end
    end
    if (type(title) ~= "string" or title == "") and C_QuestLog and C_QuestLog.GetQuestInfo then
        local ok, v = pcall(C_QuestLog.GetQuestInfo, id)
        if ok then title = v end
    end
    if type(title) ~= "string" or title == "" then title = fallback or ("Quest " .. tostring(id)) end
    return title
end

-- Itemets event-quests, samlet pr. event (i den rækkefølge listen har dem)
local eventCache = {}
local function EventUses(itemID)
    local data = ns and ns.eventReagents and ns.eventReagents[itemID]
    if not data then return nil end
    if eventCache[itemID] then return eventCache[itemID] end
    local byEvent, list = {}, {}
    for _, u in ipairs(data) do
        local ev = byEvent[u.e]
        if not ev then
            ev = { key = u.e, quests = {} }
            byEvent[u.e] = ev
            list[#list + 1] = ev
        end
        ev.quests[#ev.quests + 1] = u
    end
    eventCache[itemID] = list
    return list
end

------------------------------------------------------------------------
-- Priser. De kommer fra Auctionator (valgfri) gennem dens offentlige API:
-- AH-prisen fra seneste scan og de vendor-priser, Auctionator har set hos
-- en vendor. Kender Auctionator ikke en vendor-pris, bruges normalprisen
-- fra VendorData.lua. Den billigste af vendor- og AH-prisen bruges, ligesom
-- Auctionator selv gør i profession-vinduet på Forever. Uden Auctionator
-- vises ingen priser.
------------------------------------------------------------------------

local AUCTIONATOR_CALLER = "Reagent Skill Tips"
local OLD_AGE  = 22   -- Auctionator giver ingen alder over 21 dage
local WARN_AGE = 10   -- ældre priser nævnes altid (Auctionator advarer også ved over 10 dage)
local pendingItemNames = false   -- et item-navn manglede; tooltippen opdateres, når det kommer

local function AuctionatorAPI()
    local a = rawget(_G, "Auctionator")
    local api = type(a) == "table" and type(a.API) == "table" and a.API.v1 or nil
    if type(api) == "table" and type(api.GetAuctionPriceByItemID) == "function" then return api end
    return nil
end

local function CallAuctionator(api, fn, itemID)
    local f = api[fn]
    if type(f) ~= "function" then return nil end
    local ok, v = pcall(f, AUCTIONATOR_CALLER, itemID)
    if ok and type(v) == "number" then return v end
    return nil
end

-- Prisen for ét stk.: den laveste af vendor-prisen og AH-prisen. Giver
-- pris, kilde, den anden (dyrere) pris og AH-prisens alder i dage.
local function ItemPrice(api, itemID)
    local vendor = CallAuctionator(api, "GetVendorPriceByItemID", itemID)
    if not vendor or vendor <= 0 then vendor = ns and ns.vendorPrices and ns.vendorPrices[itemID] or nil end
    local ah = CallAuctionator(api, "GetAuctionPriceByItemID", itemID)
    if ah and ah <= 0 then ah = nil end
    if vendor and (not ah or vendor <= ah) then return vendor, L.SRC_VENDOR, ah, nil end
    if ah then
        local age
        if type(api.GetAuctionAgeByItemID) == "function" then
            age = CallAuctionator(api, "GetAuctionAgeByItemID", itemID) or OLD_AGE
        end
        return ah, L.SRC_AH, vendor, age
    end
    return nil
end

-- Beløb i guld, sølv og kobber (med spillets mønt-ikoner, hvis muligt)
local function MoneyText(copper)
    local c = math.floor((copper or 0) + 0.5)
    local prefix = ""
    if c < 1 then c, prefix = 1, "< " end
    if GetCoinTextureString then
        local ok, s = pcall(GetCoinTextureString, c)
        if ok and type(s) == "string" and s ~= "" then return prefix .. s end
    end
    local g, s, cc = math.floor(c / 10000), math.floor(c / 100) % 100, c % 100
    local parts = {}
    if g > 0 then parts[#parts + 1] = g .. "|cffffd700g|r" end
    if s > 0 then parts[#parts + 1] = s .. "|cffc7c7cfs|r" end
    if cc > 0 or #parts == 0 then parts[#parts + 1] = cc .. "|cffeda55fc|r" end
    return prefix .. table.concat(parts, " ")
end

-- Itemets navn på spillerens sprog. Kender spillet det ikke endnu, hentes
-- det, og tooltippen opdateres, når det kommer (GET_ITEM_INFO_RECEIVED).
local function ItemName(itemID)
    local name
    if C_Item and C_Item.GetItemNameByID then
        local ok, v = pcall(C_Item.GetItemNameByID, itemID)
        if ok then name = v end
    end
    if (type(name) ~= "string" or name == "") and GetItemInfo then
        local ok, v = pcall(GetItemInfo, itemID)
        if ok then name = v end
    end
    if type(name) == "string" and name ~= "" then return name end
    pendingItemNames = true
    if C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, itemID) end
    return "Item " .. tostring(itemID)
end

------------------------------------------------------------------------
-- Tooltip: "Crafted with" for items, der kan craftes
------------------------------------------------------------------------

-- Opskriftens reagenser sorteret efter navn, evt. med pris pr. reagens
local function ReagentRows(u, api)
    local rows = {}
    for rid, n in pairs(u.r) do
        local row = { id = rid, n = n, name = ItemName(rid) }
        if api then row.price, row.src, row.other, row.age = ItemPrice(api, rid) end
        rows[#rows + 1] = row
    end
    table.sort(rows, function(a, b)
        if a.name ~= b.name then return a.name < b.name end
        return a.id < b.id
    end)
    return rows
end

-- Prisen pr. item for én opskrift: summen af de kendte reagens-priser
-- delt med antallet, opskriften laver. Giver også antal reagenser med og
-- uden pris og den ældste AH-pris (dage).
local function CraftCost(u, rows)
    local total, priced, missing, oldest = 0, 0, 0, nil
    for _, row in ipairs(rows) do
        if row.price then
            total = total + row.price * row.n
            priced = priced + 1
            if row.age and (not oldest or row.age > oldest) then oldest = row.age end
        else
            missing = missing + 1
        end
    end
    return total / math.max(1, u.m), priced, missing, oldest
end

local function AddCraftInfo(tooltip, itemID, forceExpanded)
    if not forceExpanded and (not S.enabled or not S.showCrafted) then return false end
    if not EnsureIndex() or not products then return false end
    local made = products[itemID]
    if not made then return false end

    local skills, localNames = GetPlayerSkills()
    local expanded = forceExpanded or (IsShiftKeyDown and IsShiftKeyDown())
    local api = (forceExpanded or S.showPrices) and AuctionatorAPI() or nil

    -- Egne professions først. Filteret for professions bruges ikke her:
    -- "Crafted with" er netop til items fra professions, man ikke selv har.
    -- Derefter den valgte sortering ("Sort recipes by").
    local list = {}
    for i, u in ipairs(made) do list[i] = u end
    local sortBy, sortDesc = SortSetting()
    table.sort(list, function(a, b)
        local oa, ob = skills[a.e.profId] ~= nil, skills[b.e.profId] ~= nil
        if oa ~= ob then return oa end
        if sortBy ~= "default" or sortDesc then return RecipeLess(a.e, b.e, sortBy, sortDesc) end
        local ka, kb = SortKey(a.e), SortKey(b.e)
        if ka ~= kb then return ka < kb end
        return a.e.id < b.e.id
    end)

    -- Kompakt visning: én linje med ikonerne og (hvis den kendes) prisen
    if S.compact and not expanded then
        local icons, seen = {}, {}
        for _, u in ipairs(list) do
            if not seen[u.e.profId] then
                seen[u.e.profId] = true
                icons[#icons + 1] = IconString(u.e.profId, 16)
            end
        end
        local left = L.CRAFTED_ICONS .. " " .. table.concat(icons, " ")
        local right
        if api then
            local per, priced, missing = CraftCost(list[1], ReagentRows(list[1], api))
            if priced > 0 and missing == 0 then right = MoneyText(per) end
        end
        if right then tooltip:AddDoubleLine(left, right, 1, 0.82, 0, 1, 1, 1)
        else tooltip:AddLine(left, 1, 0.82, 0) end
        return true
    end

    local shown = expanded and #list or math.min(#list, 3)
    -- bestComplete: billigste opskrift med alle priser. bestLower: laveste
    -- "mindst"-pris blandt opskrifter med mindst én pris. unpriced: en
    -- opskrift uden nogen priser (så vides det ikke, hvad der er billigst).
    local unpriced, bestComplete, bestLower, oldest = false, nil, nil, nil
    for i = 1, shown do
        local u = list[i]
        local p = u.e.profId
        local skill = skills[p]
        local right = skill and ("|cffffffff" .. skill .. "|r") or ("|cff808080" .. L.NOT_LEARNED .. "|r")
        tooltip:AddDoubleLine(IconString(p, 14) .. " " .. string.format(L.CRAFTED_WITH, ProfName(p, localNames)), right, 1, 0.82, 0)
        if u.m ~= 1 then
            tooltip:AddLine("    " .. string.format(u.a and L.MAKES_ABOUT or L.MAKES, u.m), 0.6, 0.6, 0.6)
        end

        local rows = ReagentRows(u, api)
        if not api then
            -- Uden priser: reagenserne med antal
            for _, row in ipairs(rows) do
                tooltip:AddDoubleLine("    " .. row.name, "|cff999999x" .. row.n .. "|r", 1, 1, 1)
            end
        else
            local per, priced, missing, age = CraftCost(u, rows)
            if age and (not oldest or age > oldest) then oldest = age end
            local costText
            if priced == 0 then
                costText = "|cff808080" .. L.NO_PRICES .. "|r"
                unpriced = true
            elseif missing > 0 then
                costText = "|cff808080" .. L.AT_LEAST .. "|r " .. MoneyText(per)
                if not bestLower or per < bestLower then bestLower = per end
            else
                costText = MoneyText(per)
                if not bestComplete or per < bestComplete then bestComplete = per end
                if not bestLower or per < bestLower then bestLower = per end
            end
            tooltip:AddDoubleLine("    " .. L.CRAFT_COST, costText, 1, 1, 1, 1, 1, 1)

            -- Med Shift: hvert reagens med pris og kilde
            if expanded then
                for _, row in ipairs(rows) do
                    local left = "        " .. row.name
                    if row.n > 1 then left = left .. " |cffbbbbbbx" .. row.n .. "|r" end
                    local r
                    if row.price then
                        r = MoneyText(row.price * row.n) .. " |cff808080" .. row.src
                        if row.other then
                            local otherSrc = (row.src == L.SRC_AH) and L.SRC_VENDOR or L.SRC_AH
                            r = r .. " (" .. otherSrc .. " " .. MoneyText(row.other * row.n) .. ")"
                        end
                        r = r .. "|r"
                    else
                        r = "|cff808080" .. L.NO_PRICE .. "|r"
                    end
                    tooltip:AddDoubleLine(left, r, 0.8, 0.8, 0.8)
                end
            end
        end
    end
    if shown < #list then
        tooltip:AddLine(string.format(L.MORE, #list - shown), 0.6, 0.6, 0.6)
    end

    if api then
        -- Hvad det koster at købe itemet, og hvad der er billigst
        local buy, buySrc, _, buyAge = ItemPrice(api, itemID)
        if buyAge and (not oldest or buyAge > oldest) then oldest = buyAge end
        if buy then
            tooltip:AddDoubleLine("    " .. L.BUY_PRICE, MoneyText(buy) .. " |cff808080" .. buySrc .. "|r", 1, 1, 1, 1, 1, 1)
            -- Den billigste opskrift er kendt, når en opskrift med alle priser
            -- ikke er dyrere end nogen anden opskrifts "mindst"-pris
            if not unpriced and bestComplete and bestComplete <= bestLower then
                local diff = buy - bestComplete
                if diff >= 0.5 then
                    tooltip:AddDoubleLine("    " .. L.CRAFT_SAVES, MoneyText(diff), 0.25, 0.75, 0.25, 0.25, 0.75, 0.25)
                elseif diff <= -0.5 then
                    tooltip:AddDoubleLine("    " .. L.BUY_SAVES, MoneyText(-diff), 1, 0.5, 0.25, 1, 0.5, 0.25)
                end
            elseif not unpriced and bestLower and bestLower - buy >= 0.5 then
                -- Selv de kendte reagenser koster mere end itemet
                tooltip:AddDoubleLine("    " .. L.BUY_SAVES_MIN, MoneyText(bestLower - buy), 1, 0.5, 0.25, 1, 0.5, 0.25)
            end
        else
            tooltip:AddDoubleLine("    " .. L.BUY_PRICE, "|cff808080" .. L.NOT_ON_AH .. "|r", 1, 1, 1)
        end
        -- Hvor gamle AH-priserne er (med Shift, eller altid når de er gamle)
        if oldest and (expanded or oldest > WARN_AGE) then
            local text
            if oldest >= OLD_AGE then text = L.PRICES_OLD
            elseif oldest == 0 then text = L.PRICES_TODAY
            elseif oldest == 1 then text = L.PRICES_DAY
            else text = string.format(L.PRICES_DAYS, oldest) end
            tooltip:AddLine("    " .. text, 0.6, 0.6, 0.6)
        end
    end
    return true
end

------------------------------------------------------------------------
-- Tooltip: "Reagent for"
------------------------------------------------------------------------

local function AddReagentInfo(tooltip, itemID, forceExpanded)
    if not S.enabled and not forceExpanded then return false end

    -- Opskrifter (professions) og class-spells, der bruger itemet
    local list = EnsureIndex() and index[itemID] or nil
    -- "all" = alle classes, "mine" = kun egen class, "off" = ingen class-spells
    local classMode = "all"
    if not forceExpanded then
        if not S.showClassSpells then
            classMode = "off"
        elseif S.onlyMyClass then
            classMode = "mine"
        end
    end
    local classUses = classMode ~= "off" and ClassUses(itemID) or nil
    local eventUses = (forceExpanded or S.showEvents) and EventUses(itemID) or nil
    if not list and not classUses and not eventUses then return false end
    list = list or {}
    local eventAll = eventUses or {}

    local skills, localNames = GetPlayerSkills()

    -- Gruppér pr. profession. "Reagent for" viser altid alle professions,
    -- der bruger itemet; filteret bestemmer kun, hvilke opskrifter der vises.
    local groups, order, all, seen = {}, {}, {}, {}
    for _, ref in ipairs(list) do
        local p = ref.e.profId
        if not seen[p] then
            seen[p] = true
            all[#all + 1] = p
        end
        -- "Only my own professions": alle egne professions vises, og listen
        -- med fravalgte professions bruges ikke. Ellers bestemmer listen.
        local wanted
        if forceExpanded then
            wanted = true
        elseif S.showUnlearned then
            wanted = not S.hiddenProfs[p]
        else
            wanted = skills[p] ~= nil
        end
        if wanted then
            local g = groups[p]
            if not g then
                g = {}
                groups[p] = g
                order[#order + 1] = p
            end
            g[#g + 1] = ref
        end
    end

    -- Dine egne professions først, derefter alfabetisk
    local function OwnFirst(a, b)
        local la, lb = skills[a] ~= nil, skills[b] ~= nil
        if la ~= lb then return la end
        return ProfName(a, localNames) < ProfName(b, localNames)
    end
    table.sort(order, OwnFirst)
    table.sort(all, OwnFirst)

    -- Opskrifterne i den valgte rækkefølge. Listerne fra indekset står
    -- allerede i standardrækkefølgen (stigende); grupperne er nye tabeller,
    -- så de kan sorteres uden at røre indekset.
    local sortBy, sortDesc = SortSetting()
    if sortBy ~= "default" or sortDesc then
        local function Less(x, y) return RecipeLess(x.e, y.e, sortBy, sortDesc) end
        for _, g in pairs(groups) do table.sort(g, Less) end
    end

    -- Class-spells: ikonerne viser alle classes, der bruger itemet, og
    -- indstillingen bestemmer, hvilke classes der får en sektion. Din egen
    -- class først, derefter alfabetisk.
    local playerClass = PlayerClass()
    local classAll, classShown = classUses or {}, {}
    table.sort(classAll, function(a, b)
        local oa, ob = a.token == playerClass, b.token == playerClass
        if oa ~= ob then return oa end
        return ClassName(a.token) < ClassName(b.token)
    end)
    for _, c in ipairs(classAll) do
        if classMode == "all" or c.token == playerClass then classShown[#classShown + 1] = c end
    end

    local expanded = forceExpanded or (IsShiftKeyDown and IsShiftKeyDown())
    local maxLines = math.max(1, tonumber(S.maxPerProfession) or DEFAULTS.maxPerProfession)
    local showNumbers = forceExpanded or not S.hideNumbers

    -- Overskrift med ikoner for alle professions og classes, også dem filteret skjuler
    local icons = {}
    for i, p in ipairs(all) do icons[i] = IconString(p, 16) end
    for _, c in ipairs(classAll) do
        local icon = ClassIcon(c.token, 16)
        if icon ~= "" then icons[#icons + 1] = icon end
    end
    for _, ev in ipairs(eventAll) do icons[#icons + 1] = EventIcon(ev.key, 16) end
    local header = L.REAGENT_FOR .. " " .. table.concat(icons, " ")
    -- Ingen tom linje før "Reagent for:", så den ligger lige under spillets linjer

    -- Filteret skjuler alt: kun ikonlinjen (Shift viser ikke mere)
    if #order == 0 and #classShown == 0 and #eventAll == 0 then
        tooltip:AddLine(header, 1, 0.82, 0)
        return true
    end

    -- Kompakt visning: uden Shift kun ikonlinjen (uden "hold Shift", så
    -- tooltippen ikke bliver bredere; det står i indstillingerne i stedet)
    if S.compact and not expanded then
        tooltip:AddLine(header, 1, 0.82, 0)
        return true
    end
    tooltip:AddLine(header, 1, 0.82, 0)

    local hidden, needScan = 0, false
    for _, p in ipairs(order) do
        local g, skill = groups[p], skills[p]

        -- Flueben/kryds kun i egne professions, som addonnen har set i
        -- profession-vinduet (ellers vides det ikke, hvad karakteren kender)
        local mark = S.showKnown and skill and S.scannedProfs and S.scannedProfs[p]
        if S.showKnown and skill and not mark then needScan = true end

        local right = skill and ("|cffffffff" .. skill .. "|r")
            or ("|cff808080" .. L.NOT_LEARNED .. "|r")
        tooltip:AddDoubleLine(IconString(p, 14) .. " " .. ProfName(p, localNames), right, 1, 0.82, 0)

        -- Grå opskrifter kan skjules helt, også med Shift (ikke i chatten,
        -- /rst item, som viser alt). Uden Shift vises et udsnit: de første
        -- opskrifter, der ikke er grå, i den valgte rækkefølge; er der for
        -- få, fyldes op med dem, der senest blev grå (højeste grå grænse).
        -- Udsnittet står i den valgte rækkefølge. "+N more (hold Shift)"
        -- tæller kun de opskrifter, Shift viser.
        local shown = g
        if S.hideGrey and skill and not forceExpanded then
            shown = {}
            for _, ref in ipairs(g) do
                if DifficultyColor(ref.e, skill) ~= COLOR.grey then shown[#shown + 1] = ref end
            end
        end
        local available = #shown
        if not expanded then
            if #shown > maxLines then
                local cut = {}
                if skill then
                    local pick, nPick, greys = {}, 0, {}
                    for i, ref in ipairs(shown) do
                        if DifficultyColor(ref.e, skill) ~= COLOR.grey then
                            if nPick < maxLines then pick[i] = true; nPick = nPick + 1 end
                        else
                            greys[#greys + 1] = i
                        end
                    end
                    if nPick < maxLines then
                        local function GreyLevel(i)
                            local t = shown[i].e.tiers
                            return (t and t[4]) or SortKey(shown[i].e)
                        end
                        table.sort(greys, function(x, y)
                            local gx, gy = GreyLevel(x), GreyLevel(y)
                            if gx ~= gy then return gx > gy end
                            return x > y
                        end)
                        for k = 1, math.min(#greys, maxLines - nPick) do pick[greys[k]] = true end
                    end
                    for i, ref in ipairs(shown) do
                        if pick[i] then cut[#cut + 1] = ref end
                    end
                else
                    for i = 1, maxLines do cut[i] = shown[i] end
                end
                shown = cut
            end
        end

        if #shown == 0 then
            tooltip:AddLine("    " .. L.ALL_GREY, 0.5, 0.5, 0.5)
        end
        for _, ref in ipairs(shown) do
            local e = ref.e
            local left = "    "
            if mark then left = left .. (S.known[e.id] and ICON_KNOWN or ICON_UNKNOWN) .. " " end
            left = left .. "|cff" .. DifficultyColor(e, skill) .. e.name .. "|r"
            if S.showCounts and ref.n and ref.n > 1 then
                left = left .. " |cffbbbbbbx" .. ref.n .. "|r"
            end
            if showNumbers then
                -- Kolonner i rigtige tooltips; almindelig tekst i chatten (/rst item)
                AddTierLine(tooltip, left, e)
            else
                tooltip:AddLine(left)
            end
        end
        hidden = hidden + (available - #shown)
    end

    -- Class-spells: class-navn i class-farve, derefter spells med level.
    -- Spells, din egen class endnu ikke har level til, vises med rødt.
    local playerLevel = UnitLevel and UnitLevel("player") or nil
    for _, c in ipairs(classShown) do
        local own = c.token == playerClass
        local right = own and ("|cffffffff" .. L.YOUR_CLASS .. "|r") or ""
        tooltip:AddDoubleLine(ClassIcon(c.token, 14) .. " |cff" .. ClassColorHex(c.token) .. ClassName(c.token) .. "|r", right)

        local count = #c.spells
        if not expanded and count > maxLines then count = maxLines end
        for i = 1, count do
            local sp = c.spells[i]
            local color = COLOR.white
            if own and sp.level and playerLevel and playerLevel < sp.level then color = COLOR.red end
            local left = "    |cff" .. color .. sp.name .. "|r"
            if S.showCounts and sp.maxN > 1 then
                local n = (sp.minN == sp.maxN) and tostring(sp.maxN) or (sp.minN .. "-" .. sp.maxN)
                left = left .. " |cffbbbbbbx" .. n .. "|r"
            end
            if showNumbers and sp.level then
                tooltip:AddDoubleLine(left, "|cffbbbbbb" .. string.format(L.LEVEL, sp.level) .. "|r")
            else
                tooltip:AddLine(left)
            end
        end
        hidden = hidden + (#c.spells - count)
    end

    -- Event-quests: eventets navn og ikon, derefter quests med antal
    for _, ev in ipairs(eventAll) do
        tooltip:AddLine(EventIcon(ev.key, 14) .. " " .. EventName(ev.key), 1, 0.82, 0)
        local count = #ev.quests
        if not expanded and count > maxLines then count = maxLines end
        for i = 1, count do
            local u = ev.quests[i]
            local left = "    |cffffffff" .. QuestName(u.q, u.t) .. "|r"
            if S.showCounts and u.n and u.n > 1 then
                left = left .. " |cffbbbbbbx" .. u.n .. "|r"
            end
            tooltip:AddLine(left)
        end
        hidden = hidden + (#ev.quests - count)
    end

    -- "*" efter et tal (krav lånt fra Vanilla) forklares ikke i tooltippen,
    -- så den holdes kort. Forklaringen står i README og på CurseForge.
    if hidden > 0 then tooltip:AddLine(string.format(L.MORE, hidden), 0.6, 0.6, 0.6) end
    if needScan then tooltip:AddLine(L.SCAN_HINT, 0.6, 0.6, 0.6) end
    return true
end

-- Baggrundens gennemsigtighed. Bruges kun i tooltips, hvor addonet har
-- tilføjet linjer, og nulstilles, når tooltippen ryddes eller skjules.
-- 0 % giver en helt fast baggrund. Blizzards baggrundsbillede er selv en
-- smule gennemsigtigt (også med alpha 1). I moderne tooltips beholder vi
-- derfor Blizzards baggrund (samme farve og mønster) og lægger et sort lag
-- bag den. Begge får den valgte alpha, så 0 % ser ud som Blizzards tooltip
-- over en mørk baggrund, og 100 % er helt gennemsigtig.
-- Tekst, ikoner og kant røres ikke.
local fadedTips = {}   -- [tooltip] = { kind, ... } med Blizzards værdier før ændringen
local backing = {}     -- [tooltip] = vores sorte lag bag Blizzards baggrund

local function Backing(tooltip)
    local bg = backing[tooltip]
    if not bg then
        -- Nederste lag i NineSlice-rammen. Blizzards midterstykke ligger over.
        bg = tooltip.NineSlice:CreateTexture(nil, "BACKGROUND", nil, -8)
        bg:Hide()
        backing[tooltip] = bg
    end
    return bg
end

local function ResetTooltipFade(tooltip)
    local saved = fadedTips[tooltip]
    if not saved then return end
    fadedTips[tooltip] = nil
    if saved.kind == "nineslice" then
        local center = tooltip.NineSlice and tooltip.NineSlice.Center
        if center then
            center:SetAlpha(saved.ta)
            if saved.layer then center:SetDrawLayer(saved.layer, saved.sub or 0) end
        end
        if backing[tooltip] then backing[tooltip]:Hide() end
    elseif saved.kind == "backdrop" then
        local r, g, b = tooltip:GetBackdropColor()
        if r then tooltip:SetBackdropColor(r, g, b, saved.a) end
    end
end

local function ApplyTooltipFade(tooltip)
    local t = math.max(0, math.min(100, tonumber(S.tooltipTransparency) or 0))
    local alpha = 1 - t / 100
    local center = tooltip.NineSlice and tooltip.NineSlice.Center
    if center and center.SetAlpha and center.GetDrawLayer and tooltip.NineSlice.CreateTexture then
        -- Moderne tooltips: sort lag bag Blizzards midterstykke, begge med
        -- den valgte alpha
        local saved = fadedTips[tooltip]
        if not saved then
            local layer, sub = center:GetDrawLayer()
            saved = { kind = "nineslice", ta = center:GetAlpha() or 1, layer = layer, sub = sub }
            fadedTips[tooltip] = saved
        end
        -- Blizzards midterstykke skal tegnes over det sorte lag
        if saved.layer == "BACKGROUND" and (tonumber(saved.sub) or 0) <= -8 then
            center:SetDrawLayer("BACKGROUND", -7)
        end
        local bg = Backing(tooltip)
        bg:ClearAllPoints()
        bg:SetAllPoints(center)
        if bg.SetColorTexture then bg:SetColorTexture(0, 0, 0, alpha) else bg:SetTexture(0, 0, 0, alpha) end
        bg:Show()
        center:SetAlpha(alpha)
    elseif tooltip.GetBackdropColor and tooltip.SetBackdropColor then
        -- Ældre tooltips med backdrop: baggrundsfarvens alpha sættes direkte
        local r, g, b, a = tooltip:GetBackdropColor()
        if r then
            if not fadedTips[tooltip] then fadedTips[tooltip] = { kind = "backdrop", a = a or 1 } end
            tooltip:SetBackdropColor(r, g, b, alpha)
        end
    end
end

local function OnTooltipItem(tooltip, data)
    if tooltip ~= GameTooltip and tooltip ~= ItemRefTooltip then return end
    if tooltip.IsForbidden and tooltip:IsForbidden() then return end

    local itemID = data and data.id
    if itemID ~= nil and issecretvalue and issecretvalue(itemID) then return end

    if type(itemID) ~= "number" and tooltip.GetItem then
        local _, link = tooltip:GetItem()
        if link then
            if C_Item and C_Item.GetItemInfoInstant then
                itemID = C_Item.GetItemInfoInstant(link)
            elseif GetItemInfoInstant then
                itemID = GetItemInfoInstant(link)
            end
        end
    end
    if type(itemID) ~= "number" then return end

    -- "Crafted with" (hvordan itemet laves) før "Reagent for" (hvad det bruges til)
    local okCraft, crafted = pcall(AddCraftInfo, tooltip, itemID)
    if not okCraft and S.debug then Print(crafted) end
    local ok, result = pcall(AddReagentInfo, tooltip, itemID)
    if not ok and S.debug then Print(result) end
    if (okCraft and crafted) or (ok and result) then
        shownOn[tooltip] = true
        local okFade, err = pcall(ApplyTooltipFade, tooltip)
        if not okFade and S.debug then Print(err) end
    end
end

local function Safe(desc, fn)
    local ok, err = pcall(fn)
    if not ok then loadErrors[#loadErrors + 1] = desc .. ": " .. tostring(err) end
    return ok
end

local hooked = false
if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType then
    hooked = Safe("TooltipDataProcessor", function()
        TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, OnTooltipItem)
    end)
end
if not hooked then
    for _, tt in ipairs({ GameTooltip, ItemRefTooltip }) do
        if tt and tt.HookScript then
            Safe("OnTooltipSetItem", function()
                tt:HookScript("OnTooltipSetItem", function(self) OnTooltipItem(self, nil) end)
            end)
        end
    end
end

for _, tt in ipairs({ GameTooltip, ItemRefTooltip }) do
    if tt and tt.HookScript then
        Safe("OnTooltipCleared", function()
            tt:HookScript("OnTooltipCleared", function(self)
                shownOn[self] = nil
                pcall(ResetTooltipFade, self)
            end)
        end)
        Safe("OnHide", function()
            tt:HookScript("OnHide", function(self) pcall(ResetTooltipFade, self) end)
        end)
    end
end

------------------------------------------------------------------------
-- Fælles UI-hjælpere
------------------------------------------------------------------------

local ToggleSettings   -- defineres længere nede

local function CopyTable(t)
    local c = {}
    for k, v in pairs(t or {}) do c[k] = v end
    return c
end

------------------------------------------------------------------------
-- Minimap-knap
------------------------------------------------------------------------

local minimapButton
local minimapPlaced   -- { x, y }: hvor addonet selv satte knappen sidst

-- Placeringen er en vinkel (grader) og gemmes for hele kontoen (fra 1.10.2),
-- fordi minimap'ens udseende normalt er det samme på alle karakterer.
local function MinimapAngle()
    local a = ADB and ADB.minimapAngle
    if type(a) ~= "number" then a = DEFAULTS.minimapAngle end
    return a
end

-- Om kanten i en kvart af minimap er rund. Minimap-addons som SexyMap
-- fortæller formen via GetMinimapShape(): "ROUND", "SQUARE",
-- "CORNER-<hjørne>" (kun det hjørne er rundt), "SIDE-<side>" (den side er
-- rund) og "TRICORNER-<hjørne>" (alt er rundt undtagen det modsatte hjørne).
local function MinimapQuarterRound(shape, top, right)
    if type(shape) ~= "string" or shape == "ROUND" then return true end
    if shape == "SQUARE" then return false end
    local kind, where = shape:match("^(%u+)%-(%u+)$")
    local v, h = top and "TOP" or "BOTTOM", right and "RIGHT" or "LEFT"
    if kind == "CORNER" then return where == v .. h end
    if kind == "SIDE" then return where == v or where == h end
    if kind == "TRICORNER" then
        local ov, oh = top and "BOTTOM" or "TOP", right and "LEFT" or "RIGHT"
        return where ~= ov .. oh
    end
    return true
end

-- Sætter knappen på minimap'ens kant i den gemte vinkel: på cirklen ved en
-- rund kant og på kvadratets kant ved en firkantet (som andre minimap-knapper).
-- Måles hver gang, så den følger med, når minimap skifter størrelse eller form.
local function UpdateMinimapPosition()
    if not minimapButton or not Minimap then return end
    local angle = math.rad(MinimapAngle())
    local cx, cy = math.cos(angle), math.sin(angle)
    local hw = (Minimap:GetWidth() or 140) / 2 + 5
    local hh = (Minimap:GetHeight() or 140) / 2 + 5
    local shape = "ROUND"
    if GetMinimapShape then
        local ok, s = pcall(GetMinimapShape)
        if ok and s then shape = s end
    end
    local x, y
    if MinimapQuarterRound(shape, cy > 0, cx >= 0) then
        x, y = cx * hw, cy * hh
    else
        -- Firkantet: retningen ganges ud til diagonalen og klippes ved
        -- kanten; hjørnerne trækkes lidt ind, så knappen ikke stikker ud
        local dw, dh = math.sqrt(2) * hw - 10, math.sqrt(2) * hh - 10
        x = math.max(-hw, math.min(hw, cx * dw))
        y = math.max(-hh, math.min(hh, cy * dh))
    end
    minimapButton:ClearAllPoints()
    minimapButton:SetPoint("CENTER", Minimap, "CENTER", x, y)
    minimapPlaced = { x = x, y = y }
end

local function OnDragUpdate()
    local mx, my = Minimap:GetCenter()
    local px, py = GetCursorPosition()
    local scale = Minimap:GetEffectiveScale()
    px, py = px / scale, py / scale
    ADB.minimapAngle = math.deg(math.atan2(py - my, px - mx)) % 360
    UpdateMinimapPosition()
end

-- Har et andet addon (fx SexyMap) flyttet knappen, gemmes dens vinkel ved
-- logout, så den står samme sted næste gang. Står den, hvor addonet selv
-- satte den, ændres intet (ellers ville vinklen flytte sig ved firkantede
-- kanter).
local function SaveMovedMinimapButton()
    local b = minimapButton
    if not b or not b:IsShown() or not Minimap then return end
    local point, rel, _, x, y = b:GetPoint(1)
    if point == "CENTER" and rel == Minimap and minimapPlaced and x and y
        and math.abs(x - minimapPlaced.x) < 0.5 and math.abs(y - minimapPlaced.y) < 0.5 then
        return
    end
    local bx, by = b:GetCenter()
    local mx, my = Minimap:GetCenter()
    if not (bx and by and mx and my) then return end
    local bs, ms = b:GetEffectiveScale(), Minimap:GetEffectiveScale()
    bx, by, mx, my = bx * bs, by * bs, mx * ms, my * ms
    if math.abs(bx - mx) < 1 and math.abs(by - my) < 1 then return end
    ADB.minimapAngle = math.deg(math.atan2(by - my, bx - mx)) % 360
end

local function CreateMinimapButton()
    if minimapButton or not Minimap then return end
    local b = CreateFrame("Button", "ReagentSkillTipsMinimapButton", Minimap)
    b:SetSize(31, 31)
    b:SetFrameStrata("MEDIUM")
    b:SetFrameLevel(8)
    b:RegisterForClicks("AnyUp")
    b:RegisterForDrag("LeftButton")
    b:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")

    -- Samme opbygning som andre minimap-ikoner (som LibDBIcon):
    -- mørk baggrund, ikonet i midten og Blizzards guldring ovenpå.
    local bg = b:CreateTexture(nil, "BACKGROUND")
    bg:SetSize(24, 24)
    bg:SetPoint("CENTER")
    bg:SetTexture("Interface\\Minimap\\UI-Minimap-Background")

    local icon = b:CreateTexture(nil, "ARTWORK")
    icon:SetSize(20, 20)
    icon:SetPoint("CENTER")
    icon:SetTexture(MINIMAP_ICON)
    b.icon = icon

    local border = b:CreateTexture(nil, "OVERLAY")
    border:SetSize(50, 50)
    border:SetPoint("TOPLEFT")
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    b.border = border

    b:SetScript("OnClick", function() ToggleSettings() end)
    b:SetScript("OnDragStart", function(self)
        self:LockHighlight()
        self:SetScript("OnUpdate", OnDragUpdate)
    end)
    b:SetScript("OnDragStop", function(self)
        self:SetScript("OnUpdate", nil)
        self:UnlockHighlight()
    end)
    b:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:AddLine("Reagent Skill Tips")
        GameTooltip:AddLine("Click: settings", 1, 1, 1)
        GameTooltip:AddLine("Drag: move this button", 1, 1, 1)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)

    minimapButton = b
    UpdateMinimapPosition()
    if S.showMinimap then b:Show() else b:Hide() end
    -- Følg med, når minimap skifter størrelse (fx SexyMap)
    if Minimap.HookScript then
        pcall(Minimap.HookScript, Minimap, "OnSizeChanged", function() pcall(UpdateMinimapPosition) end)
    end
    -- Minimap-addons sætter form og størrelse, når de selv starter, måske
    -- efter os, så placeringen sættes igen lidt efter login
    if C_Timer and C_Timer.After then
        for _, delay in ipairs({ 1, 5 }) do
            C_Timer.After(delay, function() pcall(UpdateMinimapPosition) end)
        end
    end
end

local function SetMinimapShown(show)
    S.showMinimap = show and true or false
    if not minimapButton then CreateMinimapButton() end
    if minimapButton then
        if S.showMinimap then minimapButton:Show() else minimapButton:Hide() end
    end
end

------------------------------------------------------------------------
-- Indstillinger. Samme indhold bruges i popup-vinduet og under
-- Options -> AddOns. Moderne, fladt og kompakt design (skifer og stålblå)
-- tegnet med ensfarvede flader: sidebar med faner, kort med kontakter,
-- et segmenteret valg, egen slider og (i popup-vinduet) en forhåndsvisning
-- af tooltippen. Ændringer gemmes først, når man trykker Save.
------------------------------------------------------------------------

local function SettingsProfessions()
    local list = {}
    if EnsureIndex() then
        for p in pairs(indexProfs) do list[#list + 1] = p end
    end
    if #list == 0 then
        for _, p in ipairs(DEFAULT_PROFS) do list[#list + 1] = p end
    end
    local _, names = GetPlayerSkills()
    table.sort(list, function(a, b) return ProfName(a, names) < ProfName(b, names) end)
    return list, names
end

-- Kontakterne: tekst, forklaring (vises, når man holder musen over) og
-- 'invert', når kontakten er det modsatte af feltet.
local CHECKS = {
    enabled = { label = "Show info in tooltips",
        tip = "Turn all Reagent Skill Tips lines in item tooltips on or off." },
    compact = { label = "Compact view",
        tip = "Show only the \"Reagent for\" and \"Crafted with\" lines with the icons. Hold Shift while you hover over an item to see the recipes." },
    showCounts = { label = "Show reagent counts",
        tip = "Show how many of the item a recipe, spell or quest uses (x2), when it is more than one." },
    hideNumbers = { label = "Show skill numbers", invert = true,
        tip = "Show the four skill levels (orange, yellow, green and grey) next to each recipe." },
    hideGrey = { label = "Show grey recipes", invert = true,
        tip = "When this is off, recipes that give no skill-ups in your own professions are hidden, also when you hold Shift." },
    showKnown = { label = "Mark known recipes",
        tip = "Green check for recipes this character knows, red cross for recipes it does not know yet. Open each profession window once so the addon can see your recipes." },
    showUnlearned = { label = "Only my own professions", invert = true,
        tip = "Show all professions this character has learned and no others. The list below is not used while this is on." },
    showEvents = { label = "Show event quests",
        tip = "Show which event quests use the item, for example the Darkmoon Faire quests where you turn in items for prize tickets." },
    showCrafted = { label = "Show how items are crafted",
        tip = "Show a \"Crafted with\" section on items that a profession can make: the profession and the reagents. Also for professions you do not have." },
    showPrices = { label = "Show prices (Auctionator)",
        tip = "Show what it costs to craft the item, what it costs to buy it, and which is cheaper. The prices come from Auctionator's latest auction house scan and the vendor prices it has seen. Each reagent uses the cheaper of the vendor and AH price. Hold Shift to see the price of each reagent. Needs Auctionator." },
    collectTrainer = { label = "Collect skill requirements at trainers",
        tip = "When this is on, the addon reads the skill each recipe requires when you open a profession trainer, and saves it for your whole account. Those recipes then show WoW: Forever's own requirement. Off by default." },
    showMinimap = { label = "Show minimap icon",
        tip = "Show the Reagent Skill Tips button at the minimap. You can always open the settings with /rst config." },
}

-- Felter der redigeres i vinduet (ud over de fravalgte professions)
local SETTING_KEYS = {
    "enabled", "compact", "showCounts", "hideNumbers", "hideGrey", "showKnown",
    "showUnlearned", "showClassSpells", "onlyMyClass", "showEvents", "showCrafted",
    "showPrices", "showMinimap", "maxPerProfession", "tooltipTransparency",
    "sortBy", "sortDesc",
}

local TRANSPARENCY_STEP = 5

-- Tekst til /rst classes og hjælpen
local function ClassModeText()
    if not S.showClassSpells then return "off" end
    return S.onlyMyClass and "only my class" or "all classes"
end

local function NormValue(key, v)
    if key == "maxPerProfession" then
        return math.max(1, math.min(MAX_LINES, math.floor(tonumber(v) or DEFAULTS.maxPerProfession)))
    end
    if key == "tooltipTransparency" then
        -- 0-100 %, afrundet til nærmeste trin
        local n = tonumber(v) or DEFAULTS.tooltipTransparency
        n = math.floor(n / TRANSPARENCY_STEP + 0.5) * TRANSPARENCY_STEP
        return math.max(0, math.min(100, n))
    end
    if key == "sortBy" then return NormSortBy(v) end
    return v and true or false
end

-- Oversigten under Developer options: hvor man kan lære en opskrift, der
-- mangler Forevers krav. Trænerne fra LibProfessionDB (SourceData.lua) er
-- fra WotLK/Cata-databaserne, så de passer ikke altid til Forever. Zone og
-- position kendes for de trænere, nogen har besøgt med indsamlingen slået til.
local WOWHEAD_SPELL = "https://www.wowhead.com/forever/spell=%d"

local function KnownNPC(id)
    local npc = ADB.trainerNPCs[id]
    if type(npc) ~= "table" then npc = ns and ns.trainerNPCs and ns.trainerNPCs[id] end
    return type(npc) == "table" and npc or nil
end

-- Navn og sted ("Ironforge 51.2, 42.8") for en NPC
local function NpcText(id)
    local npc = KnownNPC(id)
    local name = (npc and npc.n) or (ns and ns.sourceNames and ns.sourceNames[id]) or ("NPC " .. tostring(id))
    local where = ""
    if npc and npc.z then
        where = npc.z
        if npc.x and npc.y then where = string.format("%s %.1f, %.1f", npc.z, npc.x, npc.y) end
    end
    return name, where
end

-- Højst 'max' NPC'er som linjer i tooltippen, og "and N more" for resten
local function AddNpcLines(tip, ids, total, max)
    local shown = 0
    for _, id in ipairs(ids) do
        if shown >= max then break end
        local name, where = NpcText(id)
        tip:AddDoubleLine("  " .. name, where, 1, 1, 1, 0.7, 0.7, 0.7)
        shown = shown + 1
    end
    local rest = (total or #ids) - shown
    if rest > 0 then tip:AddLine(string.format("  and %d more", rest), 0.6, 0.6, 0.6) end
end

local function ShowMissingRecipeTip(owner, e)
    local tip = GameTooltip
    tip:SetOwner(owner, "ANCHOR_RIGHT")
    tip:SetText(e.name, 1, 1, 1)
    local status
    if not e.learnReq then status = "skill requirement unknown (?)"
    else status = string.format("borrowed skill requirement, not confirmed for Forever: %d*", e.learnReq) end
    tip:AddLine(IconString(e.profId, 14) .. " " .. ProfName(e.profId) .. ": " .. status, 1, 0.82, 0)
    if e.tiers then tip:AddLine("Skill levels now: " .. TierText(e), 0.8, 0.8, 0.8) end

    -- Trænere i professionen, som allerede er besøgt med indsamlingen slået til
    local visited, isVisited = {}, {}
    for id, npc in pairs(ADB.trainerNPCs) do
        if type(npc) == "table" and npc.p == e.profId then
            visited[#visited + 1] = id
            isVisited[id] = true
        end
    end
    table.sort(visited, function(a, b) return (NpcText(a)) < (NpcText(b)) end)

    local src = ns and ns.recipeSources and ns.recipeSources[e.id]
    if src and src.t then
        local list = {}
        for _, id in ipairs(src.t) do
            if not isVisited[id] then list[#list + 1] = id end
        end
        local total = (src.tn or #src.t) - (#src.t - #list)
        tip:AddLine(" ")
        tip:AddLine("Possible trainers (WotLK/Cata data, may differ in Forever):", 1, 0.82, 0)
        AddNpcLines(tip, list, total, 8)
    end
    if src and src.v then
        tip:AddLine(" ")
        tip:AddLine("Sold by:", 1, 0.82, 0)
        AddNpcLines(tip, src.v, src.vn, 5)
    end
    if src and src.q then
        tip:AddLine(" ")
        tip:AddLine("Quest:", 1, 0.82, 0)
        for i, q in ipairs(src.q) do
            if i > 3 then break end
            tip:AddLine("  " .. QuestName(q), 1, 1, 1)
        end
    end
    if src and src.c then
        tip:AddLine(" ")
        tip:AddLine("Found in:", 1, 0.82, 0)
        for i, c in ipairs(src.c) do
            if i > 3 then break end
            tip:AddLine("  " .. ItemName(c), 1, 1, 1)
        end
    end
    if src and src.d then
        tip:AddLine(" ")
        tip:AddLine("Drops from:", 1, 0.82, 0)
        AddNpcLines(tip, src.d, src.dn, 4)
    end
    if not src then
        tip:AddLine(" ")
        tip:AddLine("LibProfessionDB has no source for this recipe.", 0.6, 0.6, 0.6)
    end

    if #visited > 0 then
        tip:AddLine(" ")
        tip:AddLine("Not seen at the trainers you have visited:", 1, 0.82, 0)
        AddNpcLines(tip, visited, #visited, 6)
    end
    tip:AddLine(" ")
    tip:AddLine("Click to copy the Wowhead link (the exact trainers and where they are).", 0.25, 0.75, 0.25, true)
    tip:Show()
end

-- Mouseover på en opskrift i listen "Not yet implemented"
local function ShowNyiRecipeTip(owner, e)
    local tip = GameTooltip
    tip:SetOwner(owner, "ANCHOR_RIGHT")
    tip:SetText(e.name, 1, 1, 1)
    tip:AddLine(IconString(e.profId, 14) .. " " .. ProfName(e.profId) .. ": not yet implemented in WoW: Forever", 1, 0.82, 0)
    if e.tiers then tip:AddLine("Skill levels in the data: " .. TierText(e), 0.8, 0.8, 0.8) end
    tip:AddLine("Marked by hand (tools/manual-requirements.csv).", 0.6, 0.6, 0.6, true)
    tip:AddLine(" ")
    tip:AddLine("Click to copy the Wowhead link.", 0.25, 0.75, 0.25, true)
    tip:Show()
end

-- Lille vindue med Wowhead-linket markeret, så det kan kopieres (Ctrl+C)
local function ShowCopyLink(e)
    if not StaticPopupDialogs or not StaticPopup_Show then return end
    if not StaticPopupDialogs.REAGENTSKILLTIPS_COPY_LINK then
        local function Box(self) return (self.GetEditBox and self:GetEditBox()) or self.editBox or self.EditBox end
        StaticPopupDialogs.REAGENTSKILLTIPS_COPY_LINK = {
            text = "Press Ctrl+C to copy the Wowhead link for %s:",
            button1 = OKAY or "OK",
            hasEditBox = true,
            editBoxWidth = 320,
            OnShow = function(self, data)
                local box = Box(self)
                if box then
                    box:SetText(data or self.data or "")
                    box:HighlightText()
                    box:SetFocus()
                end
            end,
            EditBoxOnEnterPressed = function(self) self:GetParent():Hide() end,
            EditBoxOnEscapePressed = function(self) self:GetParent():Hide() end,
            timeout = 0,
            whileDead = true,
            hideOnEscape = true,
            preferredIndex = 3,
        }
    end
    StaticPopup_Show("REAGENTSKILLTIPS_COPY_LINK", e.name, nil, string.format(WOWHEAD_SPELL, e.id))
end

local function AddHoverTip(widget, title, text)
    widget:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(title, 1, 1, 1)
        GameTooltip:AddLine(text, 1, 0.82, 0, true)
        GameTooltip:Show()
    end)
    widget:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

local function SetColor(tex, r, g, b, a)
    if tex.SetColorTexture then tex:SetColorTexture(r, g, b, a) else tex:SetTexture(r, g, b, a) end
end

-- Farver (skifer og stålblå)
local C = {
    bg       = { 0.106, 0.125, 0.153 },   -- #1b2027 vinduet
    card     = { 0.137, 0.161, 0.196 },   -- #232932 kort
    line     = { 0.184, 0.212, 0.259 },   -- #2f3642 streger, valgt fane
    border   = { 0.220, 0.251, 0.302 },   -- #38404d kanter
    side     = { 0.086, 0.102, 0.125 },   -- #161a20 forhåndsvisningens panel
    acc      = { 0.357, 0.612, 0.965 },   -- #5b9cf6 stålblå accent
    accTxt   = { 1, 1, 1 },               -- hvid tekst på accent (let at læse)
    text     = { 0.906, 0.902, 0.886 },   -- #e7e6e2
    muted    = { 0.545, 0.545, 0.580 },   -- #8b8b94
    nav      = { 0.604, 0.604, 0.639 },   -- #9a9aa3 fane, ikke valgt
    -- Kontakt slået fra. Lys nok til, at hele sporet kan ses mod kortet,
    -- så kontakten ser lige stor ud, slået til og fra.
    trackOff = { 0.290, 0.314, 0.361 },   -- #4a505c
    knob     = { 1, 1, 1 },               -- knoppen er hvid i begge tilstande
}

local function Paint(tex, col, a) SetColor(tex, col[1], col[2], col[3], a or 1) end

local function Fill(frame, layer, col, a, sub)
    local t = frame:CreateTexture(nil, layer or "BACKGROUND", nil, sub or 0)
    Paint(t, col, a)
    return t
end

-- Runde former bygges af Media/Round.tga (hvid cirkel med bløde kanter),
-- farvet med SetVertexColor
local ROUND = "Interface\\AddOns\\" .. (ADDON_NAME or "ReagentSkillTips") .. "\\Media\\Round"

local function Circle(frame, size, col, layer, sub)
    local t = frame:CreateTexture(nil, layer or "ARTWORK", nil, sub or 0)
    t:SetTexture(ROUND)
    t:SetSize(size, size)
    t:SetVertexColor(col[1], col[2], col[3], 1)
    return t
end

-- Afrundet rektangel: fire kvartcirkler i hjørnerne og tre flader imellem.
-- 'inset' er afstanden til rammens kant (bruges til en kant + fyld indeni).
-- Radius må højst være halvdelen af rammens højde.
local function RoundRect(frame, col, radius, layer, sub, inset, alpha)
    local r, i = radius, inset or 0
    layer, sub = layer or "BACKGROUND", sub or 0
    local obj = { parts = {} }
    local function Add(tex, round) obj.parts[#obj.parts + 1] = { tex, round } end
    local function Corner(point, l, rr, t, b, x, y)
        local tex = frame:CreateTexture(nil, layer, nil, sub)
        tex:SetTexture(ROUND)
        tex:SetTexCoord(l, rr, t, b)
        tex:SetSize(r, r)
        tex:SetPoint(point, x, y)
        Add(tex, true)
    end
    Corner("TOPLEFT",     0,   0.5, 0,   0.5,  i, -i)
    Corner("TOPRIGHT",    0.5, 1,   0,   0.5, -i, -i)
    Corner("BOTTOMLEFT",  0,   0.5, 0.5, 1,    i,  i)
    Corner("BOTTOMRIGHT", 0.5, 1,   0.5, 1,   -i,  i)
    local top = frame:CreateTexture(nil, layer, nil, sub)
    top:SetPoint("TOPLEFT", i + r, -i); top:SetPoint("TOPRIGHT", -i - r, -i); top:SetHeight(r)
    local bottom = frame:CreateTexture(nil, layer, nil, sub)
    bottom:SetPoint("BOTTOMLEFT", i + r, i); bottom:SetPoint("BOTTOMRIGHT", -i - r, i); bottom:SetHeight(r)
    local mid = frame:CreateTexture(nil, layer, nil, sub)
    mid:SetPoint("TOPLEFT", i, -i - r); mid:SetPoint("BOTTOMRIGHT", -i, i + r)
    Add(top, false); Add(bottom, false); Add(mid, false)
    function obj:SetColor(c, a)
        for _, p in ipairs(self.parts) do
            if p[2] then p[1]:SetVertexColor(c[1], c[2], c[3], a or 1)
            else SetColor(p[1], c[1], c[2], c[3], a or 1) end
        end
    end
    function obj:Show() for _, p in ipairs(self.parts) do p[1]:Show() end end
    function obj:Hide() for _, p in ipairs(self.parts) do p[1]:Hide() end end
    obj:SetColor(col, alpha)
    return obj
end

-- Afrundet flade med en 1 pixel kant i en anden farve
local function RoundBox(frame, fill, edge, radius, layer)
    RoundRect(frame, edge, radius, layer, 0)
    return RoundRect(frame, fill, radius - 1, layer, 1, 1)
end

-- Tekst i WoW's egen skrift, men i den ønskede størrelse og farve
local function Text(parent, size, col)
    local fs = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    local font, _, flags = fs:GetFont()
    if font and size then fs:SetFont(font, size, flags) end
    fs:SetTextColor(col[1], col[2], col[3])
    return fs
end

-- Kontakt (switch). onToggle(nyTilstand) kaldes ved klik.
local function Switch(parent, onToggle)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(30, 16)
    b.track = RoundRect(b, C.trackOff, 8, "ARTWORK")
    b.knob = Circle(b, 12, C.knob, "OVERLAY")
    function b:SetOn(on)
        self.on = on and true or false
        self.knob:ClearAllPoints()
        if self.on then
            self.track:SetColor(C.acc)
            self.knob:SetPoint("RIGHT", -2, 0)
        else
            self.track:SetColor(C.trackOff)
            self.knob:SetPoint("LEFT", 2, 0)
        end
    end
    function b:SetUsable(usable)
        self.usable = usable and true or false
        self:SetAlpha(self.usable and 1 or 0.35)
    end
    b:SetScript("OnClick", function(self)
        if self.usable == false then return end
        onToggle(not self.on)
    end)
    b:SetOn(false)
    return b
end

-- Flad knap. filled = accent-farvet hovedknap.
local function FlatButton(parent, label, width, filled)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(width, 24)
    if filled then
        RoundRect(b, C.acc, 6)
    else
        RoundBox(b, C.bg, C.border, 6)
    end
    RoundRect(b, { 1, 1, 1 }, 6, "HIGHLIGHT", 0, 0, 0.08)
    b.text = Text(b, 12, filled and C.accTxt or C.text)
    b.text:SetPoint("CENTER")
    b.text:SetText(label)
    return b
end

-- Diskret tekstknap (fx "Reset to defaults", "All", "None")
local function LinkButton(parent, label)
    local b = CreateFrame("Button", nil, parent)
    b.text = Text(b, 11, C.muted)
    b.text:SetPoint("CENTER")
    b.text:SetText(label)
    b:SetSize(b.text:GetStringWidth() + 10, 18)
    b:SetScript("OnEnter", function(self) self.text:SetTextColor(C.text[1], C.text[2], C.text[3]) end)
    b:SetScript("OnLeave", function(self) self.text:SetTextColor(C.muted[1], C.muted[2], C.muted[3]) end)
    return b
end

-- Segmenteret valg. choices = { { value, text }, ... }; onPick(value).
local function Segmented(parent, choices, onPick)
    local f = CreateFrame("Frame", nil, parent)
    RoundRect(f, C.line, 6)
    f.buttons = {}
    local x = 2
    for _, c in ipairs(choices) do
        local b = CreateFrame("Button", nil, f)
        b.bg = RoundRect(b, C.acc, 5, "ARTWORK")
        b.bg:Hide()
        b.text = Text(b, 11, C.nav)
        b.text:SetPoint("CENTER")
        b.text:SetText(c.text)
        local w = math.floor(b.text:GetStringWidth() + 16)
        b:SetSize(w, 18)
        b:SetPoint("LEFT", x, 0)
        x = x + w
        b.value = c.value
        b:SetScript("OnClick", function(self) onPick(self.value) end)
        f.buttons[#f.buttons + 1] = b
    end
    f:SetSize(x + 2, 22)
    function f:Select(value)
        for _, b in ipairs(self.buttons) do
            if b.value == value then
                b.bg:Show(); b.text:SetTextColor(C.accTxt[1], C.accTxt[2], C.accTxt[3])
            else
                b.bg:Hide(); b.text:SetTextColor(C.nav[1], C.nav[2], C.nav[3])
            end
        end
    end
    return f
end

local MEDIA = "Interface\\AddOns\\" .. (ADDON_NAME or "ReagentSkillTips") .. "\\Media\\"

-- Rulleliste i samme flade stil. choices = { { value, text, col }, ... };
-- onPick(value). Listen folder ud under feltet og lukker ved et valg, ved
-- klik på feltet igen og ved klik et andet sted.
local function FlatDropdown(parent, width, choices, onPick)
    local ITEM_H = 20
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(width, 22)
    RoundBox(b, C.bg, C.border, 6)
    RoundRect(b, { 1, 1, 1 }, 6, "HIGHLIGHT", 0, 0, 0.06)
    b.text = Text(b, 12, C.text)
    b.text:SetPoint("LEFT", 9, 0)
    b.arrow = b:CreateTexture(nil, "OVERLAY")
    b.arrow:SetTexture(MEDIA .. "Chevron")
    b.arrow:SetVertexColor(C.muted[1], C.muted[2], C.muted[3], 1)
    b.arrow:SetSize(10, 10)
    b.arrow:SetPoint("RIGHT", -8, 0)

    local list = CreateFrame("Frame", nil, b)
    list:SetFrameStrata("FULLSCREEN_DIALOG")
    list:SetPoint("TOPLEFT", b, "BOTTOMLEFT", 0, -2)
    list:SetSize(width, #choices * ITEM_H + 6)
    RoundBox(list, C.bg, C.border, 6)
    list:EnableMouse(true)
    list:Hide()

    -- Usynlig flade under listen, men over vinduet: et klik et andet sted
    -- lukker listen
    local catcher = CreateFrame("Button", nil, list)
    catcher:SetFrameStrata("FULLSCREEN")
    catcher:SetAllPoints(UIParent)
    catcher:SetScript("OnClick", function() list:Hide() end)

    b.items = {}
    for i, c in ipairs(choices) do
        local it = CreateFrame("Button", nil, list)
        it:SetHeight(ITEM_H)
        it:SetPoint("TOPLEFT", 3, -3 - (i - 1) * ITEM_H)
        it:SetPoint("TOPRIGHT", -3, -3 - (i - 1) * ITEM_H)
        it.sel = RoundRect(it, C.line, 4, "ARTWORK")
        it.sel:Hide()
        RoundRect(it, { 1, 1, 1 }, 4, "HIGHLIGHT", 0, 0, 0.06)
        local col = c.col or C.text
        it.text = Text(it, 12, col)
        it.text:SetPoint("LEFT", 6, 0)
        it.text:SetText(c.text)
        it.value = c.value
        it:SetScript("OnClick", function(self)
            list:Hide()
            onPick(self.value)
        end)
        b.items[i] = it
    end

    b:SetScript("OnClick", function()
        if list:IsShown() then list:Hide() else list:Show() end
    end)
    b:SetScript("OnHide", function() list:Hide() end)

    function b:Select(value)
        for i, c in ipairs(choices) do
            if c.value == value then
                local col = c.col or C.text
                self.text:SetText(c.text)
                self.text:SetTextColor(col[1], col[2], col[3])
                self.items[i].sel:Show()
            else
                self.items[i].sel:Hide()
            end
        end
    end
    return b
end

-- Knap med ikon, der skifter mellem stigende og faldende. onToggle().
-- Mouseover viser, hvilken retning der er valgt.
local function SortOrderButton(parent, onToggle)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(26, 22)
    RoundBox(b, C.bg, C.border, 6)
    RoundRect(b, { 1, 1, 1 }, 6, "HIGHLIGHT", 0, 0, 0.08)
    b.icon = b:CreateTexture(nil, "OVERLAY")
    b.icon:SetSize(14, 14)
    b.icon:SetPoint("CENTER")
    local function ShowTip(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(self.desc and "Descending" or "Ascending", 1, 1, 1)
        GameTooltip:Show()
    end
    function b:SetDesc(desc)
        self.desc = desc and true or false
        self.icon:SetTexture(MEDIA .. (self.desc and "SortDesc" or "SortAsc"))
        self.icon:SetVertexColor(C.text[1], C.text[2], C.text[3], 1)
        if GameTooltip:GetOwner() == self and GameTooltip:IsShown() then ShowTip(self) end
    end
    b:SetScript("OnEnter", ShowTip)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    b:SetScript("OnClick", function() onToggle() end)
    b:SetDesc(false)
    return b
end

-- Valgene i "Sort recipes by" (farverne er tooltippens)
local SORT_LABELS = {
    { value = "default", text = "Default" },
    { value = "name",    text = "Name" },
    { value = "orange",  text = "Orange", col = { 1, 0.502, 0.251 } },
    { value = "yellow",  text = "Yellow", col = { 1, 1, 0 } },
    { value = "green",   text = "Green",  col = { 0.251, 0.749, 0.251 } },
    { value = "grey",    text = "Grey",   col = { 0.6, 0.6, 0.6 } },
}

-- Vandret slider: træk med musen, eller brug musehjulet. onChange(v).
local function FlatSlider(parent, width, minV, maxV, step, onChange)
    local KNOB = 12
    local s = CreateFrame("Button", nil, parent)
    s:SetSize(width, 14)
    local track = Fill(s, "ARTWORK", C.trackOff)
    track:SetHeight(4); track:SetPoint("LEFT", KNOB / 2, 0); track:SetPoint("RIGHT", -KNOB / 2, 0)
    local fill = Fill(s, "ARTWORK", C.acc, 1, 1)
    fill:SetHeight(4); fill:SetPoint("LEFT", KNOB / 2, 0)
    local knob = Circle(s, KNOB, C.acc, "OVERLAY")
    function s:SetValueQuiet(v)
        self.value = v
        local x = (v - minV) / (maxV - minV) * (width - KNOB)
        knob:ClearAllPoints()
        knob:SetPoint("LEFT", x, 0)
        fill:SetWidth(math.max(1, x))
    end
    local function Pick(self, v)
        v = math.max(minV, math.min(maxV, v))
        if v ~= self.value then
            self:SetValueQuiet(v)
            onChange(v)
        end
    end
    local function FromCursor(self)
        local left = self:GetLeft()
        if not left then return end
        local x = GetCursorPosition() / self:GetEffectiveScale()
        local f = (x - left - KNOB / 2) / (width - KNOB)
        Pick(self, minV + math.floor(f * (maxV - minV) / step + 0.5) * step)
    end
    s:SetScript("OnMouseDown", function(self)
        self:SetScript("OnUpdate", FromCursor)
        FromCursor(self)
    end)
    s:SetScript("OnMouseUp", function(self) self:SetScript("OnUpdate", nil) end)
    s:SetScript("OnHide", function(self) self:SetScript("OnUpdate", nil) end)
    s:EnableMouseWheel(true)
    s:SetScript("OnMouseWheel", function(self, delta) Pick(self, (self.value or minV) + delta * step) end)
    s:SetValueQuiet(minV)
    return s
end

-- Fanerne og hvilket item forhåndsvisningen viser på hver
local TABS = {
    { key = "tooltip",    title = "Tooltip",            preview = 4306 },  -- Silk Cloth
    { key = "profs",      title = "Professions",        preview = 4306 },
    { key = "classes",    title = "Classes and events", preview = 17056 }, -- Light Feather
    { key = "crafting",   title = "Crafting",           preview = 3827 },  -- Mana Potion
    { key = "appearance", title = "Appearance",         preview = 4306 },
}
-- Knapperne over forhåndsvisningen
local PREVIEW_ITEMS = {
    { id = 4306,  text = "Silk Cloth" },
    { id = 17056, text = "Light Feather" },
    { id = 5134,  text = "Small Furry Paw" },
    { id = 3827,  text = "Mana Potion" },
}
local lastTab = "tooltip"      -- fanen huskes, så længe spillet kører
local previewCount = 0

-- Bygger hele vinduet i 'holder' og giver den sin størrelse.
-- opts = { preview (bool), close (funktion eller nil), drag (frame der
-- flyttes, eller nil), onSave(ctl, status), onCancel(ctl, status) }
local function BuildSettingsContent(holder, opts)
    local SIDE_W, PAGE_W, PREV_W = 145, 330, 290
    local HEAD_H, FOOT_H, ROW_H, PAD = 34, 36, 24, 12
    local ctl = { pending = { hidden = {}, values = {} }, switches = {}, profRows = {},
                  sliders = {}, pages = {}, tabs = {}, chips = {} }
    local list, names = SettingsProfessions()

    -- Afrundet baggrund med kant
    RoundBox(holder, C.bg, C.border, 10)

    -- Titellinje: ikon, navn, version og evt. luk-knap
    local head = CreateFrame("Frame", nil, holder)
    head:SetPoint("TOPLEFT", 1, -1)
    head:SetPoint("TOPRIGHT", -1, -1)
    head:SetHeight(HEAD_H)
    local headLine = Fill(head, "ARTWORK", C.line)
    headLine:SetHeight(1); headLine:SetPoint("BOTTOMLEFT"); headLine:SetPoint("BOTTOMRIGHT")
    local icon = head:CreateTexture(nil, "ARTWORK")
    icon:SetSize(18, 18)
    icon:SetPoint("LEFT", PAD, 0)
    icon:SetTexture(MINIMAP_ICON)
    local title = Text(head, 13, C.text)
    title:SetPoint("LEFT", icon, "RIGHT", 8, 0)
    title:SetText("Reagent Skill Tips")
    local pill = CreateFrame("Frame", nil, head)
    RoundRect(pill, C.line, 8)
    local pillText = Text(pill, 10, C.nav)
    pillText:SetPoint("CENTER")
    pillText:SetText("v" .. VERSION)
    pill:SetSize(pillText:GetStringWidth() + 12, 16)
    pill:SetPoint("LEFT", title, "RIGHT", 8, 0)
    if opts.close then
        local x = CreateFrame("Button", nil, head)
        x:SetSize(22, 22)
        x:SetPoint("RIGHT", -8, 0)
        x.text = Text(x, 14, C.muted)
        x.text:SetPoint("CENTER")
        x.text:SetText("x")
        x:SetScript("OnEnter", function(self) self.text:SetTextColor(C.text[1], C.text[2], C.text[3]) end)
        x:SetScript("OnLeave", function(self) self.text:SetTextColor(C.muted[1], C.muted[2], C.muted[3]) end)
        x:SetScript("OnClick", opts.close)
    end
    if opts.drag then
        head:EnableMouse(true)
        head:RegisterForDrag("LeftButton")
        head:SetScript("OnDragStart", function() opts.drag:StartMoving() end)
        head:SetScript("OnDragStop", function() opts.drag:StopMovingOrSizing() end)
    end

    -- Sidebar med faner
    local side = CreateFrame("Frame", nil, holder)
    side:SetPoint("TOPLEFT", 1, -(HEAD_H + 1))
    side:SetWidth(SIDE_W)
    local sideLine = Fill(side, "ARTWORK", C.line)
    sideLine:SetWidth(1); sideLine:SetPoint("TOPRIGHT"); sideLine:SetPoint("BOTTOMRIGHT")
    for i, tab in ipairs(TABS) do
        local b = CreateFrame("Button", nil, side)
        b:SetSize(SIDE_W - 12, 24)
        b:SetPoint("TOPLEFT", 6, -(10 + (i - 1) * 26))
        b.bg = RoundRect(b, C.line, 6)
        b.bg:Hide()
        b.bar = Fill(b, "ARTWORK", C.acc)
        b.bar:SetWidth(2); b.bar:SetPoint("TOPLEFT", 0, -5); b.bar:SetPoint("BOTTOMLEFT", 0, 5); b.bar:Hide()
        RoundRect(b, { 1, 1, 1 }, 6, "HIGHLIGHT", 0, 0, 0.05)
        b.text = Text(b, 12, C.nav)
        b.text:SetPoint("LEFT", 10, 0)
        b.text:SetText(tab.title)
        b.tab = tab
        b:SetScript("OnClick", function(self) ctl:SelectTab(self.tab.key) end)
        ctl.tabs[#ctl.tabs + 1] = b
    end

    -- Byggeklodser til siderne --------------------------------------------

    local pageW = PAGE_W - 2 * PAD

    local function NewPage(key)
        local page = CreateFrame("Frame", nil, holder)
        page:SetPoint("TOPLEFT", 1 + SIDE_W + PAD, -(HEAD_H + 1 + PAD))
        page:SetSize(pageW, 10)
        page:Hide()
        ctl.pages[key] = page
        return page
    end

    local function Header(page, y, label)
        local fs = Text(page, 11, C.muted)
        fs:SetPoint("TOPLEFT", 0, y)
        fs:SetText(label)
        return y - 16, fs
    end

    local function NewCard(page, y)
        local card = CreateFrame("Frame", nil, page)
        card:SetPoint("TOPLEFT", 0, y)
        card:SetPoint("TOPRIGHT", 0, y)
        RoundBox(card, C.card, C.line, 8)
        card.rows = 0
        card:SetHeight(8)
        return card
    end

    local function EndCard(card, y)
        return y - card:GetHeight() - 10
    end

    -- En række i et kort: tekst til venstre, plads til en kontrol til højre
    local function AddRow(card, label, tip, x, width)
        local row = CreateFrame("Frame", nil, card)
        row:SetHeight(ROW_H)
        if x then
            row:SetPoint("TOPLEFT", x, -(4 + card.rowY))
            row:SetWidth(width)
        else
            row:SetPoint("TOPLEFT", 10, -(4 + card.rows * ROW_H))
            row:SetPoint("TOPRIGHT", -10, -(4 + card.rows * ROW_H))
            if card.rows > 0 then
                local l = Fill(row, "ARTWORK", C.line)
                l:SetHeight(1); l:SetPoint("TOPLEFT"); l:SetPoint("TOPRIGHT")
            end
            card.rows = card.rows + 1
            card:SetHeight(8 + card.rows * ROW_H)
        end
        row.label = Text(row, 12, C.text)
        row.label:SetPoint("LEFT", 0, 0)
        row.label:SetText(label)
        if tip then
            row:EnableMouse(true)
            AddHoverTip(row, label, tip)
        end
        return row
    end

    local function SwitchRow(card, key)
        local info = CHECKS[key]
        local row = AddRow(card, info.label, info.tip)
        local sw = Switch(row, function(on)
            local v = on
            if info.invert then v = not on end
            ctl.pending.values[key] = v
            ctl:Refresh()
        end)
        sw:SetPoint("RIGHT", 0, 0)
        sw.key, sw.invert = key, info.invert
        ctl.switches[#ctl.switches + 1] = sw
        return row, sw
    end

    local function SliderRow(card, key, label, tip, minV, maxV, step, suffix)
        local row = AddRow(card, label, tip)
        local value = CreateFrame("Frame", nil, row)
        value:SetSize(36, 16)
        RoundRect(value, C.line, 8)
        value:SetPoint("RIGHT", 0, 0)
        value.text = Text(value, 10, C.text)
        value.text:SetPoint("CENTER")
        local s = FlatSlider(row, 80, minV, maxV, step, function(v)
            ctl.pending.values[key] = NormValue(key, v)
            ctl:Refresh()
        end)
        s:SetPoint("RIGHT", value, "LEFT", -8, 0)
        s.key, s.suffix, s.valueText = key, suffix, value.text
        ctl.sliders[#ctl.sliders + 1] = s
        return row
    end

    local pagesH = 0
    local function Done(page, y)
        page:SetHeight(-y)
        if -y > pagesH then pagesH = -y end
    end

    -- Fanen "Tooltip" ------------------------------------------------------
    do
        local page, y = NewPage("tooltip"), 0
        local card
        y = Header(page, y, "Shown in tooltips")
        card = NewCard(page, y)
        SwitchRow(card, "enabled")
        SwitchRow(card, "compact")
        SliderRow(card, "maxPerProfession", "Recipes without Shift",
            "How many recipes, spells and quests are shown per profession, class or event before you hold Shift (1-" .. MAX_LINES .. ").",
            1, MAX_LINES, 1, "")
        y = EndCard(card, y)
        y = Header(page, y, "Sorting")
        card = NewCard(page, y)
        local sortRow = AddRow(card, "Sort recipes by")
        local order = SortOrderButton(sortRow, function()
            ctl.pending.values.sortDesc = not ctl.pending.values.sortDesc
            ctl:Refresh()
        end)
        order:SetPoint("RIGHT", 0, 0)
        local drop = FlatDropdown(sortRow, 110, SORT_LABELS, function(value)
            ctl.pending.values.sortBy = value
            ctl:Refresh()
        end)
        drop:SetPoint("RIGHT", order, "LEFT", -6, 0)
        ctl.sortDrop, ctl.sortOrder = drop, order
        y = EndCard(card, y)
        y = Header(page, y, "Details")
        card = NewCard(page, y)
        SwitchRow(card, "showCounts")
        SwitchRow(card, "hideNumbers")
        SwitchRow(card, "hideGrey")
        SwitchRow(card, "showKnown")
        y = EndCard(card, y)
        Done(page, y + 10)
    end

    -- Fanen "Professions": "Only my own professions" og listen i to
    -- kolonner. Listen bruges ikke, når "Only my own professions" er til.
    do
        local page, y = NewPage("profs"), 0
        local card
        y = Header(page, y, "Professions")
        card = NewCard(page, y)
        SwitchRow(card, "showUnlearned")
        y = EndCard(card, y)

        local hy, h = Header(page, y, "Shown in tooltips")
        local none = LinkButton(page, "None")
        none:SetPoint("RIGHT", page, "TOPRIGHT", 0, y - 5)
        local all = LinkButton(page, "All")
        all:SetPoint("RIGHT", none, "LEFT", -2, 0)
        all:SetScript("OnClick", function()
            if not ctl.pending.values.showUnlearned then return end
            for _, r in ipairs(ctl.profRows) do ctl.pending.hidden[r.profId] = nil end
            ctl:Refresh()
        end)
        none:SetScript("OnClick", function()
            if not ctl.pending.values.showUnlearned then return end
            for _, r in ipairs(ctl.profRows) do ctl.pending.hidden[r.profId] = true end
            ctl:Refresh()
        end)
        ctl.allBtn, ctl.noneBtn = all, none
        y = hy

        card = NewCard(page, y)
        local rows = math.ceil(#list / 2)
        local colW = math.floor((pageW - 20 - 16) / 2)
        for i, p in ipairs(list) do
            local col = (i > rows) and 1 or 0
            card.rowY = ((i - 1) % rows) * ROW_H
            local row = AddRow(card, "", nil, 10 + col * (colW + 16), colW)
            local ic = row:CreateTexture(nil, "ARTWORK")
            ic:SetSize(14, 14)
            ic:SetPoint("LEFT", 0, 0)
            ic:SetTexture(PROFESSIONS[p] and PROFESSIONS[p].icon or UNKNOWN_ICON)
            ic:SetTexCoord(0.08, 0.92, 0.08, 0.92)
            row.label:ClearAllPoints()
            row.label:SetPoint("LEFT", ic, "RIGHT", 6, 0)
            local font, _, flags = row.label:GetFont()
            if font then row.label:SetFont(font, 11, flags) end   -- lidt mindre, så lange navne er plads
            row.label:SetText(ProfName(p, names))
            local sw = Switch(row, function(on)
                if ctl.pending.values.showUnlearned == false then return end
                ctl.pending.hidden[p] = (not on) or nil
                ctl:Refresh()
            end)
            sw:SetPoint("RIGHT", 0, 0)
            row.profId, row.icon, row.switch = p, ic, sw
            ctl.profRows[#ctl.profRows + 1] = row
        end
        card:SetHeight(8 + rows * ROW_H)
        y = EndCard(card, y)
        Done(page, y + 10)
    end

    -- Fanen "Classes and events" ------------------------------------------
    do
        local page, y = NewPage("classes"), 0
        local card
        y = Header(page, y, "Class spells")
        card = NewCard(page, y)
        local row = AddRow(card, "Class spells",
            "Show which class spells use the item as a reagent, for example Light Feather for Slow Fall (Mage) and Levitate (Priest). \"My class\" shows only your own class; the icons of all classes are still shown in the \"Reagent for\" line.")
        local seg = Segmented(row, {
            { value = "off",  text = "Off" },
            { value = "all",  text = "All classes" },
            { value = "mine", text = "My class" },
        }, function(value)
            ctl.pending.values.showClassSpells = value ~= "off"
            if value ~= "off" then ctl.pending.values.onlyMyClass = value == "mine" end
            ctl:Refresh()
        end)
        seg:SetPoint("RIGHT", 0, 0)
        ctl.classSeg = seg
        y = EndCard(card, y)
        y = Header(page, y, "Event quests")
        card = NewCard(page, y)
        SwitchRow(card, "showEvents")
        y = EndCard(card, y)
        Done(page, y + 10)
    end

    -- Fanen "Crafting": "Crafted with" og priser fra Auctionator -----------
    do
        local page, y = NewPage("crafting"), 0
        local card
        y = Header(page, y, "Crafted items")
        card = NewCard(page, y)
        SwitchRow(card, "showCrafted")
        local priceRow, priceSwitch = SwitchRow(card, "showPrices")
        ctl.priceRow, ctl.priceSwitch = priceRow, priceSwitch
        y = EndCard(card, y)
        -- Om Auctionator er installeret (teksten sættes i ctl:Refresh)
        local note = Text(page, 11, C.muted)
        note:SetPoint("TOPLEFT", 2, y)
        note:SetWidth(pageW - 4)
        note:SetJustifyH("LEFT")
        if note.SetWordWrap then note:SetWordWrap(true) end
        ctl.priceNote = note
        y = y - 30
        Done(page, y + 10)
    end

    -- Fanen "Appearance" ----------------------------------------------------
    do
        local page, y = NewPage("appearance"), 0
        local card
        y = Header(page, y, "Tooltip background")
        card = NewCard(page, y)
        SliderRow(card, "tooltipTransparency", "Transparency",
            "How see-through the dark background is in tooltips that show Reagent Skill Tips info. Text, icons and the border stay fully visible. 0% is a fully solid background.",
            0, 100, TRANSPARENCY_STEP, "%")
        y = EndCard(card, y)
        y = Header(page, y, "Minimap")
        card = NewCard(page, y)
        SwitchRow(card, "showMinimap")
        y = EndCard(card, y)
        Done(page, y + 10)
    end

    -- Skjult side "Developer options" (åbnes med "Developer" nederst til
    -- venstre). Indstillingen gemmes for hele kontoen (ADB).
    do
        local page, y = NewPage("developer"), 0
        local card
        y = Header(page, y, "Developer options")
        card = NewCard(page, y)
        SwitchRow(card, "collectTrainer")
        local row = AddRow(card, "New on this account",
            "Skill requirements and trainers saved at trainers on this account (all characters) that are not built into this version yet. The number starts again from 0 when a new version includes them. Keep \"Unavailable\" ticked in the trainer's filter. They are saved in WTF\\Account\\<account>\\SavedVariables\\ReagentSkillTips.lua. Send that file to the author to have them built into the addon.")
        local count = Text(row, 11, C.text)
        count:SetPoint("RIGHT", 0, 0)
        ctl.trainerCount = count
        y = EndCard(card, y)

        -- "Missing requirements": en rullebar liste med en linje pr.
        -- profession, der kan foldes ud til de opskrifter, der mangler
        y = Header(page, y, "Missing requirements")
        local total = Text(page, 11, C.muted)
        total:SetPoint("TOPRIGHT", page, "TOPRIGHT", 0, y + 16)
        ctl.missingTotal = total
        local box = CreateFrame("Frame", nil, page)
        box:SetPoint("TOPLEFT", 0, y)
        box:SetPoint("TOPRIGHT", 0, y)
        box:SetHeight(140)   -- fylder resten af højden (SetLayout)
        RoundBox(box, C.card, C.line, 8)
        local scroll = CreateFrame("ScrollFrame", nil, box)
        scroll:SetPoint("TOPLEFT", 4, -4)
        scroll:SetPoint("BOTTOMRIGHT", -10, 4)
        local child = CreateFrame("Frame", nil, scroll)
        child:SetSize(pageW - 14, 10)
        scroll:SetScrollChild(child)
        local thumb = Fill(box, "OVERLAY", C.border)
        thumb:SetWidth(3)
        thumb:Hide()
        local empty = Text(child, 11, C.muted)
        empty:SetPoint("TOPLEFT", 6, -6)
        empty:SetText("All recipes have WoW: Forever's own skill requirement.")
        empty:Hide()
        ctl.missBox, ctl.missScroll, ctl.missChild, ctl.missThumb, ctl.missEmpty = box, scroll, child, thumb, empty
        ctl.missTop = y           -- boksens top i forhold til siden
        ctl.missRows, ctl.missExpanded = {}, {}
        scroll:EnableMouseWheel(true)
        scroll:SetScript("OnMouseWheel", function(self, delta)
            local max = math.max(0, child:GetHeight() - self:GetHeight())
            self:SetVerticalScroll(math.max(0, math.min(max, self:GetVerticalScroll() - delta * 36)))
            ctl:UpdateMissingThumb()
        end)
        Done(page, y - 120)
    end

    -- Forhåndsvisning: en rigtig tooltip, der viser et item med de
    -- indstillinger, der står i vinduet lige nu (også de ikke-gemte)
    local preview, previewPanel
    local bodyH = math.max(pagesH + 2 * PAD, #TABS * 26 + 20)
    local prevW = PREV_W   -- forhåndsvisningens bredde (gøres større i ctl:FitPreview)
    local minPrevW = PREV_W   -- mindst så bred, at item-knapperne er på én linje
    if opts.preview then
        previewCount = previewCount + 1
        local ok, tt = pcall(CreateFrame, "GameTooltip", "ReagentSkillTipsPreview" .. previewCount, holder, "GameTooltipTemplate")
        if ok and tt then
            preview = tt
            bodyH = math.max(bodyH, 230)
            previewPanel = CreateFrame("Frame", nil, holder)
            previewPanel:SetPoint("TOPLEFT", 1 + SIDE_W + PAGE_W, -(HEAD_H + 1))
            previewPanel:SetSize(PREV_W - 2, bodyH)
            Fill(previewPanel, "BACKGROUND", C.side):SetAllPoints()
            local pl = Fill(previewPanel, "ARTWORK", C.line)
            pl:SetWidth(1); pl:SetPoint("TOPLEFT"); pl:SetPoint("BOTTOMLEFT")
            local ph = Text(previewPanel, 11, C.muted)
            ph:SetPoint("TOPLEFT", PAD, -PAD)
            ph:SetText("Preview")
            -- Små knapper til at vælge item, altid på én linje
            local cx, cy = PAD, -(PAD + 18)
            for _, it in ipairs(PREVIEW_ITEMS) do
                local chip = CreateFrame("Button", nil, previewPanel)
                chip.bg = RoundRect(chip, C.line, 8)
                chip.text = Text(chip, 10, C.nav)
                chip.text:SetPoint("CENTER")
                chip.text:SetText(it.text)
                local w = math.floor(chip.text:GetStringWidth() + 14)
                chip:SetSize(w, 16)
                chip:SetPoint("TOPLEFT", cx, cy)
                cx = cx + w + 4
                chip.itemID = it.id
                chip:SetScript("OnClick", function(self)
                    ctl.previewItem = self.itemID
                    ctl:UpdatePreview()
                end)
                ctl.chips[#ctl.chips + 1] = chip
            end
            ctl.previewTop = cy - 16 - 8   -- 8 pixel under knapperne
            -- Panelet (prevW - 2 bredt) skal have plads til knapperne og PAD til højre
            minPrevW = math.max(PREV_W, math.ceil(cx - 4 + PAD + 2))
            prevW = minPrevW
        end
    end
    local baseBodyH = bodyH   -- højden uden hensyn til previewets størrelse

    -- Bundlinje: "Unsaved changes", "Reset to defaults", Cancel og Save ----
    local foot = CreateFrame("Frame", nil, holder)   -- størrelse og placering: SetLayout
    local footLine = Fill(foot, "ARTWORK", C.line)
    footLine:SetHeight(1); footLine:SetPoint("TOPLEFT"); footLine:SetPoint("TOPRIGHT")
    -- Lille, diskret indgang til "Developer options" nederst til venstre
    local dev = LinkButton(foot, "Developer")
    local devFont, _, devFlags = dev.text:GetFont()
    if devFont then
        dev.text:SetFont(devFont, 10, devFlags)
        dev:SetWidth(dev.text:GetStringWidth() + 10)
    end
    dev:SetPoint("LEFT", PAD - 5, 0)
    dev:SetScript("OnClick", function() ctl:SelectTab("developer") end)
    AddHoverTip(dev, "Developer options", "Settings for collecting data that helps improve the addon.")
    local dot = Circle(foot, 6, C.acc, "ARTWORK")
    dot:SetPoint("LEFT", dev, "RIGHT", 8, 0)
    local status = Text(foot, 11, C.acc)
    status:SetPoint("LEFT", dot, "RIGHT", 6, 0)
    local save = FlatButton(foot, "Save", 70, true)
    save:SetPoint("RIGHT", -PAD, 0)
    local cancel = FlatButton(foot, "Cancel", 70, false)
    cancel:SetPoint("RIGHT", save, "LEFT", -6, 0)
    local reset = LinkButton(foot, "Reset to defaults")
    reset:SetPoint("RIGHT", cancel, "LEFT", -8, 0)

    -- Forhåndsvisningens bredde og højden under titellinjen. Sidebaren,
    -- previewets panel og bundlinjen følger med, og 'holder' får hele
    -- vinduets størrelse.
    local function SetLayout(w, h)
        prevW, bodyH = w, h
        local inner = SIDE_W + PAGE_W + (previewPanel and w or 0)
        side:SetHeight(h)
        if previewPanel then previewPanel:SetSize(w - 2, h) end
        foot:ClearAllPoints()
        foot:SetPoint("TOPLEFT", 1, -(HEAD_H + 1 + h))
        foot:SetSize(inner, FOOT_H)
        holder:SetSize(inner + 2, HEAD_H + 1 + h + FOOT_H + 1)
        -- Listen under Developer options fylder resten af sidens højde
        if ctl.missBox then ctl.missBox:SetHeight(math.max(120, h - 2 * PAD + ctl.missTop)) end
    end
    SetLayout(prevW, bodyH)

    -- Logik -------------------------------------------------------------------

    -- Listen "Missing requirements" (Developer options) ----------------------

    function ctl:UpdateMissingThumb()
        local sh, ch = self.missScroll:GetHeight(), self.missChild:GetHeight()
        if not sh or sh <= 0 or ch <= sh + 1 then self.missThumb:Hide() return end
        local track = self.missBox:GetHeight() - 8
        local th = math.max(16, track * sh / ch)
        local pos = self.missScroll:GetVerticalScroll() / (ch - sh)
        self.missThumb:ClearAllPoints()
        self.missThumb:SetHeight(th)
        self.missThumb:SetPoint("TOPRIGHT", self.missBox, "TOPRIGHT", -4, -4 - pos * (track - th))
        self.missThumb:Show()
    end

    -- En række i listen (genbruges): en profession eller en opskrift
    local function MissRow(i)
        local r = ctl.missRows[i]
        if r then return r end
        r = CreateFrame("Button", nil, ctl.missChild)
        local hl = r:CreateTexture(nil, "HIGHLIGHT")
        hl:SetAllPoints()
        SetColor(hl, 1, 1, 1, 0.06)
        r.sign = Text(r, 12, C.muted)
        r.sign:SetPoint("LEFT", 4, 0)
        r.icon = r:CreateTexture(nil, "ARTWORK")
        r.icon:SetSize(14, 14)
        r.icon:SetPoint("LEFT", 16, 0)
        r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        r.right = Text(r, 11, C.muted)
        r.right:SetPoint("RIGHT", -4, 0)
        r.label = Text(r, 11, C.text)
        r.label:SetJustifyH("LEFT")
        if r.label.SetWordWrap then r.label:SetWordWrap(false) end
        r:SetScript("OnClick", function(self)
            if self.kind == "prof" or self.kind == "nyigroup" then
                ctl.missExpanded[self.profId] = not ctl.missExpanded[self.profId]
                ctl:RebuildMissing()
            elseif self.entry then
                ShowCopyLink(self.entry)
            end
        end)
        r:SetScript("OnEnter", function(self)
            if self.kind == "recipe" and self.entry then
                ShowMissingRecipeTip(self, self.entry)
            elseif self.kind == "nyi" and self.entry then
                ShowNyiRecipeTip(self, self.entry)
            elseif self.kind == "nyigroup" then
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                GameTooltip:SetText("Not yet implemented", 1, 1, 1)
                GameTooltip:AddLine("Recipes in the data that are not in WoW: Forever yet (NYI). They are not counted as missing.", 0.8, 0.8, 0.8, true)
                GameTooltip:AddLine("Click to show or hide the recipes.", 0.8, 0.8, 0.8, true)
                GameTooltip:Show()
            elseif self.kind == "prof" then
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                GameTooltip:SetText(ProfName(self.profId), 1, 1, 1)
                GameTooltip:AddLine(string.format("%d unknown (?), %d borrowed (*)", self.unknown or 0, self.vanilla or 0), 1, 0.82, 0)
                GameTooltip:AddLine("Click to show or hide the recipes. Hover over a recipe to see where it can be learned.", 0.8, 0.8, 0.8, true)
                GameTooltip:Show()
            end
        end)
        r:SetScript("OnLeave", function() GameTooltip:Hide() end)
        ctl.missRows[i] = r
        return r
    end

    -- Bygger listen igen ud fra de opskrifter, der mangler Forevers krav
    function ctl:RebuildMissing()
        local byProf = MissingByProfession()
        local profs, total = {}, 0
        for p, list in pairs(byProf) do
            profs[#profs + 1] = p
            total = total + #list
        end
        table.sort(profs, function(a, b) return ProfName(a) < ProfName(b) end)
        self.missingTotal:SetText(total == 1 and "1 recipe" or (total .. " recipes"))

        local i, y = 0, 0
        local function Place(r, h)
            r:SetHeight(h)
            r:ClearAllPoints()
            r:SetPoint("TOPLEFT", 0, -y)
            r:SetPoint("TOPRIGHT", 0, -y)
            r:Show()
            y = y + h
        end
        for _, p in ipairs(profs) do
            local list = byProf[p]
            i = i + 1
            local r = MissRow(i)
            r.kind, r.profId, r.entry = "prof", p, nil
            r.unknown, r.vanilla = 0, 0
            for _, e in ipairs(list) do
                if e.learnReq then r.vanilla = r.vanilla + 1 else r.unknown = r.unknown + 1 end
            end
            r.sign:SetText(self.missExpanded[p] and "-" or "+")
            r.sign:Show()
            r.icon:SetTexture(PROFESSIONS[p] and PROFESSIONS[p].icon or UNKNOWN_ICON)
            r.icon:Show()
            r.label:ClearAllPoints()
            r.label:SetPoint("LEFT", r.icon, "RIGHT", 6, 0)
            r.label:SetPoint("RIGHT", r.right, "LEFT", -6, 0)
            r.label:SetTextColor(C.text[1], C.text[2], C.text[3])
            r.label:SetText(ProfName(p))
            r.right:SetText(#list .. " missing")
            Place(r, 20)
            if self.missExpanded[p] then
                for _, e in ipairs(list) do
                    i = i + 1
                    local rr = MissRow(i)
                    rr.kind, rr.profId, rr.entry = "recipe", p, e
                    rr.sign:Hide()
                    rr.icon:Hide()
                    rr.label:ClearAllPoints()
                    rr.label:SetPoint("LEFT", 36, 0)
                    rr.label:SetPoint("RIGHT", rr.right, "LEFT", -6, 0)
                    rr.label:SetTextColor(C.nav[1], C.nav[2], C.nav[3])
                    rr.label:SetText(e.name)
                    rr.right:SetText(e.learnReq and (e.learnReq .. "*") or "?")
                    Place(rr, 17)
                end
            end
        end

        -- "Not yet implemented" (NYI) sidst i listen, også en linje, der
        -- kan foldes ud
        local nyi = NotImplementedList()
        if #nyi > 0 then
            if total == 0 then y = y + 24 end   -- plads til teksten om, at intet mangler
            i = i + 1
            local r = MissRow(i)
            r.kind, r.profId, r.entry = "nyigroup", "nyi", nil
            r.sign:SetText(self.missExpanded.nyi and "-" or "+")
            r.sign:Show()
            r.icon:SetTexture(UNKNOWN_ICON)
            r.icon:Show()
            r.label:ClearAllPoints()
            r.label:SetPoint("LEFT", r.icon, "RIGHT", 6, 0)
            r.label:SetPoint("RIGHT", r.right, "LEFT", -6, 0)
            r.label:SetTextColor(C.text[1], C.text[2], C.text[3])
            r.label:SetText("Not yet implemented")
            r.right:SetText(#nyi == 1 and "1 recipe" or (#nyi .. " recipes"))
            Place(r, 20)
            if self.missExpanded.nyi then
                for _, e in ipairs(nyi) do
                    i = i + 1
                    local rr = MissRow(i)
                    rr.kind, rr.profId, rr.entry = "nyi", e.profId, e
                    rr.sign:Hide()
                    rr.icon:Hide()
                    rr.label:ClearAllPoints()
                    rr.label:SetPoint("LEFT", 36, 0)
                    rr.label:SetPoint("RIGHT", rr.right, "LEFT", -6, 0)
                    rr.label:SetTextColor(C.nav[1], C.nav[2], C.nav[3])
                    rr.label:SetText(IconString(e.profId, 12) .. " " .. e.name)
                    rr.right:SetText("NYI")
                    Place(rr, 17)
                end
            end
        end

        for j = i + 1, #self.missRows do self.missRows[j]:Hide() end
        if total == 0 then self.missEmpty:Show(); if #nyi == 0 then y = 24 end else self.missEmpty:Hide() end

        self.missChild:SetHeight(math.max(1, y))
        local max = math.max(0, y - self.missScroll:GetHeight())
        if self.missScroll:GetVerticalScroll() > max then self.missScroll:SetVerticalScroll(max) end
        self:UpdateMissingThumb()
    end

    function ctl:IsDirty()
        for _, key in ipairs(SETTING_KEYS) do
            if NormValue(key, self.pending.values[key]) ~= NormValue(key, S[key]) then return true end
        end
        for _, r in ipairs(self.profRows) do
            local p = r.profId
            if (self.pending.hidden[p] and true or false) ~= (S.hiddenProfs[p] and true or false) then
                return true
            end
        end
        -- Developer options (gemmes for kontoen)
        if (self.pending.values.collectTrainer and true or false) ~= (ADB.collectTrainer and true or false) then
            return true
        end
        return false
    end

    -- Tegner previewet for itemID med indstillingerne 'values' og listen
    -- over fravalgte professions 'hidden'. S byttes midlertidigt ud med en
    -- tabel, der har de nye værdier og ellers falder tilbage til de gemte.
    -- Giver tooltippens bredde og højde i fuld størrelse.
    local function RenderPreview(itemID, values, hidden)
        pcall(ResetTooltipFade, preview)
        pcall(HideTierCells, preview)
        preview:SetOwner(previewPanel, "ANCHOR_NONE")
        preview:SetScale(1)
        preview:ClearAllPoints()
        preview:SetPoint("TOPLEFT", previewPanel, "TOPLEFT", PAD, ctl.previewTop)
        local saved = S
        local temp = setmetatable({ hiddenProfs = hidden }, { __index = saved })
        for k, v in pairs(values) do temp[k] = v end
        S = temp
        local ok, err = pcall(function()
            if preview.SetItemByID then preview:SetItemByID(itemID) else preview:SetHyperlink("item:" .. itemID) end
            AddCraftInfo(preview, itemID, false)
            AddReagentInfo(preview, itemID, false)
            ApplyTooltipFade(preview)
        end)
        S = saved
        if not ok and S.debug then Print(err) end
        preview:Show()
        return preview:GetWidth() or 0, preview:GetHeight() or 0
    end

    -- Normalt 1. Kun hvis previewet alligevel er større end panelet (fx
    -- hvis et andet addon tilføjer lange linjer), skaleres det ned, så det
    -- ikke stikker ud af vinduet.
    local function PreviewScale(w, h)
        local roomW = prevW - 2 - 2 * PAD
        local roomH = bodyH + ctl.previewTop - PAD
        local s = 1
        if w > roomW then s = roomW / w end
        if h * s > roomH then s = roomH / h end
        return math.max(0.5, s)
    end

    -- Gør vinduet stort nok til det største preview, man kan få med
    -- knapperne og kontakterne, så previewet altid vises i fuld størrelse.
    -- En nedskaleret tooltip får mindre skrift og ikoner, en anden farve på
    -- kanten og for lidt luft i bunden. Det største preview har alle
    -- professions, classes og events, flest opskrifter, grå opskrifter,
    -- skill-tal, antal og mærker. Måles, hver gang vinduet åbnes, fordi det
    -- afhænger af karakterens professions, skill og sprog.
    function ctl:FitPreview()
        if not preview or not holder:IsVisible() then return end
        local maxW, maxH = 0, 0
        for _, it in ipairs(PREVIEW_ITEMS) do
            local w, h = RenderPreview(it.id, {
                enabled = true, compact = false, hideGrey = false, hideNumbers = false,
                showCounts = true, showKnown = true, showUnlearned = true,
                showClassSpells = true, onlyMyClass = false, showEvents = true,
                showCrafted = true, showPrices = true, maxPerProfession = MAX_LINES,
            }, {})
            maxW, maxH = math.max(maxW, w), math.max(maxH, h)
        end
        -- Højst så stort, at vinduet er på skærmen
        local screenW = UIParent and UIParent:GetWidth() or 1024
        local screenH = UIParent and UIParent:GetHeight() or 768
        local w = math.max(minPrevW, math.ceil(maxW) + 2 * PAD + 2)
        w = math.min(w, math.floor(screenW - SIDE_W - PAGE_W - 40))
        local h = math.max(baseBodyH, math.ceil(-self.previewTop + maxH + PAD))
        h = math.min(h, math.floor(screenH - HEAD_H - FOOT_H - 40))
        SetLayout(math.max(minPrevW, w), math.max(baseBodyH, h))
    end

    function ctl:UpdatePreview()
        if not preview then return end
        if not holder:IsVisible() then preview:Hide() return end
        local itemID = self.previewItem or TABS[1].preview
        for _, chip in ipairs(self.chips) do
            local on = chip.itemID == itemID
            chip.bg:SetColor(on and C.acc or C.line)
            local col = on and C.accTxt or C.nav
            chip.text:SetTextColor(col[1], col[2], col[3])
        end
        local w, h = RenderPreview(itemID, self.pending.values, self.pending.hidden)
        -- En frames placering regnes i dens egen skala, så afstanden deles
        -- med skalaen. Ellers rykker et nedskaleret preview op mod knapperne.
        local s = PreviewScale(w, h)
        preview:SetScale(s)
        preview:ClearAllPoints()
        preview:SetPoint("TOPLEFT", previewPanel, "TOPLEFT", PAD / s, self.previewTop / s)
    end

    function ctl:SelectTab(key)
        lastTab = key
        for _, b in ipairs(self.tabs) do
            local on = b.tab.key == key
            if on then b.bg:Show(); b.bar:Show() else b.bg:Hide(); b.bar:Hide() end
            local col = on and C.text or C.nav
            b.text:SetTextColor(col[1], col[2], col[3])
            if on then self.previewItem = b.tab.preview end
        end
        for k, page in pairs(self.pages) do
            if k == key then page:Show() else page:Hide() end
        end
        if key == "developer" then self:RebuildMissing() end
        self:UpdatePreview()
    end

    function ctl:Refresh()
        local v = self.pending.values
        for _, sw in ipairs(self.switches) do
            local on = v[sw.key] and true or false
            if sw.invert then on = not on end
            sw:SetOn(on)
        end

        -- Class spells: Off / All classes / My class
        local mode = "off"
        if v.showClassSpells then mode = v.onlyMyClass and "mine" or "all" end
        self.classSeg:Select(mode)

        -- Sortering
        self.sortDrop:Select(NormSortBy(v.sortBy))
        self.sortOrder:SetDesc(v.sortDesc)

        -- Listen bruges ikke, når "Only my own professions" er slået til
        local ownOnly = not v.showUnlearned
        for _, r in ipairs(self.profRows) do
            r.switch:SetOn(not self.pending.hidden[r.profId])
            r.switch:SetUsable(not ownOnly)
            local col = ownOnly and C.muted or C.text
            r.label:SetTextColor(col[1], col[2], col[3])
            r.icon:SetDesaturated(ownOnly)
            r.icon:SetAlpha(ownOnly and 0.5 or 1)
        end
        self.allBtn:SetAlpha(ownOnly and 0.35 or 1)
        self.noneBtn:SetAlpha(ownOnly and 0.35 or 1)

        -- Priserne kræver Auctionator og "Show how items are crafted"
        local hasAuctionator = AuctionatorAPI() ~= nil
        local pricesUsable = hasAuctionator and v.showCrafted and true or false
        self.priceSwitch:SetUsable(pricesUsable)
        local pc = pricesUsable and C.text or C.muted
        self.priceRow.label:SetTextColor(pc[1], pc[2], pc[3])
        if hasAuctionator then
            self.priceNote:SetText("Prices come from Auctionator's latest auction house scan and the vendor prices it has seen. Hold Shift to see each reagent.")
        else
            self.priceNote:SetText("Auctionator is not installed, so no prices are shown. The profession and the reagents are still shown.")
        end

        for _, s in ipairs(self.sliders) do
            s:SetValueQuiet(v[s.key])
            s.valueText:SetText(v[s.key] .. s.suffix)
        end

        -- Developer options: krav og trænere fra kontoen, der ikke er bygget
        -- ind i denne version endnu
        local newReqs, newNpcs = NewCollected()
        self.trainerCount:SetText(string.format("%d %s, %d %s", newReqs, newReqs == 1 and "requirement" or "requirements",
            newNpcs, newNpcs == 1 and "trainer" or "trainers"))

        if self.pages.developer:IsShown() then self:RebuildMissing() end

        if self:IsDirty() then
            status:SetText("Unsaved changes"); dot:Show()
        else
            status:SetText(""); dot:Hide()
        end
        self:UpdatePreview()
    end

    -- Henter de gemte indstillinger ind (bruges ved åbning og Cancel)
    function ctl:Load()
        self:FitPreview()
        self.pending.hidden = CopyTable(S.hiddenProfs)
        for _, key in ipairs(SETTING_KEYS) do
            self.pending.values[key] = NormValue(key, S[key])
        end
        self.pending.values.collectTrainer = ADB.collectTrainer and true or false
        self:SelectTab(lastTab)
        self:Refresh()
    end

    function ctl:Commit()
        S.hiddenProfs = CopyTable(self.pending.hidden)
        for _, key in ipairs(SETTING_KEYS) do
            if key ~= "showMinimap" then S[key] = NormValue(key, self.pending.values[key]) end
        end
        ADB.collectTrainer = self.pending.values.collectTrainer and true or false
        SetMinimapShown(self.pending.values.showMinimap)
        self:Refresh()
    end

    save:SetScript("OnClick", function()
        ctl:Commit()
        if opts.onSave then opts.onSave(ctl, status) end
    end)
    cancel:SetScript("OnClick", function()
        ctl:Load()
        if opts.onCancel then opts.onCancel(ctl, status) end
    end)
    reset:SetScript("OnClick", function()
        for _, key in ipairs(SETTING_KEYS) do
            ctl.pending.values[key] = NormValue(key, DEFAULTS[key])
        end
        ctl.pending.values.collectTrainer = false
        ctl.pending.hidden = {}
        ctl:Refresh()
    end)
    AddHoverTip(reset, "Reset to defaults", "Set all settings back to the default values. Nothing is saved until you click Save.")

    return ctl
end

-- Popup-vinduet (åbnes fra minimap-knappen)
local settingsFrame

local function CreateSettingsFrame()
    local f = CreateFrame("Frame", "ReagentSkillTipsSettings", UIParent)
    f:SetPoint("CENTER")
    f:SetFrameStrata("DIALOG")
    f:SetToplevel(true)
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(true)

    local ctl = BuildSettingsContent(f, {
        preview = true,
        drag = f,                                -- træk i titellinjen for at flytte
        close = function() f:Hide() end,
        onSave = function() f:Hide() end,        -- Save: gem og luk
        onCancel = function() f:Hide() end,      -- Cancel: fortryd og luk
    })
    f.ctl = ctl

    -- Hver gang vinduet åbnes, vises de gemte indstillinger.
    -- Lukkes det med X eller Esc, kasseres ændringerne.
    f:SetScript("OnShow", function(self) self.ctl:Load() end)
    if UISpecialFrames then table.insert(UISpecialFrames, "ReagentSkillTipsSettings") end
    f:Hide()
    settingsFrame = f
end

ToggleSettings = function()
    if not settingsFrame then CreateSettingsFrame() end
    if settingsFrame:IsShown() then settingsFrame:Hide() else settingsFrame:Show() end
end

-- Addon compartment-menuen ved minimap (hvis Forever har den)
function ReagentSkillTips_OnAddonCompartmentClick()
    ToggleSettings()
end

-- Panel under Esc -> Options -> AddOns (samme design, uden forhåndsvisning)
local optionsCategory

local function RegisterOptionsPanel()
    local panel = CreateFrame("Frame")
    panel.name = "Reagent Skill Tips"

    -- Indholdet bygges først, når panelet vises første gang
    panel:SetScript("OnShow", function(self)
        if not self.ctl then
            local holder = CreateFrame("Frame", nil, self)
            holder:SetPoint("TOPLEFT", 10, -10)
            self.ctl = BuildSettingsContent(holder, {
                preview = false,
                onSave = function(_, status) status:SetText("Saved") end,
            })
        end
        self.ctl:Load()
    end)

    if Settings and Settings.RegisterCanvasLayoutCategory and Settings.RegisterAddOnCategory then
        local category = Settings.RegisterCanvasLayoutCategory(panel, panel.name)
        Settings.RegisterAddOnCategory(category)
        optionsCategory = category
    elseif InterfaceOptions_AddCategory then
        InterfaceOptions_AddCategory(panel)
        optionsCategory = panel
    end
end

local function OpenOptionsPanel()
    if not optionsCategory then Print("the options panel is not available.") return end
    if Settings and Settings.OpenToCategory and optionsCategory.GetID then
        pcall(Settings.OpenToCategory, optionsCategory:GetID())
    elseif InterfaceOptionsFrame_OpenToCategory then
        pcall(InterfaceOptionsFrame_OpenToCategory, optionsCategory)
    end
end

------------------------------------------------------------------------
-- Krav fra trænere. Forevers klientdata har ikke trænernes skill-krav
-- (de ligger på serveren), så addonet læser dem i trænervinduet, når man
-- åbner en profession-træner, og gemmer dem for hele kontoen. De bruges
-- med det samme, og tools/build-trainer-data.ps1 kan bygge dem ind i
-- TrainerData.lua, så alle får dem.
------------------------------------------------------------------------

-- Opslag fra profession-navn (som trænervinduet giver det, på spillerens
-- sprog, i små bogstaver) til skillLine. Laves én gang pr. scanning.
local function ProfLookup()
    local byName = {}
    local _, names = GetPlayerSkills()
    for id, n in pairs(names) do
        if type(n) == "string" then byName[n:lower()] = id end
    end
    for id, p in pairs(PROFESSIONS) do
        local localName = ProfName(id):lower()
        if not byName[localName] then byName[localName] = id end
        if not byName[p.name:lower()] then byName[p.name:lower()] = id end
    end
    return byName
end

-- Den opskrift, en træner-service lærer: ud fra linket (opskriften selv
-- eller det item, den laver) eller ud fra navnet. nil, hvis det ikke er
-- entydigt.
local function ServiceSpell(i, name, profId)
    local link
    if GetTrainerServiceItemLink then
        local ok, v = pcall(GetTrainerServiceItemLink, i)
        if ok then link = v end
    end
    if type(link) == "string" then
        local spell = tonumber(link:match("enchant:(%d+)") or link:match("spell:(%d+)"))
        if spell and recipeProf[spell] == profId then return spell end
        local item = tonumber(link:match("item:(%d+)"))
        local made = item and products and products[item]
        if made then
            local found
            for _, u in ipairs(made) do
                if u.e.profId == profId then
                    if found == nil then found = u.e.id
                    elseif found ~= u.e.id then found = false end
                end
            end
            if found then return found end
        end
    end
    local same = type(name) == "string" and recipeByName[name]
    if same then
        local found
        for _, spell in ipairs(same) do
            if recipeProf[spell] == profId then
                if found and found ~= spell then return nil end
                found = spell
            end
        end
        return found
    end
    return nil
end

-- Træneren, man taler med: NPC-id, navn, zone og position (0-100)
local function CurrentTrainer()
    if not UnitGUID then return nil end
    local guid = UnitGUID("npc")
    if type(guid) ~= "string" or (issecretvalue and issecretvalue(guid)) then return nil end
    local kind, _, _, _, _, id = strsplit("-", guid)
    local npcID = kind == "Creature" and tonumber(id) or nil
    if not npcID then return nil end
    local npc = { n = UnitName and UnitName("npc") or nil }
    if C_Map and C_Map.GetBestMapForUnit then
        local mapID = C_Map.GetBestMapForUnit("player")
        if mapID then
            local info = C_Map.GetMapInfo and C_Map.GetMapInfo(mapID)
            npc.z = info and info.name or nil
            local pos = C_Map.GetPlayerMapPosition and C_Map.GetPlayerMapPosition(mapID, "player")
            if pos and pos.GetXY then
                local x, y = pos:GetXY()
                if x and y and x > 0 and y > 0 then
                    npc.x = math.floor(x * 1000 + 0.5) / 10
                    npc.y = math.floor(y * 1000 + 0.5) / 10
                end
            end
        end
    end
    if not npc.z and GetRealZoneText then npc.z = GetRealZoneText() end
    return npcID, npc
end

-- Læser kravene i det åbne trænervindue (de services, filteret viser).
-- Kun når "Collect skill requirements at trainers" er slået til under
-- Developer options (slået fra som standard).
local function ScanTrainer()
    if not ADB.collectTrainer then return end
    if not GetNumTrainerServices or not GetTrainerServiceInfo or not GetTrainerServiceSkillReq then return end
    if IsTradeskillTrainer then
        local ok, isTrade = pcall(IsTradeskillTrainer)
        if ok and not isTrade then return end
    end
    if not EnsureIndex() then return end
    local okN, n = pcall(GetNumTrainerServices)
    if not okN or type(n) ~= "number" then return end
    local build = GameBuild()
    local profByName = ProfLookup()
    local okNpc, npcID, npc = pcall(CurrentTrainer)
    if not okNpc then npcID, npc = nil, nil end
    local trainerProf
    local new, changed = 0, 0
    for i = 1, n do
        local ok, name, _, category = pcall(GetTrainerServiceInfo, i)
        if ok and type(name) == "string" and category ~= "header" then
            local okReq, skillName, rank = pcall(GetTrainerServiceSkillReq, i)
            if okReq and type(rank) == "number" and rank > 0 and type(skillName) == "string" then
                local profId = profByName[skillName:lower()]
                local spell = profId and ServiceSpell(i, name, profId)
                if spell then
                    local old = ADB.trainerReq[spell]
                    if type(old) ~= "table" then new = new + 1
                    elseif old.r ~= rank then changed = changed + 1 end
                    ADB.trainerReq[spell] = { r = rank, p = profId, v = build, n = npcID }
                    trainerProf = trainerProf or profId
                end
            end
        end
    end
    -- Træneren gemmes også (hvem, hvor, hvilken profession), så oversigten
    -- under Developer options kan vise, hvor man har været
    if npcID and npc and trainerProf then
        npc.p, npc.v = trainerProf, build
        ADB.trainerNPCs[npcID] = npc
    end
    if new + changed > 0 then
        index = nil   -- opskrifterne bygges igen med de nye krav
        local msg = string.format("saved %d skill requirements from this trainer", new)
        if changed > 0 then msg = msg .. string.format(" (%d changed)", changed) end
        Print(msg .. ". /rst trainer shows what is still missing.")
    end
end

-- TRAINER_UPDATE kommer tit flere gange lige efter hinanden: scan én gang
local trainerScanPending = false
local function RequestTrainerScan()
    if trainerScanPending then return end
    trainerScanPending = true
    local function run()
        trainerScanPending = false
        local ok, err = pcall(ScanTrainer)
        if not ok and S.debug then Print(err) end
    end
    if C_Timer and C_Timer.After then C_Timer.After(0.3, run) else run() end
end

-- Hvor mange krav der er samlet, og hvor mange opskrifter der stadig
-- mangler Forevers eget krav (ukendt eller lånt fra Vanilla), pr. profession
local function TrainerCounts()
    local collected, builtIn = 0, 0
    for _, t in pairs(ADB.trainerReq) do
        if type(t) == "table" then collected = collected + 1 end
    end
    for _ in pairs(ns and ns.trainerReq or {}) do builtIn = builtIn + 1 end
    local byProf = {}
    for p, list in pairs(MissingByProfession()) do
        local c = { unknown = 0, vanilla = 0 }
        for _, e in ipairs(list) do
            if e.learnReq then c.vanilla = c.vanilla + 1 else c.unknown = c.unknown + 1 end
        end
        byProf[p] = c
    end
    return collected, builtIn, byProf
end

------------------------------------------------------------------------
-- Slash-kommandoer
------------------------------------------------------------------------

-- "Tooltip" der skriver i chatten, så /rst item kan genbruge koden
local ChatTip = {
    AddLine = function(_, text)
        if text and text ~= " " then print(text) end
    end,
    AddDoubleLine = function(_, left, right)
        print((left or "") .. "   " .. (right or ""))
    end,
}

local function Status()
    Print("version " .. VERSION .. ", tooltip info " .. (S.enabled and "on" or "off") .. " (settings are saved per character)")
    for _, err in ipairs(loadErrors) do Print("|cffff4040load error|r " .. err) end
    Print("recipe data: " .. tostring(ns and ns.dataSource or "NOT loaded"))
    local classItems = 0
    for _ in pairs(ns and ns.classReagents or {}) do classItems = classItems + 1 end
    Print("class spell data: " .. tostring(ns and ns.classSource or "NOT loaded") .. ", " .. classItems .. " reagents")
    local eventItems = 0
    for _ in pairs(ns and ns.eventReagents or {}) do eventItems = eventItems + 1 end
    Print("event quest data: " .. eventItems .. " items")
    EnsureIndex()
    Print(string.format("crafted items: %d items can be crafted (%s)", productCount,
        S.showCrafted and "shown" or "hidden"))
    local vendorItems = 0
    for _ in pairs(ns and ns.vendorPrices or {}) do vendorItems = vendorItems + 1 end
    Print("vendor price data: " .. tostring(ns and ns.vendorSource or "NOT loaded"))
    local collected, builtIn = TrainerCounts()
    local newReqs, newNpcs = NewCollected()
    Print(string.format("trainer requirements: %d saved on this account (%d requirements and %d trainers not built in yet), %d built in (%s)",
        collected, newReqs, newNpcs, builtIn, tostring(ns and ns.trainerSource or "TrainerData.lua NOT loaded")))
    if ns and ns.manualSource then Print("looked up by hand: " .. ns.manualSource) end
    if AuctionatorAPI() then
        Print("Auctionator: found, prices " .. (S.showPrices and "shown" or "hidden"))
    else
        Print("Auctionator: not installed, no prices (" .. vendorItems .. " built-in vendor prices are used with Auctionator)")
    end
    -- Tooltippens baggrund lige nu (Blizzards værdier, når vi ikke har ændret den)
    pcall(function()
        local center = GameTooltip and GameTooltip.NineSlice and GameTooltip.NineSlice.Center
        if center and center.GetVertexColor then
            local r, g, b, a = center:GetVertexColor()
            local tex = (center.GetAtlas and center:GetAtlas()) or (center.GetTexture and center:GetTexture())
            local layer, sub = center:GetDrawLayer()
            Print(string.format("tooltip background: NineSlice, colour %.2f %.2f %.2f alpha %.2f, texture alpha %.2f, texture %s, layer %s %s, transparency setting %d%%",
                r or -1, g or -1, b or -1, a or -1, center:GetAlpha() or -1, tostring(tex), tostring(layer), tostring(sub), S.tooltipTransparency or 0))
        elseif GameTooltip and GameTooltip.GetBackdropColor then
            local _, _, _, a = GameTooltip:GetBackdropColor()
            Print(string.format("tooltip background: backdrop, alpha %.2f, transparency setting %d%%",
                a or -1, S.tooltipTransparency or 0))
        end
    end)
    local ok, why = EnsureIndex()
    if ok then
        Print(string.format("Indexed %d recipes and %d reagents.", recipeCount, reagentCount))
        Print(string.format("%d recipes have no Forever orange level (placeholder). %d requirements above the Forever yellow level were ignored.",
            placeholderCount, droppedCount))
    else
        Print("Could not build index: " .. tostring(why))
    end
    local skills, names = GetPlayerSkills()
    for id, rank in pairs(skills) do
        Print(ProfName(id, names) .. " (" .. id .. "): " .. rank)
    end
    local nKnown, checked = 0, {}
    for _ in pairs(S.known or {}) do nKnown = nKnown + 1 end
    for p in pairs(S.scannedProfs or {}) do checked[#checked + 1] = ProfName(p, names) end
    table.sort(checked)
    Print(string.format("Known recipes: %d. Professions checked: %s", nKnown,
        #checked > 0 and table.concat(checked, ", ") or "none yet (open a profession window)"))
end

local function ParseItemID(arg)
    if not arg or arg == "" then return nil end
    return tonumber(arg) or tonumber(arg:match("item:(%d+)"))
end

local function Help()
    Print("commands:")
    print("  /rst config  - open the settings window")
    print("  /rst options  - open the settings under Options -> AddOns")
    print("  /rst minimap  - show or hide the minimap button")
    print("  /rst on | off  - turn the tooltip info on or off")
    print("  /rst mine  - toggle: show only your own professions")
    print("  /rst lines <n>  - recipes per profession without Shift (now " .. S.maxPerProfession .. ")")
    print("  /rst transparency <0-100>  - background transparency of tooltips with reagent info (now " .. S.tooltipTransparency .. "%)")
    print("  /rst classes [all | mine | off]  - class spells in tooltips, no word = on/off (now " .. ClassModeText() .. ")")
    print("  /rst events  - toggle event quests (Darkmoon Faire) in tooltips")
    print("  /rst crafted  - toggle \"Crafted with\" on items a profession can make")
    print("  /rst prices  - toggle craft and buy prices (needs Auctionator)")
    print("  /rst trainer  - skill requirements saved at trainers, and what is still missing")
    print("  /rst counts  - toggle reagent counts (x2)")
    print("  /rst grey  - toggle: hide grey recipes")
    print("  /rst compact  - toggle: only icons until you hold Shift")
    print("  /rst numbers  - toggle: show or hide the skill numbers")
    local sortBy, sortDesc = SortSetting()
    print("  /rst sort [default | name | orange | yellow | green | grey] [asc | desc]  - how recipes are sorted (now " .. sortBy .. ", " .. (sortDesc and "descending" or "ascending") .. ")")
    print("  /rst known  - toggle: mark known recipes")
    print("  /rst item <itemID or link>  - print the info in chat")
    print("  /rst status  - check the data and your skills")
    print("  /rst rebuild  - rebuild the recipe index")
    print("  /rst debug  - toggle error messages in chat")
end

SlashHandler = function(msg)
    msg = msg or ""
    local cmd, rest = msg:match("^%s*(%S*)%s*(.-)%s*$")
    cmd = (cmd or ""):lower()

    if cmd == "config" or cmd == "settings" then
        ToggleSettings()
    elseif cmd == "options" then
        OpenOptionsPanel()
    elseif cmd == "minimap" then
        SetMinimapShown(not S.showMinimap)
        Print("minimap button " .. (S.showMinimap and "shown" or "hidden"))
    elseif cmd == "on" then
        S.enabled = true;  Print("on")
    elseif cmd == "off" then
        S.enabled = false; Print("off")
    elseif cmd == "mine" then
        S.showUnlearned = not S.showUnlearned
        Print(S.showUnlearned and "showing all professions" or "showing only your own professions")
    elseif cmd == "lines" then
        local n = tonumber(rest)
        if n and n >= 1 then S.maxPerProfession = math.min(MAX_LINES, math.floor(n)) end
        Print("recipes per profession: " .. S.maxPerProfession)
    elseif cmd == "transparency" then
        if tonumber(rest) then S.tooltipTransparency = NormValue("tooltipTransparency", rest) end
        Print("tooltip background transparency: " .. S.tooltipTransparency .. "%")
    elseif cmd == "classes" then
        local want = (rest or ""):lower()
        if want == "all" then
            S.showClassSpells, S.onlyMyClass = true, false
        elseif want == "mine" then
            S.showClassSpells, S.onlyMyClass = true, true
        elseif want == "off" then
            S.showClassSpells = false
        else
            S.showClassSpells = not S.showClassSpells   -- uden ord: slå til/fra
        end
        Print("class spells: " .. ClassModeText())
    elseif cmd == "events" then
        S.showEvents = not S.showEvents
        Print("event quests " .. (S.showEvents and "shown" or "hidden"))
    elseif cmd == "crafted" then
        S.showCrafted = not S.showCrafted
        Print("\"Crafted with\" " .. (S.showCrafted and "shown" or "hidden"))
    elseif cmd == "prices" then
        S.showPrices = not S.showPrices
        Print("prices " .. (S.showPrices and "shown" or "hidden")
            .. (AuctionatorAPI() and "" or " (Auctionator is not installed, so no prices are shown)"))
    elseif cmd == "trainer" or cmd == "trainers" then
        local collected, builtIn, byProf = TrainerCounts()
        local newReqs, newNpcs = NewCollected()
        Print(string.format("skill requirements from trainers: %d saved on this account, %d built in.", collected, builtIn))
        print(string.format("  New on this account (not built into this version yet): %d requirements, %d trainers.", newReqs, newNpcs))
        local nyi = NotImplementedList()
        if #nyi > 0 then print(string.format("  Not yet implemented in WoW: Forever (NYI): %d recipes.", #nyi)) end
        if ADB.collectTrainer then
            print("  Collecting is on: open a profession trainer to save its requirements (keep \"Unavailable\" ticked in the trainer's filter).")
        else
            print("  Collecting is off. Turn it on under Developer options in the settings window (\"Developer\" at the bottom left).")
        end
        local list = {}
        for p in pairs(byProf) do list[#list + 1] = p end
        table.sort(list, function(a, b) return ProfName(a) < ProfName(b) end)
        if #list == 0 then
            print("  All recipes have WoW: Forever's own requirement.")
        else
            print("  Recipes still without WoW: Forever's own requirement:")
            for _, p in ipairs(list) do
                local c = byProf[p]
                print(string.format("    %s: %d unknown (?), %d borrowed (*)", ProfName(p), c.unknown, c.vanilla))
            end
        end
    elseif cmd == "counts" then
        S.showCounts = not S.showCounts
        Print("counts " .. (S.showCounts and "on" or "off"))
    elseif cmd == "grey" or cmd == "gray" then
        S.hideGrey = not S.hideGrey
        Print(S.hideGrey and "grey recipes hidden" or "grey recipes shown")
    elseif cmd == "compact" then
        S.compact = not S.compact
        Print("compact view " .. (S.compact and "on" or "off"))
    elseif cmd == "known" then
        S.showKnown = not S.showKnown
        Print("known recipes " .. (S.showKnown and "marked" or "not marked"))
    elseif cmd == "numbers" then
        S.hideNumbers = not S.hideNumbers
        Print("skill numbers " .. (S.hideNumbers and "hidden" or "shown"))
    elseif cmd == "sort" then
        local by, desc
        for word in (rest or ""):lower():gmatch("%S+") do
            if word == "asc" or word == "ascending" then desc = false
            elseif word == "desc" or word == "descending" then desc = true
            elseif word == "gray" then by = "grey"
            elseif word == "default" or word == "name" or SORT_TIER[word] then by = word
            else
                Print("usage: /rst sort [default | name | orange | yellow | green | grey] [asc | desc]")
                return
            end
        end
        if by then S.sortBy = by end
        if desc ~= nil then S.sortDesc = desc end
        local sortBy, sortDesc = SortSetting()
        Print("recipes are sorted by " .. sortBy .. ", " .. (sortDesc and "descending" or "ascending"))
    elseif cmd == "item" then
        local id = ParseItemID(rest)
        if not id then Print("usage: /rst item <itemID or link>") return end
        local crafted = AddCraftInfo(ChatTip, id, true)
        local used = AddReagentInfo(ChatTip, id, true)
        if not crafted and not used then Print("item " .. id .. " is not crafted and not used in any recipe.") end
    elseif cmd == "status" then
        Status()
    elseif cmd == "rebuild" then
        index = nil
        Status()
    elseif cmd == "debug" then
        S.debug = not S.debug
        Print("debug " .. (S.debug and "on" or "off"))
    else
        Help()
    end
end

------------------------------------------------------------------------
-- Kendte opskrifter. Spillet oplyser kun pålideligt, hvilke opskrifter en
-- karakter kender, når profession-vinduet er åbent. Derfor gemmes listen
-- pr. karakter, hver gang vinduet åbnes eller ændres.
------------------------------------------------------------------------

local function MarkKnownRecipe(id, name)
    if id and recipeProf[id] then
        S.known[id] = true
        S.scannedProfs[recipeProf[id]] = true
        return true
    end
    local same = name and recipeByName[name]
    if same then
        for _, rid in ipairs(same) do
            S.known[rid] = true
            S.scannedProfs[recipeProf[rid]] = true
        end
        return true
    end
    return false
end

local function ScanKnownRecipes()
    if not EnsureIndex() then return 0 end
    local found = 0

    -- Moderne API: alle opskrifter i den åbne profession med 'learned'
    local T = C_TradeSkillUI
    if T and T.GetAllRecipeIDs and T.GetRecipeInfo then
        local other = (T.IsTradeSkillLinked and T.IsTradeSkillLinked())
            or (T.IsTradeSkillGuild and T.IsTradeSkillGuild())
            or (T.IsNPCCrafting and T.IsNPCCrafting())
        local notReady = T.IsTradeSkillReady and not T.IsTradeSkillReady()
        if not other and not notReady then
            local ok, ids = pcall(T.GetAllRecipeIDs)
            if ok and type(ids) == "table" then
                for _, rid in ipairs(ids) do
                    local p = recipeProf[rid]
                    if p then
                        local ok2, info = pcall(T.GetRecipeInfo, rid)
                        if ok2 and type(info) == "table" then
                            S.known[rid] = info.learned and true or nil
                            S.scannedProfs[p] = true
                            found = found + 1
                        end
                    end
                end
            end
        end
    end

    -- Reserve: Classic-API, hvor listen kun viser kendte opskrifter.
    -- Her tilføjes kun (et filter i vinduet kan skjule nogle).
    if found == 0 and GetNumTradeSkills and GetTradeSkillInfo
        and not (IsTradeSkillLinked and IsTradeSkillLinked()) then
        for i = 1, GetNumTradeSkills() or 0 do
            local name, kind = GetTradeSkillInfo(i)
            if name and kind ~= "header" and kind ~= "subheader" then
                local link = GetTradeSkillRecipeLink and GetTradeSkillRecipeLink(i)
                local rid = type(link) == "string" and tonumber(link:match("enchant:(%d+)"))
                if MarkKnownRecipe(rid, name) then found = found + 1 end
            end
        end
    end
    if found == 0 and GetNumCrafts and GetCraftInfo then   -- Classic Enchanting
        for i = 1, GetNumCrafts() or 0 do
            local name, _, kind = GetCraftInfo(i)
            if name and kind ~= "header" and MarkKnownRecipe(nil, name) then found = found + 1 end
        end
    end

    if S.debug and found > 0 then Print("checked " .. found .. " recipes in the profession window") end
    return found
end

local scanPending = false
local function RequestScan()
    local function run()
        scanPending = false
        local ok, err = pcall(ScanKnownRecipes)
        if not ok and S.debug then Print(err) end
    end
    if C_Timer and C_Timer.After then
        if scanPending then return end
        scanPending = true
        C_Timer.After(0.5, run)   -- lad spillet nå at indlæse listen
    else
        run()
    end
end

local TRADE_EVENTS = {
    TRADE_SKILL_SHOW = true, TRADE_SKILL_LIST_UPDATE = true, TRADE_SKILL_UPDATE = true,
    TRADE_SKILL_DATA_SOURCE_CHANGED = true, CRAFT_SHOW = true, CRAFT_UPDATE = true,
}

------------------------------------------------------------------------
-- Events
------------------------------------------------------------------------

local frame = CreateFrame("Frame")
frame:RegisterEvent("ADDON_LOADED")
frame:RegisterEvent("PLAYER_LOGIN")
frame:RegisterEvent("MODIFIER_STATE_CHANGED")
-- Profession-vinduets events findes ikke alle i alle klienter, så de
-- registreres hver for sig uden at fejle
for ev in pairs(TRADE_EVENTS) do pcall(frame.RegisterEvent, frame, ev) end
pcall(frame.RegisterEvent, frame, "NEW_RECIPE_LEARNED")
pcall(frame.RegisterEvent, frame, "GET_ITEM_INFO_RECEIVED")
pcall(frame.RegisterEvent, frame, "TRAINER_SHOW")
pcall(frame.RegisterEvent, frame, "TRAINER_UPDATE")
pcall(frame.RegisterEvent, frame, "PLAYER_LOGOUT")
frame:SetScript("OnEvent", function(_, event, arg1)
    if event == "ADDON_LOADED" and arg1 == ADDON_NAME then
        -- Indstillinger gemmes pr. karakter. En karakter uden gemte
        -- indstillinger starter med standardindstillingerne.
        local db = ReagentSkillTipsCharDB
        if type(db) ~= "table" then db = {} end
        -- 1.6.0-1.7.0 gemte class-spells som én værdi ("all", "mine", "off")
        if db.classSpells ~= nil then
            if db.showClassSpells == nil then db.showClassSpells = db.classSpells ~= "off" end
            if db.onlyMyClass == nil then db.onlyMyClass = db.classSpells == "mine" end
            db.classSpells = nil
        end
        for k, v in pairs(DEFAULTS) do
            if db[k] == nil then db[k] = v end
        end
        if type(db.hiddenProfs) ~= "table" then db.hiddenProfs = {} end
        if type(db.known) ~= "table" then db.known = {} end                 -- [spellID] = true
        if type(db.scannedProfs) ~= "table" then db.scannedProfs = {} end   -- [skillLine] = true
        ReagentSkillTipsCharDB = db
        S = db
        -- For hele kontoen: skill-krav samlet op hos trænere
        local adb = ReagentSkillTipsDB
        if type(adb) ~= "table" then adb = {} end
        if type(adb.trainerReq) ~= "table" then adb.trainerReq = {} end
        if type(adb.trainerNPCs) ~= "table" then adb.trainerNPCs = {} end
        -- Udviklingsversioner af 1.10.0 gemte krav fra Ackis Recipe List
        -- (recipeDB). Den funktion er fjernet, så dataene slettes her.
        adb.recipeDB, adb.recipeDBInfo = nil, nil
        adb.collectTrainer = adb.collectTrainer == true   -- slået fra som standard
        -- Minimap-knappens placering gemmes for kontoen fra 1.10.2. Indtil
        -- da var den pr. karakter, så den første karakter, der logger på,
        -- tager sin med.
        if type(adb.minimapAngle) ~= "number" then
            adb.minimapAngle = type(db.minimapAngle) == "number" and db.minimapAngle or DEFAULTS.minimapAngle
        end
        db.minimapAngle = nil
        ReagentSkillTipsDB = adb
        ADB = adb
        index = nil   -- bygges (igen) med kontoens krav
    elseif event == "TRAINER_SHOW" or event == "TRAINER_UPDATE" then
        RequestTrainerScan()
    elseif event == "PLAYER_LOGOUT" then
        pcall(SaveMovedMinimapButton)
    elseif event == "PLAYER_LOGIN" then
        Safe("minimap button", CreateMinimapButton)
        Safe("options panel", RegisterOptionsPanel)
        -- Forhåndsvisningens items hentes ind i spillets cache, så de er klar,
        -- når indstillingsvinduet måler og viser dem
        for _, it in ipairs(PREVIEW_ITEMS) do
            if C_Item and C_Item.RequestLoadItemDataByID then
                pcall(C_Item.RequestLoadItemDataByID, it.id)
            elseif GetItemInfo then
                pcall(GetItemInfo, it.id)
            end
        end
        Print("v" .. VERSION .. " loaded. Type /rst status to check it.")
        if not (ns and ns.recipes) then Print(L.NO_DATA) end
        if #loadErrors > 0 then Print("|cffff4040there were load errors|r - type /rst status") end
    elseif TRADE_EVENTS[event] then
        RequestScan()
    elseif event == "NEW_RECIPE_LEARNED" then
        if type(arg1) == "number" and EnsureIndex() and recipeProf[arg1] then
            S.known[arg1] = true
        end
    elseif event == "GET_ITEM_INFO_RECEIVED" then
        -- Et reagens-navn i "Crafted with" manglede: vis tooltippen igen med navnet
        if pendingItemNames and shownOn[GameTooltip] and GameTooltip:IsShown() and GameTooltip.RefreshData then
            pendingItemNames = false
            pcall(GameTooltip.RefreshData, GameTooltip)
        end
    elseif event == "MODIFIER_STATE_CHANGED" then
        -- Opdater tooltippen når Shift trykkes/slippes
        if (arg1 == "LSHIFT" or arg1 == "RSHIFT") and shownOn[GameTooltip]
            and GameTooltip:IsShown() and GameTooltip.RefreshData then
            GameTooltip:RefreshData()
        end
    end
end)
