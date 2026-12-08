# Public API: `BuildPayload` audit

Audit for [#703](https://github.com/McTalian-WoW-Addons/RPGLootFeed/issues/703). Feeds #704
(event type), #705 (renderers), #706 (pilot), #710 and #716 (module dependencies).

Line numbers are as of commit `511312e`. Paths are relative to `RPGLootFeed/`.

## Legend

| Category         | Meaning                                                              |
| ---------------- | -------------------------------------------------------------------- |
| **data**         | A fact about what happened. Goes in the public event.                |
| **filter-input** | A fact Core needs to run per-frame filters. Goes on the event too.   |
| **presentation** | How a row looks, sounds or behaves. Belongs to a renderer or Core.   |
| **plumbing**     | Wiring between module and Core. Disappears or becomes Core-internal. |

Closure inputs:

| Code  | Reads                                                                |
| ----- | -------------------------------------------------------------------- |
| **E** | Values captured from the source event at build time                  |
| **R** | Accumulated row state (existing quantity or copper, stored link)     |
| **W** | Live WoW (or third-party addon) API state at render time             |
| **M** | Module upvalues or fields that can change after the payload is built |
| **D** | DB config                                                            |
| **L** | Locale (`G_RLF.L` or Blizzard global strings)                        |

## How Core consumes a payload today

| Behaviour                                                                                            | Where                                                                |
| ---------------------------------------------------------------------------------------------------- | -------------------------------------------------------------------- |
| Dispatch is deferred one frame                                                                       | `utils/AddonMethods.lua:112`                                         |
| Frames filter on `type`, then `filterItemQuality`, `filterItemId`, `filterCurrencyId`                | `LootDisplay/LootDisplayFrame/LootDisplayFrame.lua:40`, `:77`        |
| Party Loot's quality floor also reads live `IsInRaid()` / `IsInInstance()`                           | `LootDisplayFrame.lua:60`                                            |
| Row key is prefixed with `unit` (`party1_<key>`)                                                     | `LootDisplay/LootDisplay.lua` `processRow`, `LootDisplayRow.lua:493` |
| Row duration comes from `filterItemClassId` / `filterItemQuality`, always from the `itemLoot` config | `LootDisplayRow.lua:463-481`                                         |
| `isLink` rows call `textFn()` once to store the link, then `textFn(0, link)`                         | `LootDisplayRow.lua:505-510`                                         |
| Merge: `textFn`, `amountTextFn`, `coinDataFn`, `secondaryCoinDataFn`, `iconFn` get the **old** total | `LootDisplayRow.lua:618-690`                                         |
| Merge: `colorFn`, `itemCountFn` and `secondaryTextFn` get the **new** total                          | `LootDisplayRow.lua:625-660`, `RowTextMixin.lua:399`                 |
| Negative totals are forced red, whatever the payload says                                            | `LootDisplayRow.lua:520`, `:655`                                     |
| `secondaryText` (static) wins over `secondaryTextFn`                                                 | `RowTextMixin.lua:399`                                               |
| A nil `quality` makes the icon come from the link (`SetItem`)                                        | `RowIconMixin.lua:221`                                               |
| `element.sound` is never read downstream; modules play sounds themselves                             | `ItemLoot.lua:707`, `Money.lua:21`                                   |

The only accumulated state any closure needs is the row's quantity (for Money that is copper)
and the stored link. Nothing else from the row is read.

## 1. Fields per module

### Plumbing and sample-only fields (all modules)

| Field                                                                             | Category     | Notes                                                                  |
| --------------------------------------------------------------------------------- | ------------ | ---------------------------------------------------------------------- |
| `moduleRef` / `IsEnabled`                                                         | plumbing     | `LootElementBase.lua` `fromPayload`. LootRolls rows also call into it. |
| `eventChannel`                                                                    | plumbing     | No module overrides it.                                                |
| `logFn`                                                                           | plumbing     | Default only.                                                          |
| `isLink`                                                                          | presentation | Derivable: the event has a `link`.                                     |
| `isSampleRow`, `sampleTooltipText`                                                | presentation | Sample files only. Core test mode concern.                             |
| `canNeed`, `canGreed`, `canTransmog`, `reasonNeed`, `reasonGreed`, `mockDropInfo` | presentation | Only `LootRollsSample.lua`; stand-ins for live roll APIs.              |

### ItemLoot (`Features/ItemLoot/ItemLoot.lua`, payload at 475-602)

| Field                                                                 | Category     | Reads / source                                                                                                                                                           |
| --------------------------------------------------------------------- | ------------ | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| `key` (link, or `UPGRADE_` + link)                                    | data         | 351-355                                                                                                                                                                  |
| `type`                                                                | data         |                                                                                                                                                                          |
| `quantity`                                                            | data         | Parsed from the chat line, 733                                                                                                                                           |
| `icon`                                                                | data         | `info.itemTexture`; nilled by `enableIcon` / `hideAllIcons` (358-362)                                                                                                    |
| `quality`                                                             | presentation | Set only for keystones (display override to Epic), 365-368                                                                                                               |
| `topLeftText`, `topLeftColor`                                         | presentation | Item level and quality color; needs `itemLevel` as data                                                                                                                  |
| `highlight`, `highlightColor`, `highlightStyle`, `highlightIndicator` | presentation | D, over flags `isMount`, `isLegendary`, `isBetterThanEquipped`, `startsQuest`, `isQuestClassItem`, `hasTertiaryOrSocket`, `isNewTransmog` (378-418). The flags are data. |
| `junkIndicator`                                                       | presentation | D + quality Poor, 401-408                                                                                                                                                |
| `sound`                                                               | presentation | D + the same flags, 427-443                                                                                                                                              |
| `r`, `g`, `b`, `a`                                                    | presentation | Quest text color override, 420-425                                                                                                                                       |
| `filterItemId`                                                        | filter-input | 494                                                                                                                                                                      |
| `filterItemQuality`                                                   | filter-input | True quality, not the keystone display quality, 495                                                                                                                      |
| `filterItemClassId`                                                   | filter-input | Per-item-type duration, 496                                                                                                                                              |

| Closure                                                                      | Lines   | E   | R   | W   | M   | D   | L   | What it reads                                                                                                                                                                                                            |
| ---------------------------------------------------------------------------- | ------- | --- | --- | --- | --- | --- | --- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| `textFn`                                                                     | 500-502 | x   | x   | x   |     | x   | x   | Link and quest color override. The shared context provider (87-259) also runs the whole Row 2 branch on every call.                                                                                                      |
| `amountTextFn`                                                               | 504-510 | x   | x   |     |     | x   |     | `misc.showOneQuantity`                                                                                                                                                                                                   |
| `secondaryTextFn`                                                            | 512-529 | x   | x   | x   |     | x   | x   | Upgrade text (`ItemInfoEquipment.lua:274`), equipment type (`:201`, live equipped slot and tooltip scan), vendor and AH price (`GetAHPrice`, third-party), `Styling(MAIN).secondaryFontSize`, price config, coin symbols |
| `secondaryCoinDataFn`                                                        | 535-576 | x   | x   | x   |     | x   |     | `ShowsEquipmentType` (live inventory), `GetAHPrice`, price mode and icon atlases, MAIN font size                                                                                                                         |
| `itemCountFn`                                                                | 579-602 | x   |     | x   |     | x   |     | `GetItemCount` (bags, bank, warband), atlas presence, count text config; `FormatBagBankCounts` 614-637                                                                                                                   |
| `iconFn`, `colorFn`, `coinDataFn`, `amountTextFn` variants, `customBehavior` |         |     |     |     |     |     |     | Not set (other than `amountTextFn` above)                                                                                                                                                                                |

Side effects outside the payload: sound at 707-709 and the internal `RLF_ITEM_LOOTED` message
(item id, quality, row key) at 711, consumed by Summaries.

### PartyLoot (`Features/PartyLoot/PartyLoot.lua`, 35-118)

| Field                      | Category     | Reads / source                                                                                                                                                                    |
| -------------------------- | ------------ | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `key` (item link), `type`  | data         | 42-43                                                                                                                                                                             |
| `quantity`                 | data         | 70                                                                                                                                                                                |
| `unit`                     | data         | Unit token. Tokens are reassigned on roster changes.                                                                                                                              |
| `icon`                     | data         | `itemTexture`; nilled by D (52-56)                                                                                                                                                |
| `quality`                  | presentation | Keystone override, 58-60                                                                                                                                                          |
| `secondaryText`            | presentation | Name (and realm) from `UnitName` / `GetUnitName`, equipment type text; fallback literal `"A former party member"` is not localized (79-100). Name, realm and equip slot are data. |
| `secondaryTextColor`       | presentation | Class color from `UnitClass` (106-113). Class file name is data.                                                                                                                  |
| `filterItemId`             | filter-input | 47                                                                                                                                                                                |
| `filterItemQuality`        | filter-input | 48                                                                                                                                                                                |
| `filterItemClassId`        | filter-input | 49                                                                                                                                                                                |
| `filterIsCraftingMaterial` | filter-input | `isCraftingMaterial(info)`, 22-25, 50                                                                                                                                             |

| Closure           | Lines   | E   | R   | W   | M   | D   | L   | What it reads               |
| ----------------- | ------- | --- | --- | --- | --- | --- | --- | --------------------------- |
| `textFn`          | 63-68   | x   | x   |     |     |     |     | Link, or the stored link    |
| `amountTextFn`    | 71-77   | x   | x   |     |     | x   |     | `misc.showOneQuantity`      |
| `secondaryTextFn` | 102-104 | x   |     |     |     |     |     | Returns the prebuilt string |

### Money (`Features/Money/Money.lua`, 114-261)

| Field                        | Category     | Reads / source                                  |
| ---------------------------- | ------------ | ----------------------------------------------- |
| `key` (`MONEY_LOOT`), `type` | data         |                                                 |
| `quantity`                   | data         | Signed copper delta from `GetMoney()` (372-377) |
| `icon`                       | presentation | Addon default by denomination, D                |
| `quality` (Poor)             | presentation | Constant                                        |
| `r`, `g`, `b`                | presentation | Red when negative                               |
| `sound`                      | presentation | D; played at 387-391 only for income            |

| Closure               | Lines   | E   | R   | W   | M   | D   | L   | What it reads                                                             |
| --------------------- | ------- | --- | --- | --- | --- | --- | --- | ------------------------------------------------------------------------- |
| `iconFn`              | 124-140 | x   | x   |     |     | x   |     | Highest denomination of the new total                                     |
| `colorFn`             | 180-186 |     | x   |     |     |     |     | Sign of the new total                                                     |
| `textFn`              | 187-189 | x   | x   | x   |     | x   | x   | Provider 78-110: `accountantMode`, `plainTextMoney`, colors, coin symbols |
| `secondaryTextFn`     | 190-208 |     |     | x   |     | x   | x   | Wallet total from live `GetMoney()`                                       |
| `amountTextFn`        | 210-219 | x   | x   |     |     | x   |     | Accountant closing bracket                                                |
| `coinDataFn`          | 224-231 | x   | x   |     |     | x   |     | New total split into g/s/c                                                |
| `secondaryCoinDataFn` | 234-253 |     |     | x   |     | x   | x   | Live `GetMoney()`, abbreviation (`TextTemplateEngine:AbbreviateNumber`)   |

### Currency (`Features/Currency/Currency.lua`, 110-229)

| Field                           | Category     | Reads / source                         |
| ------------------------------- | ------------ | -------------------------------------- |
| `key` (`CURRENCY_<id>`), `type` | data         | 122                                    |
| `quantity`                      | data         | `basicInfo.displayAmount`, 171         |
| `icon`                          | data         | `currencyInfo.iconFileID`; nilled by D |
| `quality`                       | data         | `currencyInfo.quality`                 |
| `isCustomLink`                  | presentation | Ethereal Strands only (id 3278), 170   |
| `filterCurrencyId`              | filter-input | 206                                    |

Captured but not on the payload, and needed as data: link (rewritten for account-wide honor,
128-135), `maxQuantity`, `totalEarned`, current total (`quantity`), honor level, max and value.

| Closure           | Lines   | E   | R   | W   | M   | D   | L   | What it reads                                                                        |
| ----------------- | ------- | --- | --- | --- | --- | --- | --- | ------------------------------------------------------------------------------------ |
| `textFn`          | 173-175 | x   | x   | x   |     | x   | x   | Link; shared provider 23-72                                                          |
| `amountTextFn`    | 177-183 | x   | x   |     |     | x   |     | `misc.showOneQuantity`                                                               |
| `itemCountFn`     | 186-196 | x   |     |     |     | x   |     | Snapshot of the currency total                                                       |
| `secondaryTextFn` | 199-201 | x   |     | x   |     | x   | x   | Cap fraction and threshold colors; `Constants` honor id; `L["ClickToOpenCloakTree"]` |
| `customBehavior`  | 210-224 | x   |     | x   |     |     |     | Opens the generic trait UI (3278 only)                                               |

### Experience (`Features/Experience/Experience.lua`, 45-108)

| Field                        | Category     | Reads / source    |
| ---------------------------- | ------------ | ----------------- |
| `key` (`EXPERIENCE`), `type` | data         |                   |
| `quantity`                   | data         | XP delta, 196-207 |
| `icon`                       | presentation | Addon default, D  |
| `quality` (Epic)             | presentation | Constant          |

Needed as data but held in upvalues: `currentXP`, `currentMaxXP`, `currentLevel`.

| Closure           | Lines  | E   | R   | W   | M   | D   | L   | What it reads                                            |
| ----------------- | ------ | --- | --- | --- | --- | --- | --- | -------------------------------------------------------- |
| `textFn`          | 81-83  | x   | x   |     | x   | x   | x   | New total, `L["XP"]`, text color captured at build (116) |
| `secondaryTextFn` | 86-88  |     |     |     | x   | x   |     | Percentage from upvalues                                 |
| `itemCountFn`     | 91-101 |     |     |     | x   | x   |     | `currentLevel`                                           |

### Reputation (`Features/Reputation/Reputation.lua`, 108-188)

Input is `UnifiedFactionData` from `utils/ReputationHelpers.lua:163` (or Delver's Journey,
`ReputationDelversJourney.lua`).

| Field                      | Category     | Reads / source                                                           |
| -------------------------- | ------------ | ------------------------------------------------------------------------ |
| `key` (`REP_<id>`), `type` | data         |                                                                          |
| `quantity`                 | data         | Delta computed from RLF's own standing cache, or parsed from chat        |
| `icon`                     | data         | Per-faction texture when known, else the user's or addon default (mixed) |
| `quality`                  | presentation | Rare, or Heirloom for major factions                                     |
| `r`, `g`, `b`, `a`         | presentation | Faction color, else `defaultRepColor` (111-117)                          |

Needed as data: faction id and name, rank (number **or** localized standing label), progress
current and max (today preformatted into `contextInfo` as `a / b`, a percentage, or a bare
number), faction kind flags (`RepType`), paragon reward pending.

| Closure               | Lines   | E   | R   | W   | M   | D   | L   | What it reads                                                                                   |
| --------------------- | ------- | --- | --- | --- | --- | --- | --- | ----------------------------------------------------------------------------------------------- |
| `textFn`              | 155-157 | x   | x   |     |     |     |     | `+N Name`; colors captured at build                                                             |
| `itemCountFn`         | 159-169 | x   |     |     |     | x   |     | Rank                                                                                            |
| `secondaryTextFn`     | 171-173 | x   |     |     |     |     |     | `contextInfo`                                                                                   |
| `secondaryCoinDataFn` | 176-178 | x   |     |     |     |     |     | Paragon bag atlas; size computed from MAIN font size at build (`ReputationHelpers.lua:316-326`) |

### Professions (`Features/Professions/Professions.lua`, 27-68)

| Field                         | Category     | Reads / source                         |
| ----------------------------- | ------------ | -------------------------------------- |
| `key` (`PROF_<name>`), `type` | data         | Localized skill name                   |
| `quantity`                    | data         | Level delta since last seen            |
| `icon`                        | data         | Profession texture or addon default; D |
| `quality` (Rare)              | presentation | Constant                               |

Needed as data: skill name and new level.

| Closure           | Lines | E   | R   | W   | M   | D   | L   | What it reads                                  |
| ----------------- | ----- | --- | --- | --- | --- | --- | --- | ---------------------------------------------- |
| `textFn`          | 43-45 | x   |     |     |     | x   |     | Name and level; `skillColor` captured at build |
| `secondaryTextFn` | 48-50 |     |     |     |     |     |     | Empty string                                   |
| `itemCountFn`     | 53-63 | x   | x   |     |     | x   |     | New total delta, shown with a sign             |

### TravelPoints (`Features/TravelPoints/TravelPoints.lua`, 32-69)

| Field                          | Category     | Reads / source        |
| ------------------------------ | ------------ | --------------------- |
| `key` (`TRAVELPOINTS`), `type` | data         |                       |
| `quantity`                     | data         | Activity contribution |
| `icon`                         | presentation | Addon default, D      |
| `quality` (Common)             | presentation | Constant              |
| `r`, `g`, `b`, `a`             | presentation | D                     |

Needed as data, held in upvalues: journey progress and max. The activity id is not kept.

| Closure           | Lines | E   | R   | W   | M   | D   | L   | What it reads                          |
| ----------------- | ----- | --- | --- | --- | --- | --- | --- | -------------------------------------- |
| `textFn`          | 52-54 | x   | x   | x   |     |     | x   | `MONTHLY_ACTIVITIES_POINTS` global     |
| `secondaryTextFn` | 55-64 |     |     |     | x   |     |     | Progress / max in the build-time color |

### Transmog (`Features/Transmog/Transmog.lua`, 67-111)

| Field                         | Category     | Reads / source                                |
| ----------------------------- | ------------ | --------------------------------------------- |
| `key` (`TMOG_<link>`), `type` | data         |                                               |
| `quantity`                    | data         | **Not set.** `element.quantity` is nil today. |
| `icon`                        | data         | Appearance icon or addon default; D           |
| `quality` (Epic)              | presentation | Constant                                      |
| `highlight`                   | presentation | `isRetail()`; rows play a transmog effect     |

Needed as data: transmog link, item link, `itemModifiedAppearanceID`.

| Closure           | Lines   | E   | R   | W   | M   | D   | L   | What it reads                          |
| ----------------- | ------- | --- | --- | --- | --- | --- | --- | -------------------------------------- |
| `textFn`          | 100-102 | x   | x   |     |     |     | x   | Link                                   |
| `secondaryTextFn` | 104-106 |     |     |     |     |     | x   | `ERR_LEARN_TRANSMOG_S`, provider 23-31 |

A nil `quantity` means a second event for the same key would sit in `UpdateQuantity`'s defer
branch (`self.amount == nil`). The public event should always set `quantity`.

### LootRolls (`Features/LootRolls/LootRolls.lua`, payload built inline in `START_LOOT_ROLL`, 177-196)

| Field                               | Category     | Reads / source        |
| ----------------------------------- | ------------ | --------------------- |
| `key` (`LootRoll_<rollID>`), `type` | data         |                       |
| `quantity`, `icon`, `quality`       | data         | `GetLootRollItemInfo` |
| `rollID`, `itemLink`                | data         |                       |
| `rollDuration`                      | data         | Milliseconds          |
| `showForSeconds`                    | presentation | Effectively infinite  |
| `filterItemId`, `filterItemQuality` | filter-input | 192-194               |

| Closure  | Lines   | E   | R   | W   | M   | D   | L   | What it reads |
| -------- | ------- | --- | --- | --- | --- | --- | --- | ------------- |
| `textFn` | 183-185 | x   |     |     |     |     |     | Link          |

The payload is a small part of the feature. After it is shown:

- The row calls `GetLootRollItemInfo(rollID)` itself for eligibility (`LootRollRowMixin.lua:871`)
  and calls `moduleRef:_UntrackRoll` on release (`:959`).
- The module pushes state straight into rows: `SetRollResults`, `OnRollWon`, `OnPlayerRolled`,
  `OnCancelRoll`, `OnRollResolved`, `OnMainSpecNeedRoll`, and `frame:ReleaseRow`.

### Summaries (`Features/Summaries/Summaries.lua`, junk 108-147, bag space 331-362)

| Field              | Category     | Reads / source                                 |
| ------------------ | ------------ | ---------------------------------------------- |
| `key`, `type`      | data         | `SUMMARY_JUNK`, `SUMMARY_BAG_SPACE`            |
| `quantity` (1)     | plumbing     | Placeholder. Rows replace; they do not add up. |
| `icon`, `quality`  | presentation | Addon defaults and constants                   |
| `r`, `g`, `b`, `a` | presentation | Junk grey, or by bag level                     |
| `showForSeconds`   | presentation | D                                              |

Needed as data: slot count, total copper, whether Vendor produced the numbers; bag level, free
and total slots.

| Closure               | Lines   | E   | R   | W   | M   | D   | L   | What it reads                            |
| --------------------- | ------- | --- | --- | --- | --- | --- | --- | ---------------------------------------- |
| junk `textFn`         | 125-139 | x   |     |     |     | x   | x   | Count; `showItemCount` captured at build |
| junk `coinDataFn`     | 140-142 | x   |     |     |     |     |     | Total copper                             |
| bag `textFn`          | 346-351 | x   |     |     |     |     | x   | Level, percent                           |
| bag `secondaryTextFn` | 352-357 | x   |     |     |     |     | x   | Free slots                               |

Summaries also writes the junk coin straight onto Item Loot rows (`MarkVendorRow`, 201-226).

### Notifications (`Features/_Internals/RLF_Notifications.lua`, 16-36)

Not in #703's list, but it is a payload producer. All of its fields (`textFn`,
`secondaryTextFn`, addon icon, Legendary quality, `highlight`, `IsEnabled`) are presentation.
The closures read captured strings only. It is addon messaging, not loot.

