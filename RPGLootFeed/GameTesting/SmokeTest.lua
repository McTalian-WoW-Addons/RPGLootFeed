---@type string, table
local addonName, ns = ...

---@class G_RLF
local G_RLF = ns

local C = LibStub("C_Everywhere")

--@alpha@
-- trunk-ignore-begin(no-invalid-prints/invalid-print)
---@type RLF_TestMode
local TestMode = G_RLF.RLF:GetModule(G_RLF.SupportModule.TestMode) --[[@as RLF_TestMode]]
local runner = LibStub("LibGameTest-1.0"):NewRunner(
	"Smoke Test",
	TestMode:RunnerOptions({
		printHeader = function(msg)
			G_RLF:Print(msg)
		end,
		printLine = print,
		raiseError = error,
	})
)

--- Print a diagnostic line and keep it with the saved results.
local function note(text)
	TestMode:LogDiagnostic("Smoke Test", text)
end

local function testGetItemInfo(id)
	local itemName, itemLink, itemQuality, itemLevel, itemMinLevel, itemType, itemSubType, itemStackCount, itemEquipLoc, itemTexture, sellPrice, classID, subclassID, bindType, expansionID, _, isCraftingReagent =
		C.Item.GetItemInfo(id)
	runner:assertEqual(itemName ~= nil, true, "Global: C.Item.GetItemInfo(" .. id .. ").itemName")
	runner:assertEqual(itemLink ~= nil, true, "Global: C.Item.GetItemInfo(" .. id .. ").itemLink")
	runner:assertEqual(itemQuality ~= nil, true, "Global: C.Item.GetItemInfo(" .. id .. ").itemQuality")
	runner:assertEqual(itemLevel ~= nil, true, "Global: C.Item.GetItemInfo(" .. id .. ").itemLevel")
	runner:assertEqual(itemMinLevel ~= nil, true, "Global: C.Item.GetItemInfo(" .. id .. ").itemMinLevel")
	runner:assertEqual(itemType ~= nil, true, "Global: C.Item.GetItemInfo(" .. id .. ").itemType")
	runner:assertEqual(itemSubType ~= nil, true, "Global: C.Item.GetItemInfo(" .. id .. ").itemSubType")
	runner:assertEqual(itemStackCount ~= nil, true, "Global: C.Item.GetItemInfo(" .. id .. ").itemStackCount")
	runner:assertEqual(itemEquipLoc ~= nil, true, "Global: C.Item.GetItemInfo(" .. id .. ").itemEquipLoc")
	runner:assertEqual(itemTexture ~= nil, true, "Global: C.Item.GetItemInfo(" .. id .. ").itemTexture")
	runner:assertEqual(sellPrice ~= nil, true, "Global: C.Item.GetItemInfo(" .. id .. ").sellPrice")
	runner:assertEqual(classID ~= nil, true, "Global: C.Item.GetItemInfo(" .. id .. ").classID")
	runner:assertEqual(subclassID ~= nil, true, "Global: C.Item.GetItemInfo(" .. id .. ").subclassID")
	runner:assertEqual(bindType ~= nil, true, "Global: C.Item.GetItemInfo(" .. id .. ").bindType")
	runner:assertEqual(expansionID ~= nil, true, "Global: C.Item.GetItemInfo(" .. id .. ").expansionID")
	runner:assertEqual(isCraftingReagent ~= nil, true, "Global: C.Item.GetItemInfo(" .. id .. ").isCraftingReagent")
end

