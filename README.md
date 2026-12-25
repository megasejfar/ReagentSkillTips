# Reagent Skill Tips

A World of Warcraft: Forever addon that shows in the item tooltip what a reagent is used for: which professions, which recipes and at which skill levels, and which class spells use it. The recipes are coloured for your character's current skill, so you can see at a glance whether a material is useful for levelling a profession. For items a profession can make, it shows how they are crafted and, with Auctionator, whether crafting or buying is cheaper.

Author: Fenthras · Game: WoW: Forever (interface 16001) · License: GPL v3

## Example

Tooltip for Silk Cloth on a character with First Aid 185 and Tailoring 105:

```
Reagent for: [icons]
[icon] First Aid                          185
    ✓ Heavy Silk Bandage x2      180  180  210  240
[icon] Tailoring                          105
    ✗ Bolt of Silk Cloth x4      100  110  115  120
```

The four numbers are the skill levels where the recipe turns **orange, yellow, green and grey**. The recipe name is coloured for your skill: red when it is too low, then orange, yellow, green and grey. ✓ means your character knows the recipe, ✗ that it does not.

## Features

- **No dependencies.** The data for every recipe in the game is built in, not only the ones your character knows. Auctionator (prices) is used when it is installed.
- **Profession icons** for every profession that uses the item – also the ones you have filtered out.
- **Known recipes are marked** with a green check, unknown ones with a red cross. Open each profession window once so the addon can see your recipes.
- **Class spell reagents**, for example Light Feather for Slow Fall (Mage) and Levitate (Priest), Shiny Fish Scales for Water Breathing, Soul Shards and Rogue poisons. Each class is shown in its class colour with the level the spell is learned at. Spells your own class is not high enough level for are red.
- **Event quests**: items used in Darkmoon Faire quests (for example Small Furry Paw, Copper Modulator and the decks) show the Darkmoon Faire icon and the quests with how many items they need.
- **Crafted with**: items a profession can make show the profession, your skill in it and the reagents, also for professions you do not have.
- **Craft or buy (with Auctionator)**: what it costs to craft the item, what it costs to buy it, and which is cheaper. Each reagent uses the cheaper of the vendor and the auction house price from Auctionator's latest scan. Hold Shift to see each reagent's price and how old the prices are. Common vendor reagents have built-in vendor prices. Missing prices are shown as "at least", "no price" or "not seen on AH", never as a wrong number. Auctionator is optional: without it, the profession and reagents are still shown.
- Your own professions and class are listed first. `x2` shows when a recipe or spell uses more than one of the item.
- **Hold Shift** to see all recipes. Without Shift, the list shows the first recipes that are not grey for you. When "Show grey recipes" is off, grey recipes are hidden, also when you hold Shift.
- **Sorting**: sort the recipes by skill requirement (default), name or one of the four skill levels, ascending or descending.
- Works in normal item tooltips and in chat links.

## Installation

**CurseForge app:** install Reagent Skill Tips. Nothing else is needed.

**Manually:**
1. Download `ReagentSkillTips-vX.Y.Z-forever.zip` from [Releases](../../releases) and unzip it so the path becomes
   `World of Warcraft\_forever_\Interface\AddOns\ReagentSkillTips\ReagentSkillTips.toc`
2. Restart WoW completely.

Versions before 1.4.0 needed LibProfessionDB. You can uninstall it (and Ace3 and VersionCheck-1.0) if no other addon uses it.

## Settings

Click the minimap button, or open **Esc → Options → AddOns → Reagent Skill Tips**. The settings are split into tabs, and the settings window shows a live preview of a tooltip while you change them (choose Silk Cloth, Light Feather, Small Furry Paw or Mana Potion above it). Hover over a setting to see what it does.

- **Tooltip**: show info in tooltips, compact view (only icons until you hold Shift), how many recipes are shown without Shift (1–30), reagent counts (x2), skill numbers, grey recipes and known recipes. Under Sorting, choose how recipes are sorted (Default, Name, Orange, Yellow, Green or Grey) and click the button next to it to switch between ascending and descending.
- **Professions**: only my own professions, or turn each profession on or off.
- **Classes and events**: class spells (Off, All classes or My class), and event quests (Darkmoon Faire).
- **Crafting**: show how items are crafted, and show prices (needs Auctionator).
- **Appearance**: background transparency (0–100%) of tooltips that show Reagent Skill Tips info (0% is a fully solid background; text, icons and the border stay fully visible), and the minimap icon.