### OpenContainers

Builds no payload and sends nothing to the feed. It has its own window
(`OpenContainersWindow.lua`). Nothing to publish or render.

### Sample files

`LootDisplay/SampleRows.lua` only iterates `G_RLF._featureSampleRows`. Each `*Sample.lua`
hand-writes closures that duplicate the module's. Money and Experience reuse the module's
`GenerateTextElements` and `TextTemplateEngine`; Summaries reuses its payload builders. With
renderers, samples can become sample **events**, which removes the duplication. Several use
type string literals (`"PartyLoot"`, `"Currency"`, `"Experience"`, `"Reputation"`,
`"Professions"`, `"TravelPoints"`).

## 2. Renderer verdicts

"Default renderer" here means: icon, link or name, `xN` from the accumulated quantity, quality
color, nothing on the second line.

| Module         | Verdict                  | Why                                                                                                                                                                 |
| -------------- | ------------------------ | ------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| ItemLoot       | **Custom**               | Row 1 and amount are default. Second line (upgrade, equipment type, prices, coins), item counts, item level overlay, highlights, junk coin and quest color are not. |
| PartyLoot      | **Custom** (small)       | Primary line is default. Needs name, equipment type, class color and keystone quality.                                                                              |
| Money          | **Custom**               | No name or link; coin textures, denomination icon, wallet total, accountant mode, sign color.                                                                       |
| Currency       | **Custom**               | Primary and amount are default. Cap line, threshold colors, total count, Ethereal Strands click.                                                                    |
| Experience     | **Custom**               | `+N XP` text, percentage line, level badge.                                                                                                                         |
| Reputation     | **Custom**               | `+N Name`, faction color, rank badge, progress line, paragon icon.                                                                                                  |
| Professions    | **Custom** (small)       | `Name Level` text and a signed delta badge.                                                                                                                         |
| TravelPoints   | **Custom** (small)       | `Label + N` text and progress line.                                                                                                                                 |
| Transmog       | **Custom** (small)       | Default primary line without `xN`; learned message and Retail effect.                                                                                               |
| LootRolls      | **Custom**, update mode  | Stateful, interactive row driven after creation. Needs lifecycle events and in-place updates (section 3).                                                           |
| Summaries      | **Custom**, replace mode | Values are snapshots; Core must not add them up.                                                                                                                    |
| Notifications  | Core UI, stays internal  | Not a module, not loot.                                                                                                                                             |
| OpenContainers | N/A                      | No rows.                                                                                                                                                            |