local function testWoWGlobals()
	runner:assertEqual(type(EventRegistry), "table", "Global: EventRegistry")
	runner:assertEqual(type(C.CVar.SetCVar), "function", "Global C.CVar.SetCVar")
	local value, defaultValue, isStoredServerAccount, isStoredServerCharacter, isLockedFromUser, isSecure, isReadonly =
		C.CVar.GetCVarInfo("autoLootDefault")
	runner:assertEqual(value ~= nil, true, "Global: C.CVar.GetCVarInfo autoLootDefault value")
	runner:assertEqual(defaultValue ~= nil, true, "Global: C.CVar.GetCVarInfo autoLootDefault defaultValue")
	runner:assertEqual(
		isStoredServerAccount ~= nil,
		true,
		"Global: C.CVar.GetCVarInfo autoLootDefault isStoredServerAccount"
	)
	runner:assertEqual(
		isStoredServerCharacter ~= nil,
		true,
		"Global: C.CVar.GetCVarInfo autoLootDefault isStoredServerCharacter"
	)
	runner:assertEqual(isLockedFromUser ~= nil, true, "Global: C.CVar.GetCVarInfo autoLootDefault isLockedFromUser")
	runner:assertEqual(isSecure ~= nil, true, "Global: C.CVar.GetCVarInfo autoLootDefault isSecure")
	runner:assertEqual(isReadonly ~= nil, true, "Global: C.CVar.GetCVarInfo autoLootDefault isReadonly")
	runner:assertEqual(type(ChatFrameUtil.ForEachChatFrame), "function", "Global: ChatFrameUtil.ForEachChatFrame")
	runner:assertEqual(type(ChatFrame_RemoveMessageGroup), "function", "Global: ChatFrame_RemoveMessageGroup")
	runner:assertEqual(type(Enum.ItemQuality), "table", "Global: Enum.ItemQuality")
	runner:assertEqual(type(GetFonts), "function", "Global: GetFonts")

	if GetExpansionLevel() > G_RLF.Expansion.CLASSIC or G_RLF:IsRetail() then
		runner:assertEqual(type(GetPlayerGuid), "function", "Global: GetPlayerGuid")
	end

	if GetExpansionLevel() >= G_RLF.Expansion.DF then
		runner:assertEqual(type(GetNameAndServerNameFromGUID), "function", "Global: GetNameAndServerNameFromGUID")
	end

	if GetExpansionLevel() >= G_RLF.Expansion.WOD or G_RLF:IsForever() then
		runner:assertEqual(type(BossBanner), "table", "Global: BossBanner")
	end

	runner:assertEqual(type(LootAlertSystem.AddAlert), "function", "Global: LootAlertSystem.AddAlert")

	if GetExpansionLevel() >= G_RLF.Expansion.WOTLK then
		runner:assertEqual(type(C.CurrencyInfo.GetCurrencyInfo), "function", "Global: C.CurrencyInfo.GetCurrencyInfo")
		local info = C.CurrencyInfo.GetCurrencyInfo(241)
		runner:assertEqual(info ~= nil, true, "Global: C.CurrencyInfo.GetCurrencyInfo(241)")
		runner:assertEqual(info.description ~= nil, true, "Global: C.CurrencyInfo.GetCurrencyInfo(241).description")
		runner:assertEqual(info.iconFileID ~= nil, true, "Global: C.CurrencyInfo.GetCurrencyInfo(241).iconFileID")
		runner:assertEqual(info.currencyID ~= nil, true, "Global: C.CurrencyInfo.GetCurrencyInfo(241).currencyID")
	end
	if GetExpansionLevel() >= G_RLF.Expansion.SL then
		runner:assertEqual(C.CurrencyInfo.GetCurrencyLink(1813) ~= nil, true, "Global: C.CurrencyInfo.GetCurrencyLink")
	end

	runner:assertEqual(type(UnitXP), "function", "Global: UnitXP")
	runner:assertEqual(type(UnitXPMax), "function", "Global: UnitXPMax")
	runner:assertEqual(type(UnitLevel), "function", "Global: UnitLevel")
	runner:assertEqual(type(C.Item.GetItemInfo), "function", "Global: C.Item.GetItemInfo")
	runner:assertEqual(type(GetInventoryItemLink), "function", "Global: GetInventoryItemLink")
	local legSlot = G_RLF.equipSlotMap["INVTYPE_LEGS"] --[[@as number]]
	local link = GetInventoryItemLink("player", legSlot)
	local isCached = C.Item.GetItemInfo(link) ~= nil
	if not isCached then
		note("Item not cached, skipping GetItemInfo test")
	else
		testGetItemInfo(link)
	end
	runner:assertEqual(type(GetMoney), "function", "Global: GetMoney")
	runner:assertEqual(
		type(C.CurrencyInfo.GetCoinTextureString),
		"function",
		"Global: C.CurrencyInfo.GetCoinTextureString"
	)
	runner:assertEqual(type(FACTION_STANDING_INCREASED), "string", "Global: FACTION_STANDING_INCREASED")
	runner:assertEqual(
		type(FACTION_STANDING_INCREASED_ACH_BONUS),
		"string",
		"Global: FACTION_STANDING_INCREASED_ACH_BONUS"
	)
	runner:assertEqual(type(FACTION_STANDING_INCREASED_BONUS), "string", "Global: FACTION_STANDING_INCREASED_BONUS")
	runner:assertEqual(
		type(FACTION_STANDING_INCREASED_DOUBLE_BONUS),
		"string",
		"Global: FACTION_STANDING_INCREASED_DOUBLE_BONUS"
	)
	runner:assertEqual(type(FACTION_STANDING_DECREASED), "string", "Global: FACTION_STANDING_DECREASED")

	if GetExpansionLevel() >= G_RLF.Expansion.SL then
		runner:assertEqual(
			type(FACTION_STANDING_INCREASED_ACCOUNT_WIDE),
			"string",
			"Global: FACTION_STANDING_INCREASED_ACCOUNT_WIDE"
		)
		runner:assertEqual(
			type(FACTION_STANDING_DECREASED_ACCOUNT_WIDE),
			"string",
			"Global: FACTION_STANDING_DECREASED_ACCOUNT_WIDE"
		)
	end

	if GetExpansionLevel() >= G_RLF.Expansion.TWW then
		runner:assertEqual(
			type(FACTION_STANDING_INCREASED_ACH_BONUS_ACCOUNT_WIDE),
			"string",
			"Global: FACTION_STANDING_INCREASED_ACH_BONUS_ACCOUNT_WIDE"
		)
	end

	runner:assertEqual(type(C.Reputation), "table", "Global: C.Reputation")

	if GetExpansionLevel() >= G_RLF.Expansion.DF then
		runner:assertEqual(type(C.Reputation.IsMajorFaction), "function", "Global: C.Reputation.IsMajorFaction")
		runner:assertEqual(type(ACCOUNT_WIDE_FONT_COLOR), "table", "Global: ACCOUNT_WIDE_FONT_COLOR")
	end

	if GetExpansionLevel() >= G_RLF.Expansion.LEGION then
		runner:assertEqual(type(C.Reputation.IsFactionParagon), "function", "Global: C.Reputation.IsFactionParagon")
	end

	if GetExpansionLevel() >= G_RLF.Expansion.TWW then
		runner:assertEqual(type(C.Reputation.GetFactionDataByID), "function", "Global: C.Reputation.GetFactionDataByID")
	end

	runner:assertEqual(type(FACTION_GREEN_COLOR), "table", "Global: FACTION_GREEN_COLOR")
	runner:assertEqual(type(FACTION_BAR_COLORS), "table", "Global: FACTION_BAR_COLORS")
end

--- Feature module name → DB feature key mapping
--- These keys correspond to db.global.frames[frameId].features[key]
local featureDbKeyMap = {
	[G_RLF.FeatureModule.ItemLoot] = "itemLoot",
	[G_RLF.FeatureModule.PartyLoot] = "partyLoot",
	[G_RLF.FeatureModule.Currency] = "currency",
	[G_RLF.FeatureModule.Money] = "money",
	[G_RLF.FeatureModule.Experience] = "experience",
	[G_RLF.FeatureModule.Reputation] = "reputation",
	[G_RLF.FeatureModule.Profession] = "profession",
	[G_RLF.FeatureModule.TravelPoints] = "travelPoints",
	[G_RLF.FeatureModule.Transmog] = "transmog",
	[G_RLF.FeatureModule.LootRolls] = "lootRolls",
}

local function testModuleRegistration()
	for enumKey, moduleName in pairs(G_RLF.FeatureModule) do
		local module = G_RLF.RLF:GetModule(moduleName, true)
		runner:assertEqual(module ~= nil, true, "FeatureModule registered: " .. moduleName)
	end

	for enumKey, moduleName in pairs(G_RLF.SupportModule) do
		local module = G_RLF.RLF:GetModule(moduleName, true)
		runner:assertEqual(module ~= nil, true, "SupportModule registered: " .. moduleName)
	end

	for enumKey, moduleName in pairs(G_RLF.BlizzModule) do
		local module = G_RLF.RLF:GetModule(moduleName, true)
		runner:assertEqual(module ~= nil, true, "BlizzModule registered: " .. moduleName)
	end
end

