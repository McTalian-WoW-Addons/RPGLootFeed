---@meta _
---@class ItemButton
---@field ProfessionQualityOverlay? Texture Overlay showing profession quality

---@meta _
---@class _G
---@field public SKILL_RANK_UP string

--- Base class for per-frame feature configuration.
---@class RLF_FeatureConfig
---@field enabled boolean

---@class RLF_BackgroundColorOverride
---@field enabled boolean
---@field gradientStart number[]
---@field gradientEnd number[]
---@field textureColor number[]

---@class RLF_FeatureConfig_ItemLoot : RLF_FeatureConfig
---@field backgroundOverride RLF_BackgroundColorOverride
---@field itemCountTextEnabled boolean
---@field itemCountTextColor number[]
---@field itemCountTextWrapChar WrapCharEnum
---@field itemQualitySettings table
---@field itemHighlights table
---@field auctionHouseSource string
---@field pricesForSellableItems string
---@field vendorIconTexture string
---@field auctionHouseIconTexture string
---@field sounds table
---@field textStyleOverrides table
---@field ignoreItemIds table
---@field enableIcon boolean

---@class RLF_FeatureConfig_PartyLoot : RLF_FeatureConfig
---@field backgroundOverride RLF_BackgroundColorOverride
---@field itemQualityFilter table
---@field hideServerNames boolean
---@field onlyEpicAndAboveInRaid boolean
---@field onlyEpicAndAboveInInstance boolean
---@field ignoreItemIds table
---@field enableIcon boolean
---@field enablePartyAvatar boolean

---@class RLF_FeatureConfig_Currency : RLF_FeatureConfig
---@field backgroundOverride RLF_BackgroundColorOverride
---@field currencyTotalTextEnabled boolean
---@field currencyTotalTextColor number[]
---@field currencyTotalTextWrapChar WrapCharEnum
---@field lowerThreshold number
---@field upperThreshold number
---@field lowestColor number[]
---@field midColor number[]
---@field upperColor number[]
---@field ignoreCurrencyIds table
---@field enableIcon boolean

---@class RLF_FeatureConfig_Money : RLF_FeatureConfig
---@field backgroundOverride RLF_BackgroundColorOverride
---@field showMoneyTotal boolean
---@field moneyTotalColor number[]
---@field moneyTextWrapChar WrapCharEnum
---@field abbreviateTotal boolean
---@field accountantMode boolean
---@field onlyIncome boolean
---@field overrideMoneyLootSound boolean
---@field moneyLootSound string
---@field enableIcon boolean

---@class RLF_FeatureConfig_Experience : RLF_FeatureConfig
---@field backgroundOverride RLF_BackgroundColorOverride
---@field experienceTextColor number[]
---@field showCurrentLevel boolean
---@field currentLevelColor number[]
---@field currentLevelTextWrapChar WrapCharEnum
---@field enableIcon boolean

---@class RLF_FeatureConfig_Reputation : RLF_FeatureConfig
---@field backgroundOverride RLF_BackgroundColorOverride
---@field defaultRepColor number[]
---@field secondaryTextAlpha number
---@field enableRepLevel boolean
---@field repLevelColor number[]
---@field repLevelTextWrapChar WrapCharEnum
---@field enableIcon boolean
---@field repIconTexture string  Empty string means "use the flavor default".

---@class RLF_FeatureConfig_Profession : RLF_FeatureConfig
---@field backgroundOverride RLF_BackgroundColorOverride
---@field showSkillChange boolean
---@field skillColor number[]
---@field skillTextWrapChar WrapCharEnum
---@field enableIcon boolean

---@class RLF_FeatureConfig_TravelPoints : RLF_FeatureConfig
---@field backgroundOverride RLF_BackgroundColorOverride
---@field textColor number[]
---@field enableIcon boolean

---@class RLF_FeatureConfig_Transmog : RLF_FeatureConfig
---@field backgroundOverride RLF_BackgroundColorOverride
---@field enableTransmogEffect boolean
---@field enableBlizzardTransmogSound boolean
---@field enableIcon boolean

--- All per-frame feature configurations keyed by feature name.
---@class RLF_FrameFeatures
---@field itemLoot RLF_FeatureConfig_ItemLoot
---@field partyLoot RLF_FeatureConfig_PartyLoot
---@field currency RLF_FeatureConfig_Currency
---@field money RLF_FeatureConfig_Money
---@field experience RLF_FeatureConfig_Experience
---@field reputation RLF_FeatureConfig_Reputation
---@field profession RLF_FeatureConfig_Profession
---@field travelPoints RLF_FeatureConfig_TravelPoints
---@field transmog RLF_FeatureConfig_Transmog

--- Per-frame configuration stored under db.global.frames[id].
---@class RLF_ConfigReposition
---@field duration number

---@class RLF_ConfigAnimations
---@field enter table
---@field exit table
---@field hover table
---@field update table
---@field reposition RLF_ConfigReposition

---@class RLF_ConfigFrameInteractions
---@field override boolean Use this frame's toggles instead of the global interaction settings.
---@field tooltips boolean Show item tooltips on hover.
---@field itemClicks boolean Item clicks (item link, dress up, chat link).
---@field rightClickDismiss boolean Right-click dismisses a row.
---@field pinOnHover boolean Lock row position while hovered.
---@field rollButtons boolean Loot roll Need/Greed/Pass buttons respond to the mouse.