No module is covered by the default renderer as it stands. If the default renderer gains an
optional name text and an optional secondary text, TravelPoints, Transmog and Professions get
close, but each still needs one formatting rule. The default renderer's real audience is
third-party event types.

Contract points for #705:

1. Pass renderers the **old** total only, and let them compute the new one. Today's closures mix both.
2. Renderers need the stored link of the first event on a merged row.
3. Display fields must cover: primary, amount suffix, secondary text and color, primary and
   secondary coins (with atlas prefix and abbreviated gold text), item count (value, color, wrap
   character, sign), icon, quality, color, top-left text, highlight set, junk indicator, click
   handler, duration override.
4. `itemCount` is refreshed on `BAG_UPDATE_DELAYED` (`LootDisplayFrame.lua:1287`), so it must be
   re-runnable without a new event.
5. Renderers need the **frame's** config. Modules read `AnyFeatureConfig` (first frame that has
   the feature) or `Styling(MAIN)` (Money and Item Loot no longer, since #725), so moving to per-frame rendering changes behaviour for
   users whose frames differ.
6. Events with an existing `key` need **update/replace** semantics as well as quantity
   accumulation: roll lifecycle events update a row in place, and Summaries rows replace their
   values.
7. Sound moves into Core: play it after per-frame filtering, once per event, only if at least
   one frame shows the row. **Intended behaviour change, lands with #706.** Today ItemLoot plays
   it even when every frame filters the item out.
8. For events with a `unit`, Core prefixes the row key with a **stable** identity: `unit.guid`
   when it is readable and not secret, otherwise `unit.token`. Today's prefix is the token
   (`LootDisplayRow.lua:493`), and tokens are reassigned on roster changes, so a change while a
   row is live can merge two players' loot or split one player's loot. The token fallback keeps
   that risk wherever the guid is unavailable.

## 3. Draft `RLF_PublicLootEvent`

Pure data, no closures. Common fields are flat; per-type facts sit in one sub-table named for
the type, so adding fields stays additive. "New" marks fields no payload carries today.

### Common

| Field       | Type             | Set by                                                              | Optional | Notes                                                                                                              |
| ----------- | ---------------- | ------------------------------------------------------------------- | -------- | ------------------------------------------------------------------------------------------------------------------ |
| `type`      | string           | all                                                                 | no       | `G_RLF.FeatureModule` value                                                                                        |
| `key`       | string           | all                                                                 | no       | Merge identity, **without** the unit prefix. Core adds the prefix (#705 contract point 8)                          |
| `quantity`  | number           | all                                                                 | no       | Signed raw delta. Money: copper. Transmog: 1 (new)                                                                 |
| `isPlayer`  | boolean          | all (new)                                                           | no       | False for PartyLoot                                                                                                |
| `timestamp` | number           | all (new)                                                           | no       | `GetTime()`: session-relative seconds with sub-second precision. Orders events within a burst; not a calendar time |
| `source`    | string           | all (new)                                                           | no       | WoW event that produced it                                                                                         |
| `id`        | number           | Item, Party, Currency, Reputation, Transmog, LootRolls              | yes      | Meaning depends on `type`; see the table below                                                                     |
| `link`      | string           | Item, Party, Currency, Transmog, LootRolls                          | yes      |                                                                                                                    |
| `name`      | string           | Reputation, Professions (new as a field)                            | yes      | Localized                                                                                                          |
| `quality`   | number           | Item, Party, Currency, LootRolls                                    | yes      | True quality; display overrides stay in renderers                                                                  |
| `icon`      | number or string | Item, Party, Currency, Reputation, Professions, Transmog, LootRolls | yes      | Game texture of the thing, not nilled by icon settings. Addon default icons stay in renderers                      |
| `unit`      | table            | PartyLoot                                                           | yes      | `{ token, name?, realm?, class?, guid? }`; all but `token` are new as fields                                       |

### What `id` means per type

| `type`                                       | `id` is                                                            |
| -------------------------------------------- | ------------------------------------------------------------------ |
| ItemLoot                                     | Item id                                                            |
| PartyLoot                                    | Item id                                                            |
| Currency                                     | Currency id                                                        |
| Reputation                                   | Faction id                                                         |
| Transmog                                     | Appearance source id (`itemModifiedAppearanceID`)                  |
| LootRolls                                    | Item id. The roll id is `lootRoll.rollId`                          |
| Money, Experience, Professions, TravelPoints | Not set. The TravelPoints activity id is `travelPoints.activityId` |

### Filter inputs (`filter` sub-table)

| Field                | Type    | Set by                 | Optional |
| -------------------- | ------- | ---------------------- | -------- |
| `itemId`             | number  | Item, Party, LootRolls | yes      |
| `itemQuality`        | number  | Item, Party, LootRolls | yes      |
| `itemClassId`        | number  | Item, Party            | yes      |
| `isCraftingMaterial` | boolean | Party                  | yes      |
| `currencyId`         | number  | Currency               | yes      |

Money needs no filter field: `onlyIncome` becomes a Core per-frame filter on `quantity < 0`,
so spends are published too.

### Per-type sub-tables

| Sub-table            | Field                                                                | Type                    | Optional | Notes                                                                              |
| -------------------- | -------------------------------------------------------------------- | ----------------------- | -------- | ---------------------------------------------------------------------------------- |
| `item` (Item, Party) | `itemLevel`, `subclassId`, `sellPrice`                               | number                  | yes      |                                                                                    |
|                      | `equipLoc`                                                           | string                  | yes      | Token (`INVTYPE_*`), not localized text                                            |
|                      | `fromLink`, `fromItemLevel`                                          | string, number          | yes      | Upgrades, Item only                                                                |
|                      | `isKeystone`, `isMount`, `isLegendary`, `isQuestItem`, `startsQuest` | boolean                 | yes      |                                                                                    |
|                      | `tertiaryStat`, `numSockets`, `isIndestructible`                     | number, number, boolean | yes      |                                                                                    |
|                      | `isUpgrade`, `isNewAppearance`                                       | boolean                 | yes      | For this character at loot time; Item only                                         |
| `money`              | `total`                                                              | number                  | yes      | Wallet copper after the change (new)                                               |
| `currency`           | `total`, `max`, `totalEarned`                                        | number                  | yes      | Raw values                                                                         |
|                      | `displayQuantity`                                                    | number                  | yes      | Only where it differs from `quantity` (see below)                                  |
|                      | `honorLevel`, `honor`, `honorMax`                                    | number                  | yes      | Account-wide honor only; the link and total rewrite stays in the Currency renderer |
| `experience`         | `current`, `max`, `level`                                            | number                  | yes      |                                                                                    |
| `reputation`         | `rank`                                                               | number or string        | yes      |                                                                                    |
|                      | `reaction`, `progress`, `progressMax`                                | number                  | yes      | Replaces preformatted `contextInfo`                                                |
|                      | `kinds`                                                              | table of boolean        | yes      | major, companion, friendship, guild, paragon, warband                              |
|                      | `hasParagonReward`                                                   | boolean                 | yes      |                                                                                    |
| `profession`         | `level`                                                              | number                  | no       |                                                                                    |
| `travelPoints`       | `activityId`, `progress`, `progressMax`                              | number                  | yes      |                                                                                    |
| `transmog`           | `itemLink`                                                           | string                  | yes      |                                                                                    |
| `lootRoll`           | `rollId`                                                             | number                  | no       | **Internal, unstable.** See below                                                  |
|                      | `durationMs`, `result`, `winner`, `rolls`                            | mixed                   | yes      | **Internal, unstable**                                                             |

Not on the event: summary and notification values, auction house price (third-party addon data, queried by the renderer from
`link`), bag and bank counts (live, refreshed by Core), every presentation field above.

`currency.displayQuantity`: only the `CURRENCY_DISPLAY_UPDATE` path (Retail, Forever, Trading
Post) can differ, because it takes `GetBasicCurrencyInfo(id, quantityChange).displayAmount`; the
chat path sets `displayAmount = quantityChange` (`Currency.lua:500`). `CurrencyDisplayInfo` also
has `actualAmount`, and Blizzard uses `displayAmount` for currency containers
(`Blizzard_FrameXMLUtil/CurrencyContainer.lua`). **Which currencies differ is not verified**;
the UI source does not list them.

### Roll lifecycle events (internal, unstable)

LootRolls is outside the stable v1 surface, but it cannot keep writing into rows once modules
are separate addons (#716). Target: events keyed by roll id that update an existing row.

| Event            | Replaces today                                 |
| ---------------- | ---------------------------------------------- |
| `roll_started`   | The payload built in `START_LOOT_ROLL`         |
| `roll_result`    | `row:SetRollResults`, `row:OnMainSpecNeedRoll` |
| `roll_won`       | `row:OnRollWon`                                |
| `roll_cancelled` | `row:OnCancelRoll`, `frame:ReleaseRow`         |

`row:OnPlayerRolled` and `row:OnRollResolved` need a home too, either as fields on
`roll_result` or as events of their own (#705 to settle). The row's own
`GetLootRollItemInfo` call and `moduleRef:_UntrackRoll` need replacing with event data and a
row-released callback.

### Not public in v1

| Producer      | Status                                                                                                                                                                                             |
| ------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Summaries     | Internal. A **consumer** of the stream (#708): it needs `type`, `key`, `filter.itemId`, `quality`, all of which are on the event. Its junk total and bag space rows are not public events for now. |
| Notifications | Internal. Core's own UI, not a module.                                                                                                                                                             |

Computing `isUpgrade`, `startsQuest` and `isNewAppearance` is already unconditional in
`ItemLoot:BuildPayload`, so publishing them adds no new cost.

## 4. `G_RLF` dependencies beyond the payload

Every module also uses `FeatureBase`, DI, logging, `LootElementBase`, `FeatureModule`, `L` and
`DbAccessor:IsFeatureNeededByAnyFrame`. Every module with an icon reads `enableIcon` and
`db.global.misc.hideAllIcons`.

| Module       | DB reads                                                                                                                                                                    | `TextTemplateEngine`                | Adapters / helpers                                                                                  | Other internals                                                                                                                                                                                                                                                                                |
| ------------ | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ----------------------------------- | --------------------------------------------------------------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| ItemLoot     | The rendered frame's `itemLoot` config and styling (#725), `misc.showOneQuantity`, `misc.showBagBankCounts`; the AH source stays global                                                                           | provider + rows                     | `WoWAPI.ItemLoot`, `ItemInfo` (+Equipment, Keystone, Transmog), `LootSender`, `AuctionIntegrations` | `ItemQualEnum`, `Expansion`, `Frames`, `PricesEnum`, `HighlightStyle`, `HighlightCorner`, `HighlightIndicatorAtlases`, `AtlasIconCoefficients`, `equipSlotMap`, armor class mappings, `TertiaryStats`, `tertiaryToString`, `RGBAToHexFormat`, `SoundService`, `SendMessage("RLF_ITEM_LOOTED")` |
| PartyLoot    | `AnyFeatureConfig("partyLoot")`, `misc.showOneQuantity`                                                                                                                     | no                                  | `WoWAPI.PartyLoot`, `ItemInfo`, `LootSender`                                                        | `ItemQualEnum`, `Expansion`, `IsForever`                                                                                                                                                                                                                                                       |
| Money        | The rendered frame's `money` config (#725)                                                                                                                                                 | provider + rows, `AbbreviateNumber` | `WoWAPI.Money`                                                                                      | `DefaultIcons`, `ItemQualEnum`, `SoundService` (including loot-window mute)                                                                                                                                                                                                                    |
| Currency     | `AnyFeatureConfig("currency")`, `misc.showOneQuantity`                                                                                                                      | provider + rows                     | `WoWAPI.Currency` (uses `C_Everywhere`)                                                             | `hiddenCurrencies`, `ExtractCurrencyID`, `Expansion`, `IsRetail`, `IsForever`, `RGBAToHexFormat`                                                                                                                                                                                               |
| Experience   | `AnyFeatureConfig("experience")`                                                                                                                                            | provider + rows                     | `WoWAPI.Experience`                                                                                 | `DefaultIcons`, `ItemQualEnum`, `RGBAToHexFormat`                                                                                                                                                                                                                                              |
| Reputation   | `AnyFeatureConfig("reputation")`, `Styling(MAIN)`; **writes** `db.global.warbandFactions`, `db.char.repFactions`, `db.locale.factionMap`, `db.locale.accountWideFactionMap` | provider + rows                     | `WoWAPI.Reputation`, `RepUtils` (calls `C_*` directly), `LegacyRepParsing`, `ClassicToRetail`       | `HasModernReputationAPI`, `Expansion`, `ItemQualEnum`, `DefaultIcons`, `AtlasIconCoefficients`, `RGBAToHexFormat`                                                                                                                                                                              |
| Professions  | `AnyFeatureConfig("profession")`                                                                                                                                            | no                                  | `WoWAPI.Professions`                                                                                | `CreatePatternSegmentsForStringNumber`, `ExtractDynamicsFromPattern`, `RGBAToHexFormat`, `DefaultIcons`                                                                                                                                                                                        |
| TravelPoints | `AnyFeatureConfig("travelPoints")`                                                                                                                                          | no                                  | `WoWAPI.TravelPoints`                                                                               | `DefaultIcons`, `RGBAToHexFormat`, `IsRetail`, `IsForever`                                                                                                                                                                                                                                     |
| Transmog     | `AnyFeatureConfig("transmog")`                                                                                                                                              | provider + rows                     | `WoWAPI.Transmog`                                                                                   | `DefaultIcons`, `ItemQualEnum`                                                                                                                                                                                                                                                                 |
| LootRolls    | feature config via row options                                                                                                                                              | no                                  | `WoWAPI.LootRolls` (not DI); direct `C_Timer`, `hooksecurefunc("RollOnLoot")`                       | `LootDisplay:GetAllFrames`, row and frame methods, `BlizzModule.LootRollFrames`, `HasModernLootHistoryAPI`                                                                                                                                                                                     |
| Summaries    | `AnyFeatureConfig("summaries")`, `Feature(frameId, "itemLoot")`, `db.global.frames`                                                                                         | no                                  | `WoWAPI.Summaries` (Vendor addon)                                                                   | `LootDisplay:GetFrame`, row `ApplyJunkIndicator`, `RegisterMessage("RLF_ITEM_LOOTED")`, `DefaultIcons`, `RGBAToHexFormat`                                                                                                                                                                      |

For #710 and #716, the hard couplings if modules become separate addons:

- LootRolls and Summaries reach into live frames and rows.
- Summaries depends on an ItemLoot internal message that carries a row key.
- Reputation owns persisted caches in three DB scopes.
- Every module's icon, color and text settings are read from `G_RLF.DbAccessor`.

## 5. Midnight secret values

Checked with `/wow-dev:wow-api` against `Blizzard_APIDocumentationGenerated` for retail
(`live` 12.1.5.70961), Forever (1.60.1.71139), MoP Classic (5.5.4.71089), TBC Anniversary
(2.5.6.70577) and Classic Era (1.15.9.70576).

Predicates, quoted from `SecretPredicatesDocumentation.lua` on `live`:

- `SecretInChatMessagingLockdown`: secret during encounter, challenge mode or PvP match
  restrictions, and on communication-restricted maps such as dungeons and raids.
- `SecretWhenUnitIdentityRestricted`: secret when the unit is not player-controlled or in the
  party or raid.
- `SecretWhenUnitNameIdentityRestricted`: the same rules, except player units in PvP.

### Verified in the documentation

| Source                                                                                                                                                                                                                                                                                                                                                 | Retail and Forever                                          | Classic refs            | Used by                                    |
| ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ | ----------------------------------------------------------- | ----------------------- | ------------------------------------------ |
| `CHAT_MSG_SKILL`                                                                                                                                                                                                                                                                                                                                       | `SecretInChatMessagingLockdown`                             | no annotation           | Professions                                |
| `CHAT_MSG_LOOT`, `CHAT_MSG_CURRENCY`, `CHAT_MSG_COMBAT_FACTION_CHANGE`                                                                                                                                                                                                                                                                                 | no event-level secret flag                                  | no annotation           | Item, Party, Currency, Reputation          |
| `UnitName`                                                                                                                                                                                                                                                                                                                                             | `SecretWhenUnitNameIdentityRestricted`                      | no annotation           | Party, LootSender                          |
| `UnitClass`                                                                                                                                                                                                                                                                                                                                            | `SecretWhenUnitIdentityRestricted`; `className` conditional | no annotation           | Party, equipment checks                    |
| `UnitGUID`                                                                                                                                                                                                                                                                                                                                             | `SecretWhenUnitIdentityRestricted`                          | no secret flag          | Party                                      |
| `UnitSex`, `UnitHonorLevel`                                                                                                                                                                                                                                                                                                                            | `SecretWhenUnitIdentityRestricted`                          | not checked for secrets | Reputation, Currency (player only)         |
| `UnitXP`, `UnitHonor`, `UnitLevel`                                                                                                                                                                                                                                                                                                                     | argument annotation only, no secret return                  | no annotation           | Experience, Currency                       |
| `PLAYER_MONEY`, `PLAYER_XP_UPDATE`, `CURRENCY_DISPLAY_UPDATE`, `FACTION_STANDING_CHANGED`, `MAJOR_FACTION_RENOWN_LEVEL_CHANGED`, `PERKS_ACTIVITY_COMPLETED`, `PERKS_PROGRAM_CURRENCY_REFRESH`, `TRANSMOG_COLLECTION_SOURCE_ADDED`, `START_LOOT_ROLL`, `LOOT_ITEM_ROLL_WON`, `LOOT_HISTORY_UPDATE_DROP`, `GET_ITEM_INFO_RECEIVED`, `BAG_UPDATE_DELAYED` | no secret flag (where the event exists)                     | no secret flag          | various                                    |
| `CurrencyInfo`, `ReputationInfo`, `Container`, `LootHistory`, `Loot` documentation files                                                                                                                                                                                                                                                               | argument annotations only                                   | no annotation           | Currency, Reputation, Summaries, LootRolls |
| `GetMoney`                                                                                                                                                                                                                                                                                                                                             | no annotation                                               | no annotation           | Money                                      |

### Inferred, not verified

| Claim                                                                                                                                                              | Basis                                                                                                                                             |
| ------------------------------------------------------------------------------------------------------------------------------------------------------------------ | ------------------------------------------------------------------------------------------------------------------------------------------------- |
| `player`, `partyN` and `raidN` queries are not secret                                                                                                              | Predicate wording. PartyLoot only queries those tokens. Not tested in game.                                                                       |
| `CHAT_MSG_LOOT` text can still arrive secret in some context                                                                                                       | The modules guard it with `issecretvalue`; the docs do not require it. Keep the guards.                                                           |
| `guid` and `playerName2` are as safe as `text`                                                                                                                     | Only `text` is guarded (`ItemLoot.lua:753`, `PartyLoot.lua:226`). `LootSender.IsMe` and PartyLoot compare and pattern-match the others unguarded. |
| Globals absent from the generated docs (`GetLootRollItemInfo`, `GetLootRollItemLink`, `GetInventoryItemLink`, `GetPlayerGuid`, `GetProfessionInfo`) are not secret | No documentation either way.                                                                                                                      |
| Tooltip lines can be secret                                                                                                                                        | Code already guards them (`WoWAPIAdapters.lua` `ItemStartsQuest`).                                                                                |

### Consequences for the public event

- Professions loses skill-ups wherever chat messaging is locked down. The public stream
  inherits that gap; it should be documented for consumers.
- Core should not publish a secret value: omit an optional field, drop the event if a required
  one is secret. A third party that compares or concatenates a secret value will error.
- `issecretvalue` does not exist on every flavor, so the check goes behind an adapter in
  `utils/WoWAPIAdapters.lua`, per `docs/agent/conventions.md`.
- Check only the string and identity fields known to be at risk, not a deep walk of every event:
  `unit.name`, `unit.realm`, `unit.class`, `unit.guid`, and chat-derived strings (`link`, and
  `name` for Professions and chat-parsed Reputation).

## 6. Per-flavor differences affecting the event shape

Flavors from `## Interface`: Classic Era 11509, Forever 16001, TBC 20506, MoP 50504, Retail
120105 and 120107. `G_RLF:IsRetail()` is true on Forever. "Event exists" below means present in
that ref's generated documentation, not confirmed in a running client.

| Type         | Difference                                                                                                                                                                                                                         | Event impact                                                       |
| ------------ | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------ |
| ItemLoot     | Quest-start detection uses `C_TooltipInfo` or a hidden tooltip; appearance-collected logic branches by expansion; keystones need `C_Item.IsItemKeystoneByID`; warband counts depend on an atlas                                    | `isKeystone`, `isNewAppearance`, `startsQuest` optional            |
| PartyLoot    | Forever names are first + last with no realm; class color source differs before BfA                                                                                                                                                | `unit.realm` optional                                              |
| Money        | `LOOT_READY` only where valid (sound mute)                                                                                                                                                                                         | none                                                               |
| Currency     | Off on Era and TBC. MoP parses `CHAT_MSG_CURRENCY`: positive only, defaults to 1. Retail and Forever use `CURRENCY_DISPLAY_UPDATE`, signed. Trading Post currency is Retail only. Honor and Ethereal Strands cases are modern only | `quantity` sign differs by flavor; type unavailable on Era and TBC |
| Experience   | None found                                                                                                                                                                                                                         | none                                                               |
| Reputation   | `FACTION_STANDING_CHANGED` is used where valid (documented on all five refs), else chat parsing. Delver's Journey needs `IsRetail()` or expansion TWW+. Major, companion and paragon data need modern APIs                         | `kinds`, `reaction`, `progress*` optional                          |
| Professions  | `GetProfessions` is referenced by Blizzard UI on all five refs; Era runtime behaviour not verified. Falls back to a default icon                                                                                                   | `icon` may be the addon default                                    |
| TravelPoints | Retail only (not Forever)                                                                                                                                                                                                          | type unavailable elsewhere                                         |
| Transmog     | Event exists on all five refs; highlight is `IsRetail()` only                                                                                                                                                                      | none                                                               |
| LootRolls    | Modern loot history (encounter and drop ids) vs index-based classic API; `CANCEL_ALL_LOOT_ROLLS` and `MAIN_SPEC_NEED_ROLL` on Retail and Forever only; disenchant on classic, transmog on modern                                   | roll result shape would need normalising                           |
| Summaries    | None in payload shape                                                                                                                                                                                                              | none                                                               |

#704's "which types exist on this flavor" query needs the Currency and TravelPoints gates above.

## 7. Decisions and open questions

### Decided (orchestrator, 2026-12-03)

| Topic                    | Decision                                                                                                                                                                        | Lands in   |
| ------------------------ | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ---------- |
| Money `onlyIncome`       | Core per-frame filter; spends are published                                                                                                                                     | #704, #706 |
| Hidden currencies        | Dropped in the module                                                                                                                                                           |            |
| Module enablement        | Enabled if any frame needs it **or** the API has a subscriber for the type. **Requirement for #704:** the registry exposes a "has subscribers for type X" check.                | #704       |
| LootRolls                | Outside the stable v1 surface; moves to internal lifecycle events keyed by roll id. **Requirement for #705:** update/replace semantics for events sharing a key.                | #705       |
| Summaries, Notifications | Not public in v1. Summaries consumes the stream. Notifications stays Core UI.                                                                                                   | #708       |
| Currency quantity        | `quantity` is the raw delta; `currency.displayQuantity` optional; honor rewrite is renderer work                                                                                | #704       |
| Sound                    | Moves into Core, after per-frame filtering, once per event if any frame shows it. Intended behaviour change.                                                                    | #706       |
| Summaries output         | Goes through Core as an internal event, not public in v1. #708's wording is updated.                                                                                            | #708       |
| Localized strings        | Publish localized `name` and `rank` alongside the numeric id or `reaction`. Professions has no id from chat.                                                                    | #704       |
| Player-relative flags    | Publish `isUpgrade` and `isNewAppearance`, documented as "for this character at loot time".                                                                                     | #704       |
| Rendering config         | The #706 pilot keeps `AnyFeatureConfig` / `Styling(MAIN)`. Per-frame rendering config is a visible change for multi-frame users: #725, done for Money and Item Loot. | #706       |

### Open

Not addressed by this audit or the API work; filing is to be raised with the maintainer.

| #   | Item                                                                                                                                                                                | Recommendation                       |
| --- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ------------------------------------ |
| 1   | Reputation's first sighting of an uncached faction returns the whole standing as the delta (`ReputationHelpers.lua` `getDeltaAndUpdateCache`). A consumer would see that as a gain. | Confirm in game, then file as a bug. |
| 2   | Existing quirks: Transmog sets no `quantity`; `"A former party member"` is not localized; row durations read the `itemLoot` config for Party Loot rows.                             | File separately.                     |