local function testFeatureEnabledState()
	for moduleName, featureKey in pairs(featureDbKeyMap) do
		local dbEnabled = G_RLF.ModuleSettings:Get(featureKey):IsNeeded()
		local module = G_RLF.RLF:GetModule(moduleName, true)
		if module then
			local moduleEnabled = module:IsEnabled()
			-- Some features have additional guards (e.g., expansion checks)
			-- so moduleEnabled can be false even when dbEnabled is true.
			-- But if dbEnabled is false, moduleEnabled must also be false.
			if not dbEnabled then
				runner:assertEqual(moduleEnabled, false, "Feature disabled in config is disabled: " .. moduleName)
			else
				runner:assertEqual(type(moduleEnabled), "boolean", "Feature enabled state is boolean: " .. moduleName)
			end
		end
	end
end

local function testDbStructure()
	runner:assertEqual(type(G_RLF.db), "table", "DB: G_RLF.db exists")
	runner:assertEqual(type(G_RLF.db.global), "table", "DB: G_RLF.db.global exists")

	-- Metadata
	runner:assertEqual(type(G_RLF.db.global.migrationVersion), "number", "DB: migrationVersion is number")
	runner:assertEqual(type(G_RLF.db.global.guid), "string", "DB: guid is string")
	runner:assertEqual(#G_RLF.db.global.guid > 0, true, "DB: guid is non-empty")

	-- Required top-level config tables (non-feature globals)
	local requiredGlobalKeys = {
		"misc",
		"lootHistory",
		"tooltips",
		"minimap",
		"blizzOverrides",
	}
	for _, key in ipairs(requiredGlobalKeys) do
		runner:assertEqual(type(G_RLF.db.global[key]), "table", "DB: global." .. key .. " exists")
	end

	-- Per-frame structure
	runner:assertEqual(type(G_RLF.db.global.frames), "table", "DB: global.frames exists")
	runner:assertEqual(type(G_RLF.db.global.frames[1]), "table", "DB: global.frames[1] exists")
	local frame1 = G_RLF.db.global.frames[1]
	runner:assertEqual(type(frame1.positioning), "table", "DB: frames[1].positioning exists")
	runner:assertEqual(type(frame1.sizing), "table", "DB: frames[1].sizing exists")
	runner:assertEqual(type(frame1.styling), "table", "DB: frames[1].styling exists")
	runner:assertEqual(type(frame1.animations), "table", "DB: frames[1].animations exists")
	runner:assertEqual(type(frame1.features), "table", "DB: frames[1].features exists")

	-- Each feature config has an enabled flag under frames[1]
	for moduleName, featureKey in pairs(featureDbKeyMap) do
		local featureConfig = G_RLF.DbAccessor:Feature(1, featureKey)
		runner:assertEqual(featureConfig ~= nil, true, "DB: frames[1].features." .. featureKey .. " exists")
		if featureConfig then
			runner:assertEqual(type(featureConfig.enabled), "boolean", "DB: " .. featureKey .. ".enabled is boolean")
			runner:assertEqual(
				type(featureConfig.backgroundOverride),
				"table",
				"DB: " .. featureKey .. ".backgroundOverride exists"
			)
			if type(featureConfig.backgroundOverride) == "table" then
				local override = featureConfig.backgroundOverride
				runner:assertEqual(
					type(override.enabled),
					"boolean",
					"DB: " .. featureKey .. ".backgroundOverride.enabled is boolean"
				)
				runner:assertEqual(
					type(override.gradientStart),
					"table",
					"DB: " .. featureKey .. ".backgroundOverride.gradientStart exists"
				)
				runner:assertEqual(
					type(override.gradientEnd),
					"table",
					"DB: " .. featureKey .. ".backgroundOverride.gradientEnd exists"
				)
				runner:assertEqual(
					type(override.textureColor),
					"table",
					"DB: " .. featureKey .. ".backgroundOverride.textureColor exists"
				)
			end
		end
	end
end

local function testMigrationIntegrity()
	-- All migration versions 1..N are registered
	local highestVersion = 0
	for version, migration in pairs(G_RLF.migrations) do
		if version > highestVersion then
			highestVersion = version
		end
	end
	runner:assertEqual(highestVersion > 0, true, "Migrations: at least one migration exists")

	for v = 1, highestVersion do
		runner:assertEqual(G_RLF.migrations[v] ~= nil, true, "Migrations: v" .. v .. " registered")
		runner:assertEqual(type(G_RLF.migrations[v].run), "function", "Migrations: v" .. v .. " has run()")
	end

	-- migrationVersion should equal the highest registered version
	runner:assertEqual(
		G_RLF.db.global.migrationVersion,
		highestVersion,
		"Migrations: DB version matches highest migration"
	)
end

local function testLootDisplayFrame()
	-- Main frame must exist
	local mainFrame = G_RLF.RLF_MainLootFrame
	runner:assertEqual(mainFrame ~= nil, true, "LootDisplay: MainLootFrame exists")
	if not mainFrame then
		return
	end

	runner:assertEqual(mainFrame.frameType, G_RLF.Frames.MAIN, "LootDisplay: MainLootFrame.frameType is MAIN")
	runner:assertEqual(type(mainFrame.rowHistory), "table", "LootDisplay: MainLootFrame.rowHistory is table")
	runner:assertEqual(type(mainFrame.rows), "table", "LootDisplay: MainLootFrame.rows is table")
	runner:assertEqual(type(mainFrame.keyRowMap), "table", "LootDisplay: MainLootFrame.keyRowMap is table")

	-- Validate all configured frames have a live widget
	local LootDisplay = G_RLF.RLF:GetModule(G_RLF.SupportModule.LootDisplay, true)
	if LootDisplay then
		for id in pairs(G_RLF.db.global.frames) do
			local frame = LootDisplay:GetFrame(id)
			runner:assertEqual(frame ~= nil, true, "LootDisplay: frame " .. id .. " has a live widget")
			if frame then
				runner:assertEqual(frame.frameType, id, "LootDisplay: frame " .. id .. " has correct frameType")
			end
		end
	end

	-- LootDisplay module should be enabled and registered for messages
	local lootDisplayModule = G_RLF.RLF:GetModule(G_RLF.SupportModule.LootDisplay, true)
	runner:assertEqual(lootDisplayModule ~= nil, true, "LootDisplay: module exists")
	if lootDisplayModule then
		runner:assertEqual(lootDisplayModule:IsEnabled(), true, "LootDisplay: module is enabled")
	end
end

local function testTestModeDataReadiness()
	-- TestMode itself should be accessible
	runner:assertEqual(type(TestMode.testItems), "table", "TestMode: testItems is table")
	runner:assertEqual(type(TestMode.testCurrencies), "table", "TestMode: testCurrencies is table")
	runner:assertEqual(type(TestMode.testFactions), "table", "TestMode: testFactions is table")

	-- At smoke test time (RunNextFrame after OnInitialize), items may still be loading.
	-- Validate structure of any items that ARE already cached.
	for i, item in ipairs(TestMode.testItems) do
		runner:assertEqual(item.itemName ~= nil, true, "TestMode: testItems[" .. i .. "].itemName")
		runner:assertEqual(item.itemLink ~= nil, true, "TestMode: testItems[" .. i .. "].itemLink")
		runner:assertEqual(type(item.itemQuality), "number", "TestMode: testItems[" .. i .. "].itemQuality")
		runner:assertEqual(item.itemTexture ~= nil, true, "TestMode: testItems[" .. i .. "].itemTexture")
	end

	for i, curr in ipairs(TestMode.testCurrencies) do
		runner:assertEqual(curr.link ~= nil, true, "TestMode: testCurrencies[" .. i .. "].link")
		runner:assertEqual(type(curr.info), "table", "TestMode: testCurrencies[" .. i .. "].info")
		runner:assertEqual(curr.info.currencyID ~= nil, true, "TestMode: testCurrencies[" .. i .. "].info.currencyID")
		runner:assertEqual(curr.info.iconFileID ~= nil, true, "TestMode: testCurrencies[" .. i .. "].info.iconFileID")
	end

	for i, factionName in ipairs(TestMode.testFactions) do
		runner:assertEqual(type(factionName), "string", "TestMode: testFactions[" .. i .. "] is string")
		runner:assertEqual(#factionName > 0, true, "TestMode: testFactions[" .. i .. "] is non-empty")
	end
end

local function testElementConstructors()
	-- Test element constructors that don't require async data.
	-- Each should return a table with valid LootElementBase fields.

	-- Experience (migrated: BuildPayload → fromPayload)
	local xpModule = G_RLF.RLF:GetModule(G_RLF.FeatureModule.Experience, true)
	if xpModule and xpModule:IsEnabled() then
		local payload = xpModule:BuildPayload(1000)
		runner:assertEqual(payload ~= nil, true, "Element: Experience payload created")
		if payload then
			runner:assertEqual(payload.type, "Experience", "Element: Experience payload.type")
			runner:assertEqual(payload.key, "EXPERIENCE", "Element: Experience payload.key")
			runner:assertEqual(payload.quantity, 1000, "Element: Experience payload.quantity")
			runner:assertEqual(type(payload.textFn), "function", "Element: Experience payload.textFn")
			runner:assertEqual(type(payload.itemCountFn), "function", "Element: Experience payload.itemCountFn")
			runner:assertEqual(type(payload.moduleRef), "table", "Element: Experience payload.moduleRef")

			local e = G_RLF.LootElementBase:fromPayload(payload)
			runner:assertEqual(e ~= nil, true, "Element: Experience element created")
			if e then
				runner:assertEqual(e.type, "Experience", "Element: Experience.type")
				runner:assertEqual(e.key, "EXPERIENCE", "Element: Experience.key")
				runner:assertEqual(e.quantity, 1000, "Element: Experience.quantity")
				runner:assertEqual(type(e.textFn), "function", "Element: Experience.textFn")
				runner:assertEqual(type(e.itemCountFn), "function", "Element: Experience.itemCountFn")
				runner:assertEqual(type(e.IsEnabled), "function", "Element: Experience.IsEnabled")
				runner:assertEqual(type(e.Show), "function", "Element: Experience.Show")
			end
		end
	end

	-- Money
	local moneyModule = G_RLF.RLF:GetModule(G_RLF.FeatureModule.Money, true)
	if moneyModule and moneyModule:IsEnabled() then
		local event = moneyModule:BuildEvent(12345)
		runner:assertEqual(event ~= nil, true, "BuildEvent: Money created")
		if event then
			runner:assertEqual(event.source, "PLAYER_MONEY", "Event: Money.source")
			runner:assertEqual(event.isPlayer, true, "Event: Money.isPlayer")
			runner:assertEqual(type(event.money.total), "number", "Event: Money.money.total")
			local e = G_RLF.PublicEventRows:BuildElement(event)
			local row = e.ForFrame(G_RLF.Frames.MAIN)
			runner:assertEqual(e.type, "Money", "Element: Money.type")
			runner:assertEqual(e.key, "MONEY_LOOT", "Element: Money.key")
			runner:assertEqual(e.quantity, 12345, "Element: Money.quantity")
			runner:assertEqual(type(row.textFn), "function", "Element: Money row textFn")
			runner:assertEqual(type(e.IsEnabled), "function", "Element: Money.IsEnabled")
			runner:assertEqual(type(e.Show), "function", "Element: Money.Show")
		end
	end

	-- Professions
	local profModule = G_RLF.RLF:GetModule(G_RLF.FeatureModule.Profession, true)
	if profModule and profModule:IsEnabled() then
		local payload = profModule:BuildPayload("TestCooking", "Cooking", G_RLF.DefaultIcons.PROFESSION, 5, 1)
		runner:assertEqual(payload ~= nil, true, "BuildPayload: Professions created")
		if payload then
			local e = G_RLF.LootElementBase:fromPayload(payload)
			runner:assertEqual(e.type, "Professions", "Element: Professions.type")
			runner:assertEqual(e.key, "PROF_TestCooking", "Element: Professions.key")
			runner:assertEqual(e.quantity, 1, "Element: Professions.quantity")
			runner:assertEqual(type(e.textFn), "function", "Element: Professions.textFn")
			runner:assertEqual(type(e.itemCountFn), "function", "Element: Professions.itemCountFn")
			runner:assertEqual(type(e.IsEnabled), "function", "Element: Professions.IsEnabled")
			runner:assertEqual(type(e.Show), "function", "Element: Professions.Show")
		end
	end

	-- TravelPoints (Retail only; no Traveler's Log on WoW Forever)
	if G_RLF:IsRetail() and not G_RLF:IsForever() then
		local tpModule = G_RLF.RLF:GetModule(G_RLF.FeatureModule.TravelPoints, true)
		if tpModule and tpModule:IsEnabled() then
			local payload = tpModule:BuildPayload(50)
			runner:assertEqual(payload ~= nil, true, "BuildPayload: TravelPoints created")
			if payload then
				local e = G_RLF.LootElementBase:fromPayload(payload)
				runner:assertEqual(e.type, "TravelPoints", "Element: TravelPoints.type")
				runner:assertEqual(e.key, "TRAVELPOINTS", "Element: TravelPoints.key")
				runner:assertEqual(e.quantity, 50, "Element: TravelPoints.quantity")
				runner:assertEqual(type(e.textFn), "function", "Element: TravelPoints.textFn")
				runner:assertEqual(type(e.IsEnabled), "function", "Element: TravelPoints.IsEnabled")
				runner:assertEqual(type(e.Show), "function", "Element: TravelPoints.Show")
			end
		end
	end

	-- ItemLoot — only if test data is already cached (public event → row element)
	local itemModule = G_RLF.RLF:GetModule(G_RLF.FeatureModule.ItemLoot, true)
	if itemModule and itemModule:IsEnabled() and #TestMode.testItems > 0 then
		local info = TestMode.testItems[1]
		local event = itemModule:BuildEvent(info, 1)
		runner:assertEqual(event.type, "ItemLoot", "BuildEvent: ItemLoot.type")
		runner:assertEqual(event.link, info.itemLink, "BuildEvent: ItemLoot.link")
		runner:assertEqual(event.quantity, 1, "BuildEvent: ItemLoot.quantity")
		runner:assertEqual(type(event.item), "table", "BuildEvent: ItemLoot.item")
		runner:assertEqual(type(event.filter), "table", "BuildEvent: ItemLoot.filter")
		local e = G_RLF.PublicEventRows:BuildElement(event)
		local row = e.ForFrame(G_RLF.Frames.MAIN)
		runner:assertEqual(row.isLink, true, "BuildElement: ItemLoot row isLink")
		runner:assertEqual(type(row.textFn), "function", "BuildElement: ItemLoot row textFn")
		runner:assertEqual(type(e.Show), "function", "BuildElement: ItemLoot.Show")
	end

	-- Currency — only if test data is already cached (public event → row element)
	if GetExpansionLevel() >= G_RLF.Expansion.WOTLK or G_RLF:IsForever() then
		local currModule = G_RLF.RLF:GetModule(G_RLF.FeatureModule.Currency, true)
		if currModule and currModule:IsEnabled() and #TestMode.testCurrencies > 0 then
			local testObj = TestMode.testCurrencies[1]
			local event = currModule:BuildEvent(testObj.link, testObj.info, 1, "CURRENCY_DISPLAY_UPDATE")
			runner:assertEqual(event ~= nil, true, "BuildEvent: Currency created")
			if event then
				runner:assertEqual(event.type, "Currency", "BuildEvent: Currency.type")
				runner:assertEqual(event.link, testObj.link, "BuildEvent: Currency.link")
				runner:assertEqual(event.quantity, 1, "BuildEvent: Currency.quantity")
				runner:assertEqual(type(event.currency), "table", "BuildEvent: Currency.currency")
				local e = G_RLF.PublicEventRows:BuildElement(event)
				local row = e.ForFrame(G_RLF.Frames.MAIN)
				runner:assertEqual(row.isLink, true, "BuildElement: Currency row isLink")
				runner:assertEqual(type(row.textFn), "function", "BuildElement: Currency row textFn")
				runner:assertEqual(type(e.Show), "function", "BuildElement: Currency.Show")
			end
		end
	end

	-- Reputation (migrated: BuildPayload → fromPayload)
	local repModule = G_RLF.RLF:GetModule(G_RLF.FeatureModule.Reputation, true)
	if repModule and repModule:IsEnabled() then
		---@type UnifiedFactionData
		local testFactionData = {
			factionId = 99999,
			name = "Test Faction",
			delta = 250,
			icon = 132882,
			rank = "Honored",
			color = nil,
			quality = nil,
			contextInfo = "Test context",
		}
		local payload = repModule:BuildPayload(testFactionData)
		runner:assertEqual(payload ~= nil, true, "Element: Reputation payload created")
		if payload then
			runner:assertEqual(payload.type, "Reputation", "Element: Reputation payload.type")
			runner:assertEqual(payload.key, "REP_99999", "Element: Reputation payload.key")
			runner:assertEqual(payload.quantity, 250, "Element: Reputation payload.quantity")
			runner:assertEqual(type(payload.textFn), "function", "Element: Reputation payload.textFn")
			runner:assertEqual(type(payload.itemCountFn), "function", "Element: Reputation payload.itemCountFn")
			runner:assertEqual(type(payload.secondaryTextFn), "function", "Element: Reputation payload.secondaryTextFn")
			runner:assertEqual(type(payload.moduleRef), "table", "Element: Reputation payload.moduleRef")

			local e = G_RLF.LootElementBase:fromPayload(payload)
			runner:assertEqual(e ~= nil, true, "Element: Reputation element created")
			if e then
				runner:assertEqual(e.type, "Reputation", "Element: Reputation.type")
				runner:assertEqual(e.key, "REP_99999", "Element: Reputation.key")
				runner:assertEqual(e.quantity, 250, "Element: Reputation.quantity")
				runner:assertEqual(type(e.textFn), "function", "Element: Reputation.textFn")
				runner:assertEqual(type(e.itemCountFn), "function", "Element: Reputation.itemCountFn")
				runner:assertEqual(type(e.IsEnabled), "function", "Element: Reputation.IsEnabled")
				runner:assertEqual(type(e.Show), "function", "Element: Reputation.Show")
			end
		end
	end
end

local function testLocale()
	runner:assertEqual(G_RLF.L ~= nil, true, "Locale: G_RLF.L exists")
	if not G_RLF.L then
		return
	end

	-- Spot-check critical locale keys used across config and features
	local criticalKeys = {
		"Party Loot Config",
		"Loot History",
		"Blizzard UI",
		"Item Count Text",
		"Pending Items",
		"Enable Currency in Feed",
		"Enable Money in Feed",
		"Enable Item Loot in Feed",
		"Enable Party Loot in Feed",
		"Show Money Total",
		"Highlight Color",
		"Attributions",
		"BagBankCountsLegend",
	}
	for _, key in ipairs(criticalKeys) do
		runner:assertEqual(G_RLF.L[key] ~= nil, true, "Locale: key '" .. key .. "' exists")
	end
end

--- Client-dependent pieces the newer features lean on, so logging in on any flavor
--- says which of them that client has: quest-start detection, bag/bank count icons,
--- highlight glow tinting and item type names.
local function testClientDependentFeatures()
	local itemLootApi = G_RLF.WoWAPI.ItemLoot

	-- Quest-starting items: needs the localized tooltip line and a way to read tooltips.
	runner:assertEqual(
		type(_G["ITEM_STARTS_QUEST"]) == "string" and _G["ITEM_STARTS_QUEST"] ~= "",
		true,
		"QuestStart: ITEM_STARTS_QUEST global string"
	)
	runner:assertEqual(
		(C_TooltipInfo ~= nil and type(C_TooltipInfo.GetHyperlink) == "function") or type(CreateFrame) == "function",
		true,
		"QuestStart: a tooltip reader (C_TooltipInfo or a scan tooltip)"
	)
	runner:assertEqual(type(itemLootApi.ItemStartsQuest), "function", "QuestStart: adapter ItemLoot.ItemStartsQuest")
	local ok, startsQuest = pcall(itemLootApi.ItemStartsQuest, "item:6948") -- Hearthstone, control
	runner:assertEqual(ok, true, "QuestStart: adapter runs without error", ok and nil or startsQuest)
	runner:assertEqual(
		startsQuest == nil or type(startsQuest) == "boolean",
		true,
		"QuestStart: returns a boolean or nil"
	)

	-- Unusable equipment types: the red right-hand tooltip column, read from C_TooltipInfo
	-- or a scan tooltip depending on the client. Item 25 is a level 1 sword.
	runner:assertEqual(
		type(itemLootApi.ItemTypeUnusable),
		"function",
		"TypeUnusable: adapter ItemLoot.ItemTypeUnusable"
	)
	local okType, unusableType = pcall(itemLootApi.ItemTypeUnusable, "item:25")
	runner:assertEqual(okType, true, "TypeUnusable: adapter runs without error", okType and nil or unusableType)
	runner:assertEqual(
		unusableType == nil or type(unusableType) == "boolean",
		true,
		"TypeUnusable: returns a boolean, or nil while the item has not loaded"
	)

	-- Bag and bank counts: our icons plus the warband atlas on clients that have it.
	runner:assertEqual(type(itemLootApi.HasAtlas), "function", "BagBank: adapter ItemLoot.HasAtlas")
	runner:assertEqual(type(itemLootApi.CreateAtlasMarkup), "function", "BagBank: adapter ItemLoot.CreateAtlasMarkup")
	runner:assertEqual(type(itemLootApi.GetItemCount), "function", "BagBank: adapter ItemLoot.GetItemCount")
	local hasWarbandAtlas = itemLootApi.HasAtlas("warbands-icon")
	runner:assertEqual(type(hasWarbandAtlas), "boolean", "BagBank: HasAtlas returns a boolean")
	note("Client has the warband atlas: " .. tostring(hasWarbandAtlas))
	runner:assertEqual(
		G_RLF.ItemLootRenderer ~= nil and type(G_RLF.ItemLootRenderer.FormatBagBankCounts) == "function",
		true,
		"BagBank: ItemLootRenderer.FormatBagBankCounts"
	)

	-- Highlight glow tinting: the row desaturates the glow texture and tints it.
	local probe = UIParent:CreateTexture()
	runner:assertEqual(type(probe.SetDesaturated), "function", "Highlight: Texture:SetDesaturated")
	runner:assertEqual(type(probe.SetVertexColor), "function", "Highlight: Texture:SetVertexColor")
	local tinted = pcall(function()
		probe:SetDesaturated(true)
		probe:SetVertexColor(0.64, 0.21, 0.93)
	end)
	runner:assertEqual(tinted, true, "Highlight: desaturate and tint a texture")
	runner:assertEqual(type(G_RLF.DefaultItemHighlightColors), "function", "Highlight: DefaultItemHighlightColors")
	local frames = G_RLF.db.global.frames
	local mainItemCfg = frames and frames[G_RLF.Frames.MAIN] and frames[G_RLF.Frames.MAIN].features.itemLoot
	if mainItemCfg then
		for key in pairs(G_RLF.DefaultItemHighlightColors()) do
			local color = mainItemCfg.itemHighlightColors and mainItemCfg.itemHighlightColors[key]
			runner:assertEqual(
				type(color) == "table" and #color >= 3,
				true,
				"Highlight: itemHighlightColors." .. key .. " in the main frame's DB"
			)
		end
	end

	runner:assertEqual(type(G_RLF.DefaultItemHighlightStyles), "function", "Highlight: DefaultItemHighlightStyles")
	if mainItemCfg then
		for key in pairs(G_RLF.DefaultItemHighlightStyles()) do
			local style = mainItemCfg.itemHighlightStyles and mainItemCfg.itemHighlightStyles[key]
			runner:assertEqual(
				type(style) == "string" and style ~= "",
				true,
				"Highlight: itemHighlightStyles." .. key .. " in the main frame's DB"
			)
		end
	end

	-- Summaries: the module is registered, its settings are in the DB, and the real bag APIs it
	-- reads work on this client.
	local summaries = G_RLF.RLF:GetModule(G_RLF.FeatureModule.Summaries, true)
	runner:assertEqual(summaries ~= nil, true, "Summaries: module registered")
	if summaries then
		local summariesCfg = mainItemCfg and frames[G_RLF.Frames.MAIN].features.summaries or nil
		runner:assertEqual(type(summariesCfg), "table", "Summaries: settings in the main frame's DB")
		runner:runTestSafely(function()
			local free, total = summaries:ScanBagSpace()
			assert(type(free) == "number" and type(total) == "number", "ScanBagSpace did not return numbers")
			assert(total > 0, "no general bag slots found")
			assert(free >= 0 and free <= total, "free slots out of range: " .. free .. "/" .. total)
		end, "Summaries: ScanBagSpace on the real bags")
		runner:runTestSafely(function()
			local count, copper = summaries:ScanJunk()
			assert(type(count) == "number" and type(copper) == "number", "ScanJunk did not return numbers")
			assert(count >= 0 and copper >= 0, "junk totals out of range")
		end, "Summaries: ScanJunk on the real bags")
		-- The Vendor addon, when this client has it: ask it about the real bags.
		local summariesApi = summaries.summariesApi
		local vendorThere = summariesApi.IsVendorAvailable()
		runner:assertEqual(type(vendorThere), "boolean", "Summaries: IsVendorAvailable returns a boolean")
		note("Vendor addon available: " .. tostring(vendorThere))
		if vendorThere then
			runner:runTestSafely(function()
				local sawAction = false
				for slot = 1, (summariesApi.GetContainerNumSlots(0) or 0) do
					local action = summariesApi.VendorEvaluateItem(0, slot)
					assert(
						action == nil or action == 0 or action == 1 or action == 2,
						"unexpected action " .. tostring(action)
					)
					sawAction = sawAction or action ~= nil
				end
				local slots, copper = summaries:ScanVendorItems()
				assert(type(slots) == "number" and type(copper) == "number", "ScanVendorItems did not return numbers")
				assert(slots >= 0 and copper >= 0, "vendor totals out of range")
				note(
					string.format(
						"Vendor would sell %d slots worth %d copper (answered in bag 0: %s)",
						slots,
						copper,
						tostring(sawAction)
					)
				)
			end, "Summaries: Vendor addon evaluates the real bags")
		end
	end

	local mainStyling = frames and frames[G_RLF.Frames.MAIN] and frames[G_RLF.Frames.MAIN].styling
	if mainStyling then
		runner:assertEqual(
			type(mainStyling.secondaryRowTextInline),
			"boolean",
			"SecondaryText: styling.secondaryRowTextInline in the main frame's DB"
		)
	end
	runner:assertEqual(type(G_RLF.FeatureKeyForType), "table", "KeepRows: FeatureKeyForType")
	for _, key in ipairs({ "currency", "experience", "reputation", "money", "profession" }) do
		local featureCfg = frames and frames[G_RLF.Frames.MAIN] and frames[G_RLF.Frames.MAIN].features[key]
		if featureCfg then
			runner:assertEqual(
				type(featureCfg.keepUntilDismissed),
				"boolean",
				"KeepRows: " .. key .. ".keepUntilDismissed in the main frame's DB"
			)
		end
	end
	local logging = G_RLF.db and G_RLF.db.global and G_RLF.db.global.logging
	runner:assertEqual(type(logging), "table", "Logging: db.global.logging exists")
	if logging then
		runner:assertEqual(type(logging.maxEntries), "number", "Logging: maxEntries is a number")
		runner:assertEqual(type(logging.hiddenCategories), "table", "Logging: hiddenCategories is a table")
	end
	runner:assertEqual(type(G_RLF.IsLogCategoryHidden), "function", "Logging: IsLogCategoryHidden")
	runner:assertEqual(type(G_RLF.GetLogMaxEntries), "function", "Logging: GetLogMaxEntries")
	runner:assertEqual(type(G_RLF.HighlightIndicatorAtlases), "table", "Highlight: HighlightIndicatorAtlases")
	for key in pairs(G_RLF.DefaultItemHighlightColors()) do
		local atlas = G_RLF.HighlightIndicatorAtlases[key]
		runner:assertEqual(type(atlas) == "string", true, "Highlight: indicator atlas for " .. key)
		if type(atlas) == "string" and C_Texture and C_Texture.GetAtlasInfo then
			-- Only a client that can answer is asked; Classic Era cannot.
			runner:assertEqual(
				C_Texture.GetAtlasInfo(atlas) ~= nil,
				true,
				"Highlight: indicator atlas exists: " .. atlas
			)
		end
		if mainItemCfg then
			local corner = mainItemCfg.itemHighlightCorners and mainItemCfg.itemHighlightCorners[key]
			runner:assertEqual(type(corner) == "string", true, "Highlight: itemHighlightCorners." .. key)
		end
	end

	for _, icon in ipairs(G_RLF.HighlightIconChoices) do
		if C_Texture and C_Texture.GetAtlasInfo then
			runner:assertEqual(
				C_Texture.GetAtlasInfo(icon.atlas) ~= nil,
				true,
				"Highlight: icon choice atlas exists: " .. icon.atlas
			)
		end
	end
	if mainItemCfg then
		runner:assertEqual(type(mainItemCfg.itemHighlightIcons) == "table", true, "Highlight: itemHighlightIcons")
	end

	-- The options' quality slider is an AceGUI widget; create one the way AceConfig does.
	local AceGUI = LibStub("AceGUI-3.0", true)
	if AceGUI then
		local slider = AceGUI:Create("RLF_QualitySlider")
		runner:assertEqual(slider ~= nil, true, "QualitySlider: widget is registered")
		if slider then
			runner:runTestSafely(function()
				slider:SetLabel("test")
				slider:SetSliderValues(0, 5, 1)
				slider:SetValue(4)
				assert(slider:GetValue() == 4, "value not kept")
				assert(slider.count == 6, "expected 6 blocks, got " .. tostring(slider.count))
			end, "QualitySlider: range, value and blocks")
			AceGUI:Release(slider)
		end
	end

	-- Item type names for the duration overrides.
	for _, classID in ipairs({ 0, 2, 4 }) do
		runner:assertEqual(
			type(itemLootApi.GetItemClassName(classID)),
			"string",
			"ItemClass: name for item class " .. classID
		)
	end

	-- About page attributions.
	local about = G_RLF.options and G_RLF.options.args.about
	runner:assertEqual(
		about ~= nil and about.args.attributions ~= nil and about.args.attributionsHeader ~= nil,
		true,
		"About: attributions entries"
	)
end

--- Feature module → primary event handler map
--- Each entry is { moduleName, expectedEventHandler }
--- Built on demand rather than at file load so loading this file calls no WoW APIs.
local function getFeatureEventHandlers()
	local featureEventHandlers = {
		{ G_RLF.FeatureModule.ItemLoot, "CHAT_MSG_LOOT" },
		{ G_RLF.FeatureModule.Money, "PLAYER_MONEY" },
		{ G_RLF.FeatureModule.Experience, "PLAYER_XP_UPDATE" },
		{ G_RLF.FeatureModule.Profession, "CHAT_MSG_SKILL" },
		{ G_RLF.FeatureModule.PartyLoot, "CHAT_MSG_LOOT" },
	}
	if G_RLF:IsRetail() then
		table.insert(featureEventHandlers, { G_RLF.FeatureModule.Transmog, "TRANSMOG_COLLECTION_SOURCE_ADDED" })
		if not G_RLF:IsForever() then
			table.insert(featureEventHandlers, { G_RLF.FeatureModule.TravelPoints, "PERKS_ACTIVITY_COMPLETED" })
		end
	end
	return featureEventHandlers
end

local function testEventHandlers()
	for _, entry in ipairs(getFeatureEventHandlers()) do
		local moduleName, handlerName = entry[1], entry[2]
		local module = G_RLF.RLF:GetModule(moduleName, true)
		if module and module:IsEnabled() then
			runner:assertEqual(
				type(module[handlerName]),
				"function",
				"EventHandler: " .. moduleName .. "." .. handlerName
			)
		end
	end

	-- Reputation has expansion-dependent handlers
	local repModule = G_RLF.RLF:GetModule(G_RLF.FeatureModule.Reputation, true)
	if repModule and repModule:IsEnabled() then
		if
			not G_RLF:IsRetail()
			or not C_EventUtils.IsEventValid
			or not C_EventUtils.IsEventValid("FACTION_STANDING_CHANGED")
		then
			runner:assertEqual(
				type(repModule["CHAT_MSG_COMBAT_FACTION_CHANGE"]),
				"function",
				"EventHandler: Reputation.CHAT_MSG_COMBAT_FACTION_CHANGE"
			)
		end
	end

	-- Currency has expansion-dependent events
	if GetExpansionLevel() >= G_RLF.Expansion.WOTLK or G_RLF:IsForever() then
		local currModule = G_RLF.RLF:GetModule(G_RLF.FeatureModule.Currency, true)
		if currModule and currModule:IsEnabled() then
			runner:assertEqual(
				type(currModule["CURRENCY_DISPLAY_UPDATE"]),
				"function",
				"EventHandler: Currency.CURRENCY_DISPLAY_UPDATE"
			)
		end
	end
end

--- The checks that need real items. Items are not cached at login, so ask for all of them,
--- wait for them to load, then assert; this runs after the main smoke test and records its own result.
local itemRunner = LibStub("LibGameTest-1.0"):NewRunner(
	"Smoke Test: Items",
	TestMode:RunnerOptions({
		printHeader = function(msg)
			G_RLF:Print(msg)
		end,
		printLine = print,
		raiseError = error,
	})
)

local function itemControlNote(text)
	TestMode:LogDiagnostic("Smoke Test: Items", text)
end

local function runItemControlChecks(questStartItemId, typeControlIds)
	local itemLootApi = G_RLF.WoWAPI.ItemLoot
	itemRunner:reset()

	-- A head that begins a quest.
	local startsQuest = itemLootApi.ItemStartsQuest("item:" .. questStartItemId)
	if startsQuest == nil then
		itemControlNote("Quest-start control item " .. questStartItemId .. " did not load in time")
	else
		itemRunner:assertEqual(startsQuest, true, "QuestStart: item " .. questStartItemId .. " begins a quest")
		if startsQuest ~= true then
			local lines = itemLootApi.GetItemTooltipLines("item:" .. questStartItemId)
			itemControlNote(
				"Quest-start control: looking for "
					.. tostring(_G["ITEM_STARTS_QUEST"])
					.. "; tooltip lines: "
					.. (lines and table.concat(lines, " | ") or "unavailable")
			)
		end
	end
	local hearthstone = itemLootApi.ItemStartsQuest("item:6948")
	if hearthstone ~= nil then
		itemRunner:assertEqual(hearthstone, false, "QuestStart: Hearthstone does not start a quest")
	end

	-- No class can use every one of these starter weapons (a warrior lacks none of the weapon
	-- types, so a relic is included), so at least one reads unusable.
	local loaded, unusable = 0, 0
	for _, controlId in ipairs(typeControlIds) do
		local flagged = itemLootApi.ItemTypeUnusable("item:" .. controlId)
		if flagged ~= nil then
			loaded = loaded + 1
			if flagged then
				unusable = unusable + 1
			end
		end
	end
	if loaded == #typeControlIds then
		itemRunner:assertEqual(unusable > 0, true, "TypeUnusable: at least one control item is unusable for this class")
	end
	itemControlNote(
		string.format("TypeUnusable controls: %d of %d loaded, %d unusable", loaded, #typeControlIds, unusable)
	)

	-- Everything the character is wearing is usable by them, so none of it may be flagged
	-- unusable (a false positive).
	local equippedChecked, equippedFlagged, equippedPending = 0, 0, 0
	for slot = 1, 19 do
		local equippedLink = itemLootApi.GetInventoryItemLink("player", slot)
		if equippedLink then
			local flagged = itemLootApi.ItemTypeUnusable(equippedLink)
			if flagged == nil then
				equippedPending = equippedPending + 1
			else
				equippedChecked = equippedChecked + 1
				if flagged then
					equippedFlagged = equippedFlagged + 1
				end
				itemRunner:assertEqual(
					flagged,
					false,
					"TypeUnusable: equipped slot " .. slot .. " is not flagged unusable"
				)
			end
		end
	end
	local _, _, _, interfaceVersion = GetBuildInfo()
	itemControlNote(
		string.format(
			"TypeUnusable summary: interface %s, %s, equipped %d checked/%d flagged/%d loading",
			tostring(interfaceVersion),
			(C_TooltipInfo and C_TooltipInfo.GetHyperlink) and "C_TooltipInfo" or "scan tooltip",
			equippedChecked,
			equippedFlagged,
			equippedPending
		)
	)

	itemRunner:displayResults()
end

--- Request the control items, wait until they have all loaded (or a timeout), then check.
local function startItemControlChecks()
	local questStartItemId
	if G_RLF:IsRetail() and not G_RLF:IsForever() then
		questStartItemId = UnitFactionGroup("player") == "Alliance" and 49644 or 49643
	else
		questStartItemId = UnitFactionGroup("player") == "Alliance" and 18423 or 18422
	end
	local typeControlIds = { 25, 35, 36, 37, 2092, 23201 }

	-- The control items, the Hearthstone and everything the character wears.
	local items = { questStartItemId, 6948 }
	for _, id in ipairs(typeControlIds) do
		table.insert(items, id)
	end
	for slot = 1, 19 do
		local equippedLink = G_RLF.WoWAPI.ItemLoot.GetInventoryItemLink("player", slot)
		if equippedLink then
			table.insert(items, equippedLink)
		end
	end

	TestMode:BeginTestRun("Smoke Test: Items")
	-- Items the realm does not have never load, so the wait is bounded; a tooltip can lag
	-- a moment behind the item data, so it settles for a second after the last one.
	LibStub("LibGameTest-1.0"):WhenItemsLoaded(items, function()
		runItemControlChecks(questStartItemId, typeControlIds)
	end, { timeout = 10, settle = 1 })
end

function TestMode:SmokeTest()
	runner:reset()
	TestMode:BeginTestRun("Smoke Test")

	runner:section("WoW Globals")
	testWoWGlobals()

	runner:section("Module Registration")
	testModuleRegistration()

	runner:section("Feature Enabled State")
	testFeatureEnabledState()

	runner:section("DB Structure")
	testDbStructure()

	runner:section("Migration Integrity")
	testMigrationIntegrity()

	runner:section("LootDisplay Frame")
	testLootDisplayFrame()

	runner:section("TestMode Data")
	testTestModeDataReadiness()

	runner:section("Element Constructors")
	testElementConstructors()

	runner:section("Locale")
	testLocale()

	runner:section("Event Handlers")
	testEventHandlers()

	runner:section("Client-Dependent Features")
	testClientDependentFeatures()
	startItemControlChecks()

	runner:displayResults()
end

-- trunk-ignore-end(no-invalid-prints/invalid-print)
--@end-alpha@