Changes are saved when you click **Save**. **Reset to defaults** sets everything back to the default values. Settings are saved per character. **Developer options** (the small "Developer" text at the bottom left) has the setting to collect skill requirements at trainers, which is saved for your whole account.

## Commands

| Command | What it does |
|---|---|
| `/rst` | List all commands |
| `/rst config` | Open the settings window |
| `/rst options` | Open the settings under Options → AddOns |
| `/rst item <itemID or link>` | Print the info for an item in chat |
| `/rst known` | Turn the check/cross marks on or off |
| `/rst sort [default \| name \| orange \| yellow \| green \| grey] [asc \| desc]` | How recipes are sorted (no word: show the current order) |
| `/rst transparency <0-100>` | Set the background transparency of tooltips with reagent info |
| `/rst classes [all \| mine \| off]` | Class spells in tooltips: all classes, only your class or off (no word: on/off) |
| `/rst events` | Turn the event quests (Darkmoon Faire) on or off |
| `/rst crafted` | Turn "Crafted with" on or off |
| `/rst prices` | Turn the craft and buy prices on or off (needs Auctionator) |
| `/rst trainer` | Show the skill requirements saved at trainers, and what is still missing |
| `/rst status` | Check the recipe data, your skills and known recipes |
| `/rst debug` | Show error messages in chat |

## About the skill levels

The yellow and grey levels come from WoW: Forever's own client data, and the green level is halfway between them (in Forever it always is). The orange level (the skill requirement) comes from LibProfessionDB. If the requirement is above the Forever yellow level, the recipe is never orange and the orange level shows `-` (the recipe is still red until you can learn it). A requirement borrowed from Vanilla that is above the yellow level is ignored. For the few recipes without Forever client data, the LibProfessionDB levels are corrected with the same rule.

- `*` after the first number: the skill requirement is borrowed (from Vanilla, or from an older recipe with the same name and skill levels that WoW: Forever has re-released under a new ID) and not yet confirmed for Forever.
- `?`: that level is not known for Forever yet.
- `-` in the orange column: the recipe is never orange; it is already yellow or higher when you can learn it (it is red until then).

The skill a trainer requires for a recipe is not in WoW: Forever's client data (it is on the server). The addon can read the requirements in the trainer window and save them for your account, so those recipes get WoW: Forever's own requirement instead of `?` or `*`. This is off by default: turn on **Collect skill requirements at trainers** under **Developer options** (the small "Developer" text at the bottom left of the settings window). Keep "Unavailable" ticked in the trainer's filter to include recipes you cannot learn yet. `/rst trainer` shows how many are saved and what is still missing.

Developer options also lists the recipes that still lack WoW: Forever's own requirement, per profession. Click a profession to show its recipes, and hover over a recipe to see where it can be learned: possible trainers, vendors and drops from LibProfessionDB (WotLK/Cata data, so not all of them exist in WoW: Forever), and the trainers you have already visited for that profession, with zone and position. Click a recipe to copy its Wowhead link, which lists the exact trainers. At the bottom, "Not yet implemented" lists recipes that are not in WoW: Forever yet (NYI); they are not shown in tooltips. "New on this account" counts the requirements and trainers you have collected that are not built into this version yet.

**Help fill in the gaps:** the requirements are saved in `World of Warcraft\_forever_\WTF\Account\<account>\SavedVariables\ReagentSkillTips.lua`. Attach that file to an [issue](../../issues), and the requirements will be built into the next version for everyone. The file contains only the trainer requirements and trainer locations, not your settings or characters.

Levels that have been checked in the game are kept in the `CONFIRMED` table at the top of `ReagentSkillTips.lua`.

## Updating the recipe data

The recipe data in `Data.lua` is generated from LibProfessionDB's Forever data. Do not edit it by hand. When LibProfessionDB has been updated, install the new version in WoW and run:

```
powershell -NoProfile -ExecutionPolicy Bypass -File tools\build-data.ps1
```

The script reads `World of Warcraft\_forever_\Interface\AddOns\ProfessionDB` (use `-ProfessionDB <folder>` for another location) and `SkillLineAbility.csv`, `SpellEffect.csv` and `SpellReagents.csv` from WoW: Forever's client data for the same build (exported from wago.tools, see below; use `-Wago <folder>` for another location), takes only the fields the addon uses, and rewrites `Data.lua`. `SpellEffect.csv` gives the item each recipe makes and how many, and the reagents come from `SpellReagents.csv`, so they match the game even when LibProfessionDB is from an older build. It stops with an error instead of writing a broken file if the data format has changed. `/rst status` in the game shows which data version is built in.

The class spell data in `ClassData.lua` is generated from WoW: Forever's own client data. Export these four tables as CSV from [wago.tools](https://wago.tools) for the Forever build (the "CSV" button on each table page): `SpellReagents`, `SkillLineAbility`, `SkillLine` and `SpellLevels`. Put them in one folder (default: `wago-<build>` next to the repository folder) and run:

```
powershell -NoProfile -ExecutionPolicy Bypass -File tools\build-class-data.ps1 -Build 1.60.1.69977
```

Use `-Wago <folder>` for another location. The script takes the spells of the class skill lines (and Rogue poisons), links them to their reagents and levels, and checks a few known cases (Light Feather for Slow Fall and Levitate, Fish Oil for Water Walking) before it writes `ClassData.lua`.

The vendor prices in `VendorData.lua` are generated by `tools\build-vendor-data.ps1` from `ItemSparse.csv` (wago.tools, same folder): the normal price per item (`BuyPrice / VendorStackCount`) for the reagents in the script's list of items that vendors sell without a limit. The client data does not say which items vendors sell, so that list is kept by hand. Run the script with `-AuctionatorCache <path to Auctionator.lua in WTF\Account\<account>\SavedVariables>` to see reagents that Auctionator has seen at a vendor but that are not on the list yet.

The sources in `SourceData.lua` (where to learn the recipes without a WoW: Forever requirement) are generated by `tools\build-source-data.ps1` from LibProfessionDB's `Sources.lua`, `VendorSources.lua` and `SourceNames.lua`. Run it after `tools\build-data.ps1`.

The trainer requirements in `TrainerData.lua` are generated by `tools\build-trainer-data.ps1` from the requirements and trainer locations the addon collected in the game (`ReagentSkillTipsDB.trainerReq` and `trainerNPCs` in the account's SavedVariables). Without arguments it reads every account in the WoW folder. Use `-SavedVariables "<file>;<file>"` for files sent by other players. Requirements already in `TrainerData.lua` are kept, and changes are listed. The script also builds in `tools\manual-requirements.csv`, skill levels looked up by hand (`recipe,orange,yellow,green,grey`, where orange is the requirement, `-` for never orange, or `NYI` for not yet implemented, with or without the other levels). The yellow, green and grey levels must match WoW: Forever's client data, or the row is skipped.

The event quest list in `EventData.lua` is written by hand. The Darkmoon Faire entries come from the Wowhead Classic quest pages. To add an event, add it to `ns.events` and its items to `ns.eventReagents` (the format is described at the top of the file).

## Contributing

Found a recipe with wrong skill levels? Open an [issue](../../issues) with the recipe name and the levels your trainer or profession window shows, or send a pull request that adds the recipe to `CONFIRMED`.

## License

Copyright (c) 2026 Fenthras. Reagent Skill Tips is licensed under the GNU General Public License version 3. See [LICENSE](LICENSE). Versions up to and including 1.10.1 were released under the MIT License.

The recipe data in `Data.lua` and `SourceData.lua` comes from LibProfessionDB by Pimptasty, which is licensed under GPL v3 from v1.10.3 (MIT up to and including v1.10.2). That is why Reagent Skill Tips is GPL v3 from 1.10.2. The license text is also at the top of `Data.lua`.