---@class RLF_FrameConfig
---@field name string Display name shown in the config UI.
---@field interactions RLF_ConfigFrameInteractions
---@field positioning RLF_ConfigPositioning
---@field sizing RLF_ConfigSizing
---@field styling RLF_ConfigStyling
---@field animations RLF_ConfigAnimations
---@field features RLF_FrameFeatures

--- Unit a loot event is about, when it is not about the player alone.
---@class RLF_PublicLootEvent_Unit
---@field token string Unit token. Tokens are reassigned on roster changes.
---@field name? string
---@field realm? string
---@field class? string Class file name
---@field guid? string

--- Facts Core needs to run per-frame filters.
---@class RLF_PublicLootEvent_Filter
---@field itemId? number ItemLoot, PartyLoot, LootRolls
---@field itemQuality? number ItemLoot, PartyLoot, LootRolls
---@field itemClassId? number ItemLoot, PartyLoot
---@field isCraftingMaterial? boolean PartyLoot
---@field currencyId? number Currency

---@class RLF_PublicLootEvent_Item
---@field itemLevel? number
---@field subclassId? number
---@field sellPrice? number
---@field equipLoc? string Token (INVTYPE_*), not localized text
---@field fromLink? string Upgrades, ItemLoot only
---@field fromItemLevel? number Upgrades, ItemLoot only
---@field isKeystone? boolean
---@field isMount? boolean
---@field isLegendary? boolean
---@field isQuestItem? boolean
---@field startsQuest? boolean
---@field tertiaryStat? number
---@field numSockets? number
---@field isIndestructible? boolean
---@field isUpgrade? boolean For this character at loot time; ItemLoot only
---@field isNewAppearance? boolean For this character at loot time; ItemLoot only

---@class RLF_PublicLootEvent_Money
---@field total? number Wallet copper after the change

---@class RLF_PublicLootEvent_Currency
---@field total? number
---@field max? number
---@field totalEarned? number
---@field displayQuantity? number Only where it differs from the event's quantity
---@field honorLevel? number Account-wide honor only
---@field honor? number Account-wide honor only
---@field honorMax? number Account-wide honor only

---@class RLF_PublicLootEvent_Experience
---@field current? number
---@field max? number
---@field level? number

---@class RLF_PublicLootEvent_ReputationKinds
---@field major? boolean
---@field companion? boolean
---@field friendship? boolean
---@field guild? boolean
---@field paragon? boolean
---@field warband? boolean

---@class RLF_PublicLootEvent_Reputation
---@field rank? number|string Number, or localized standing label
---@field reaction? number
---@field progress? number
---@field progressMax? number
---@field kinds? RLF_PublicLootEvent_ReputationKinds
---@field hasParagonReward? boolean

---@class RLF_PublicLootEvent_Profession
---@field level number

---@class RLF_PublicLootEvent_TravelPoints
---@field activityId? number
---@field progress? number
---@field progressMax? number

---@class RLF_PublicLootEvent_Transmog
---@field itemLink? string

--- Internal and unstable: not part of the public surface.
---@class RLF_PublicLootEvent_LootRoll
---@field rollId number
---@field durationMs? number
---@field result? any
---@field winner? any
---@field rolls? any

--- One loot event on the public stream: pure data, no closures. A raw delta,
--- published before any per-frame filtering. Every subscriber gets the same
--- table, so treat it as read-only; Core's consumer copies what it needs and
--- never keeps a reference, so a subscriber that writes to it cannot change a
--- row. Fields are only ever added; removing one or changing its meaning bumps
--- API_VERSION.
--- Per-type facts sit in the sub-table named for the type.
--- See .github/docs/public-api-payload-audit.md.
---@class RLF_PublicLootEvent
---@field type string G_RLF.FeatureModule value
---@field key string Merge identity, without any unit prefix
---@field quantity number Signed raw delta. Money: copper
---@field isPlayer boolean False for PartyLoot
---@field timestamp number GetTime(): session-relative seconds, not a calendar time. Stamped at publish when missing
---@field source string WoW event that produced it
---@field id? number Item id (ItemLoot, PartyLoot, LootRolls), currency id, faction id, or appearance source id (Transmog)
---@field link? string ItemLoot, PartyLoot, Currency, Transmog, LootRolls
---@field name? string Localized. Reputation, Professions
---@field quality? number True quality. ItemLoot, PartyLoot, Currency, LootRolls
---@field icon? number|string Game texture of the thing; never an addon default
---@field unit? RLF_PublicLootEvent_Unit PartyLoot
---@field filter? RLF_PublicLootEvent_Filter
---@field item? RLF_PublicLootEvent_Item ItemLoot, PartyLoot
---@field money? RLF_PublicLootEvent_Money
---@field currency? RLF_PublicLootEvent_Currency
---@field experience? RLF_PublicLootEvent_Experience
---@field reputation? RLF_PublicLootEvent_Reputation
---@field profession? RLF_PublicLootEvent_Profession
---@field travelPoints? RLF_PublicLootEvent_TravelPoints
---@field transmog? RLF_PublicLootEvent_Transmog
---@field lootRoll? RLF_PublicLootEvent_LootRoll
