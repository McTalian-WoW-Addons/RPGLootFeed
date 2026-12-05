---@type string, table
local addonName, ns = ...

---@class G_RLF
local G_RLF = ns

--@alpha@
-- trunk-ignore-begin(no-invalid-prints/invalid-print)
---@type RLF_TestMode
local TestMode = G_RLF.RLF:GetModule(G_RLF.SupportModule.TestMode) --[[@as RLF_TestMode]]

--- One command that checks a build on a client without anyone playing: /rlf verify.
---
--- It runs the existing suites and probes in order, then new checks that drive this release's
--- features with made-up input (a looted item, a full bag, a quest-starting item) and assert on what
--- the rows actually did: which textures are shown, in which corner, with what text. Everything is
--- saved to the "Verify" suite, and the run ends with a /reload so the file is written. Nothing here
--- can hear a sound or judge how a row looks; it checks that the row has the right parts, in the
--- right places, which is what differs from one client to another.

local SUITE = "Verify"
local MAIN = G_RLF.Frames.MAIN

local runner = LibStub("LibGameTest-1.0"):NewRunner(
	SUITE,
	TestMode:RunnerOptions({
		printHeader = function(msg)
			G_RLF:Print(msg)
		end,
		printLine = print,
		-- A failed check must not stop the run; the failures are in the saved results.
		raiseError = function() end,
	})
)

local function note(text)
	TestMode:LogDiagnostic(SUITE, text)
end

local function check(actual, expected, name)
	runner:assertEqual(actual, expected, name)
end

--- Atlas names are case-insensitive to the client, and GetAtlas returns the name as the client
--- stores it, so compare them lowercased.
local function checkAtlas(actual, expected, name)
	runner:assertEqual(type(actual) == "string" and actual:lower() or actual, expected:lower(), name)
end

local function isTrue(value, name)
	runner:assertEqual(value and true or false, true, name)
end

local function mainFrame()
	return G_RLF.LootDisplay:GetFrame(MAIN)
end

local function features()
	return G_RLF.db.global.frames[MAIN].features
end

local function styling()
	return G_RLF.db.global.frames[MAIN].styling
end

-- ── Putting settings back ────────────────────────────────────────────────────

--- Changes to settings that are always undone, in reverse order, even when a check errors.
---@return table
local function newUndo()
	local actions = {}
	local undo = {}

	--- Set target[key], remembering how to restore it. A key the saved settings did not hold goes
	--- back to nil, which lets the default show through again.
	function undo.set(target, key, value)
		local previous = rawget(target, key)
		target[key] = value
		table.insert(actions, function()
			target[key] = previous
		end)
	end

	function undo.add(fn)
		table.insert(actions, fn)
	end

	function undo.run()
		for i = #actions, 1, -1 do
			pcall(actions[i])
		end
		actions = {}
	end

	return undo
end

-- ── Items and timing ─────────────────────────────────────────────────────────

--- Item info for an item, once the client has it.
local function withItem(itemId, callback)
	Item:CreateFromItemID(itemId):ContinueOnItemLoad(function()
		local info = G_RLF.ItemInfo:new(itemId, G_RLF.WoWAPI.ItemLoot.GetItemInfo("item:" .. itemId))
		callback(info)
	end)
end

--- The item that begins a quest, which differs by flavor and faction (as in the smoke test).
local function questStarterItemId()
	local alliance = UnitFactionGroup("player") == "Alliance"
	if G_RLF:IsRetail() and not G_RLF:IsForever() then
		return alliance and 49644 or 49643
	end
	return alliance and 18423 or 18422
end

--- Run one scenario: set things up, wait for the rows to settle, check, put everything back.
--- `verify` may return { delay, verify } for a second look after more time.
---@param name string
---@param delay number Seconds to wait before verifying
---@param setup fun(undo: table, ctx: table)
---@param verify fun(ctx: table): table?
---@param done fun()
local function runScenario(name, delay, setup, verify, done)
	local undo = newUndo()
	local ctx = {}
	local ok, err = pcall(setup, undo, ctx)
	if not ok then
		check(false, true, name .. ": setup failed: " .. tostring(err))
		undo.run()
		done()
		return
	end
	local function finish()
		undo.run()
		G_RLF.LootDisplay:HideLoot()
		done()
	end
	C_Timer.After(delay, function()
		local vok, result = pcall(verify, ctx)
		if not vok then
			check(false, true, name .. ": " .. tostring(result))
			finish()
			return
		end
		if type(result) == "table" then
			C_Timer.After(result.delay, function()
				local fok, ferr = pcall(result.verify, ctx)
				if not fok then
					check(false, true, name .. " (later): " .. tostring(ferr))
				end
				finish()
			end)
			return
		end
		finish()
	end)
end

-- ── The scenarios ────────────────────────────────────────────────────────────

--- Every options page renders. Opening a page builds its widgets, so a broken option or a custom
--- widget the client cannot create shows up here as an error.
local function verifyOptionsRender(done)
	local acd = G_RLF.acd
	local pages = {}
	local function collect(group, path)
		for key, child in pairs(group.args or {}) do
			if type(child) == "table" and child.type == "group" and not child.inline then
				local childPath = { unpack(path) }
				table.insert(childPath, key)
				table.insert(pages, childPath)
				if #childPath < 4 then
					collect(child, childPath)
				end
			end
		end
	end
	collect(G_RLF.options, {})
	isTrue(#pages > 5, "Options: found " .. #pages .. " pages to open")

	acd:Open(addonName)
	local failures = 0
	for index, path in ipairs(pages) do
		if index > 150 then
			break
		end
		local ok, err = pcall(acd.SelectGroup, acd, addonName, unpack(path))
		if not ok then
			failures = failures + 1
			note("Options page " .. table.concat(path, " > ") .. " failed: " .. tostring(err))
		end
	end
	check(failures, 0, "Options: every page opens without an error")
	acd:Close(addonName)
	C_Timer.After(0.5, done)
end

local HIGHLIGHT_ROWS = {
	{ style = "glow", reason = "mounts" },
	{ style = "iconBorder", reason = "legendary" },
	{ style = "rowTint", reason = "betterThanEquipped" },
	{ style = "none", reason = "transmog" },
	{ style = "indicator", reason = "mounts", corner = "TOPRIGHT" },
	{ style = "indicator", reason = "legendary", corner = "BOTTOMRIGHT" },
	{ style = "indicator", reason = "betterThanEquipped", corner = "BOTTOMLEFT" },
	{ style = "indicator", reason = "hasTertiaryOrSocket", corner = "TOPRIGHT" },
	{ style = "indicator", reason = "quest", corner = "BOTTOMRIGHT" },
	{ style = "indicator", reason = "questStarter", corner = "BOTTOMLEFT" },
}

--- Highlight styles and corner indicators: each row shows the part its style calls for.
local function verifyHighlightRows(done)
	runScenario("Highlights", 3, function(_, ctx)
		ctx.keys = {}
		withItem(25, function(info)
			ctx.loaded = info ~= nil
			if not info then
				return
			end
			local colors = features().itemLoot.itemHighlightColors
			for index, spec in ipairs(HIGHLIGHT_ROWS) do
				ctx.keys[index] = "VERIFY_HIGHLIGHT_" .. index
				local element = TestMode:ItemElement(info, 1, ctx.keys[index])
				TestMode:OverrideRows(element, {
					highlight = true,
					highlightStyle = spec.style,
					highlightColor = colors[spec.reason],
					highlightIndicator = spec.style == "indicator" and {
						atlas = G_RLF.HighlightIndicatorAtlases[spec.reason],
						corner = spec.corner,
					} or nil,
				})
				element:Show(info.itemName, info.itemQuality)
			end
		end)
	end, function(ctx)
		isTrue(ctx.loaded, "Highlights: the test item loaded")
		for index, spec in ipairs(HIGHLIGHT_ROWS) do
			local label = ("Highlight %d (%s, %s)"):format(index, spec.style, spec.reason)
			local row = ctx.keys[index] and mainFrame():GetRow(ctx.keys[index])
			isTrue(row, label .. ": the row is on screen")
			if row then
				if spec.style == "glow" then
					isTrue(row.glowTexture and row.glowTexture:IsShown(), label .. ": the glow is shown")
				elseif spec.style == "iconBorder" then
					isTrue(
						row.highlightIconFrame and row.highlightIconFrame:IsShown(),
						label .. ": the icon border is shown"
					)
				elseif spec.style == "rowTint" then
					isTrue(row.highlightRowTint and row.highlightRowTint:IsShown(), label .. ": the row tint is shown")
				elseif spec.style == "none" then
					check(row.glowTexture and row.glowTexture:IsShown() or false, false, label .. ": no glow")
					check(
						row.highlightIndicatorIcon and row.highlightIndicatorIcon:IsShown() or false,
						false,
						label .. ": no indicator"
					)
				elseif spec.style == "indicator" then
					local icon = row.highlightIndicatorIcon
					isTrue(icon and icon:IsShown(), label .. ": the indicator is shown")
					if icon then
						checkAtlas(
							icon:GetAtlas(),
							G_RLF.HighlightIndicatorAtlases[spec.reason],
							label .. ": the indicator's atlas"
						)
						local _, relativeTo, relativePoint = row.highlightIndicatorBackdrop:GetPoint(1)
						check(relativePoint, spec.corner, label .. ": the indicator's corner")
						check(relativeTo, row.Icon, label .. ": anchored to the icon")
					end
				end
			end
		end
	end, done)
end

--- The junk coin on a poor quality item's icon, and the call that adds it to a Vendor item's row.
local function verifyJunkCoin(done)
	runScenario("Junk coin", 2.5, function(undo, ctx)
		undo.set(features().itemLoot, "junkIndicator", { enabled = true, corner = "TOPRIGHT" })
		ctx.key = "VERIFY_JUNK_COIN"
		withItem(36, function(info)
			ctx.loaded = info ~= nil
			if not info then
				return
			end
			info.itemQuality = G_RLF.ItemQualEnum.Poor
			local element = TestMode:ItemElement(info, 1, ctx.key)
			ctx.hasIndicator = element.ForFrame(MAIN).junkIndicator ~= nil
			element:Show(info.itemName, info.itemQuality)
		end)
	end, function(ctx)
		isTrue(ctx.loaded, "Junk coin: the test item loaded")
		isTrue(ctx.hasIndicator, "Junk coin: a poor quality item's row asks for the coin")
		local row = mainFrame():GetRow(ctx.key)
		isTrue(row, "Junk coin: the row is on screen")
		if row then
			local icon = row.junkIndicatorIcon
			isTrue(icon and icon:IsShown(), "Junk coin: the coin is shown")
			if icon then
				checkAtlas(icon:GetAtlas(), G_RLF.JUNK_COIN_ATLAS, "Junk coin: the atlas")
				local point, relativeTo = icon:GetPoint(1)
				check(point, "TOPRIGHT", "Junk coin: the corner")
				check(relativeTo, row.Icon, "Junk coin: anchored to the icon")
			end
			-- What Summaries does for a Vendor item: add the coin to a row that already exists.
			local summaries = G_RLF.RLF:GetModule(G_RLF.FeatureModule.Summaries)
			local ok, err = pcall(summaries.MarkVendorRow, summaries, ctx.key)
			isTrue(ok, "Junk coin: marking a Vendor item's row does not error: " .. tostring(err))
		end
	end, done)
end

--- Quest items and items that start a quest are separate highlights, by their own settings.
local function verifyQuestHighlights(done)
	local itemId = questStarterItemId()
	withItem(itemId, function(info)
		local ok, err = pcall(function()
			isTrue(info ~= nil, "Quest highlights: the quest-starting item " .. itemId .. " loaded")
			if not info then
				return
			end
			local undo = newUndo()
			local highlights = features().itemLoot.itemHighlights
			local colors = features().itemLoot.itemHighlightColors
			local function highlightColor()
				local element = TestMode:ItemElement(info, 1).ForFrame(MAIN)
				return element.highlight, element.highlightColor
			end
			-- Only the other reasons that could win are switched off, so the item's own reason shows.
			for _, reason in ipairs({ "mounts", "legendary", "betterThanEquipped" }) do
				undo.set(highlights, reason, false)
			end
			local started = pcall(function()
				undo.set(highlights, "quest", true)
				undo.set(highlights, "questStarter", true)
				isTrue(info:StartsQuest(), "Quest highlights: the item starts a quest")
				local on, color = highlightColor()
				isTrue(on, "Quest highlights: both on, the item is highlighted")
				check(
					color and color[1],
					colors.questStarter[1],
					"Quest highlights: a quest starter uses the starter color"
				)
				check(color and color[3], colors.questStarter[3], "Quest highlights: (blue channel)")

				undo.set(highlights, "questStarter", false)
				if info:IsQuestClassItem() then
					local on2, color2 = highlightColor()
					isTrue(on2, "Quest highlights: starter off, the quest item setting still highlights it")
					check(color2 and color2[1], colors.quest[1], "Quest highlights: and uses the quest item color")
				end

				undo.set(highlights, "quest", false)
				local on3 = highlightColor()
				check(on3 or false, false, "Quest highlights: both off, no highlight")
			end)
			undo.run()
			isTrue(started, "Quest highlights: the checks ran without an error")
		end)
		if not ok then
			check(false, true, "Quest highlights: " .. tostring(err))
		end
		done()
	end)
end

--- Summary rows: a bag space warning, and a junk summary built from a made-up bag.
local function verifySummaries(done)
	runScenario("Summaries", 3, function(undo, ctx)
		local summaries = G_RLF.RLF:GetModule(G_RLF.FeatureModule.Summaries)
		-- Undone last: the module state follows the setting, so it is updated after the setting is back.
		undo.add(function()
			G_RLF.DbAccessor:UpdateFeatureModuleState("summaries")
		end)
		undo.set(features().summaries, "enabled", true)
		G_RLF.DbAccessor:UpdateFeatureModuleState("summaries")
		isTrue(summaries:IsEnabled(), "Summaries: the module turns on with the setting")

		-- A full bag.
		local free, total = summaries:ScanBagSpace()
		isTrue(
			type(free) == "number" and type(total) == "number" and total > 0,
			"Summaries: the real bags can be scanned"
		)
		local bagPayload = summaries:BuildBagSpacePayload(summaries.BagLevel.FULL, 0, math.max(total, 1))
		ctx.bagKey = bagPayload.key
		ctx.bagShowFor = bagPayload.showForSeconds
		G_RLF.LootElementBase:fromPayload(bagPayload):Show()

		-- A junk summary, from one made-up junk stack in the first bag slot and the grey rules (so the
		-- same path runs on every client, whether or not the Vendor addon is there).
		local api = summaries.summariesApi
		local original = {
			GetContainerItemInfo = api.GetContainerItemInfo,
			IsVendorAvailable = api.IsVendorAvailable,
		}
		undo.add(function()
			api.GetContainerItemInfo = original.GetContainerItemInfo
			api.IsVendorAvailable = original.IsVendorAvailable
		end)
		api.IsVendorAvailable = function()
			return false
		end
		api.GetContainerItemInfo = function(bag, slot)
			if bag == 0 and slot == 1 then
				return { itemID = 36, quality = G_RLF.ItemQualEnum.Poor, stackCount = 3 }
			end
			return original.GetContainerItemInfo(bag, slot)
		end
		summaries:OnItemLooted("RLF_ITEM_LOOTED", 36, G_RLF.ItemQualEnum.Poor, "VERIFY_JUNK_SUMMARY_ITEM")
		summaries:CheckJunk()
		ctx.junkKey = "SUMMARY_JUNK"
	end, function(ctx)
		local bagRow = mainFrame():GetRow(ctx.bagKey)
		isTrue(bagRow, "Summaries: the bag space row is on screen")
		if bagRow then
			check(bagRow.rawPrimaryText, G_RLF.L["BagsFull"], "Summaries: the bag row says the bags are full")
			if ctx.bagShowFor then
				check(bagRow.showForSeconds, ctx.bagShowFor, "Summaries: the bag row stays for the set time")
			end
		end
		local junkRow = mainFrame():GetRow(ctx.junkKey)
		isTrue(junkRow, "Summaries: the junk summary row is on screen")
		if junkRow then
			isTrue(
				(junkRow.rawPrimaryText or ""):find("^" .. G_RLF.L["JunkSummary"]) ~= nil,
				"Summaries: the junk row says 'Junk to sell'"
			)
			isTrue(junkRow.CoinDisplay and junkRow.CoinDisplay:IsShown(), "Summaries: the junk row shows a coin total")
		end
	end, done)
end

--- A row kept until dismissed: it never fades, shows no countdown bar, and a right-click clears it.
local function verifyKeepRows(done)
	runScenario("Keep rows", 2, function(undo, ctx)
		-- Rows are only kept where a right-click can dismiss them. Give the main frame that for the
		-- length of the step, whatever the player's own settings are (disable all interaction too).
		local interactions = G_RLF.DbAccessor:Interactions(MAIN)
		undo.set(interactions, "override", true)
		undo.set(interactions, "rightClickDismiss", true)
		isTrue(
			G_RLF.DbAccessor:InteractionAllowed(MAIN, "rightClickDismiss"),
			"Keep rows: right-click dismissal is on for the main frame (it must be, for this to work)"
		)
		undo.set(features().experience, "keepUntilDismissed", true)
		local module = G_RLF.RLF:GetModule(G_RLF.FeatureModule.Experience)
		local payload = module:BuildPayload(1336)
		ctx.key = payload and payload.key
		if payload then
			G_RLF.LootElementBase:fromPayload(payload):Show()
		end
	end, function(ctx)
		local row = ctx.key and mainFrame():GetRow(ctx.key)
		isTrue(row, "Keep rows: the experience row is on screen")
		if not row then
			return
		end
		isTrue(row.keepsUntilDismissed, "Keep rows: the row is marked as kept")
		isTrue(row.showForSeconds >= 2 ^ 19, "Keep rows: the row never fades")
		check(row.TimerBar and row.TimerBar:IsShown() or false, false, "Keep rows: no countdown bar")
		local onMouseUp = row:GetScript("OnMouseUp")
		isTrue(onMouseUp, "Keep rows: the row handles a right-click")
		if onMouseUp then
			onMouseUp(row, "RightButton")
		end
		return {
			delay = 3,
			verify = function()
				check(mainFrame():GetRow(ctx.key) == nil, true, "Keep rows: a right-click clears the row")
			end,
		}
	end, done)
end

--- The secondary text sits on the item name's line: its vertical middle is the name's, within
--- half a pixel. Reported as skipped when the client has not resolved the rows' positions yet.
local function checkCentered(row, name)
	local pTop, pBottom = row.PrimaryText:GetTop(), row.PrimaryText:GetBottom()
	local sTop, sBottom = row.SecondaryText:GetTop(), row.SecondaryText:GetBottom()
	if not (pTop and pBottom and sTop and sBottom) then
		note(name .. ": SKIPPED, the row has no resolved position")
		return
	end
	local offset = ((sTop + sBottom) - (pTop + pBottom)) / 2
	isTrue(math.abs(offset) <= 0.5, name .. " (off by " .. ("%.2f"):format(offset) .. ")")
end

--- Secondary text on the same line: it sits in the primary line, level with the item name.
local function verifyInlineSecondaryText(done)
	runScenario("Same-line secondary text", 2.5, function(undo, ctx)
		undo.set(styling(), "enabledSecondaryRowText", true)
		undo.set(styling(), "secondaryRowTextInline", true)
		ctx.key = "VERIFY_INLINE_SECONDARY"
		withItem(36, function(info)
			ctx.loaded = info ~= nil
			if not info then
				return
			end
			TestMode:ItemElement(info, 1, ctx.key):Show(info.itemName, info.itemQuality)
		end)
	end, function(ctx)
		isTrue(ctx.loaded, "Same-line text: the test item loaded")
		local row = mainFrame():GetRow(ctx.key)
		isTrue(row, "Same-line text: the row is on screen")
		if not row then
			return
		end
		isTrue(row.secondaryText and row.secondaryText ~= "", "Same-line text: the row has secondary text")
		check(
			row.SecondaryText:GetParent() == row.PrimaryLineLayout,
			true,
			"Same-line text: it is part of the primary line"
		)
		check(row.SecondaryLineLayout:IsShown(), false, "Same-line text: the second line is not used")
		local secondaryTop, primaryBottom = row.SecondaryText:GetTop(), row.PrimaryText:GetBottom()
		if secondaryTop and primaryBottom then
			isTrue(secondaryTop > primaryBottom, "Same-line text: it is level with the item name, not below it")
		end
		checkCentered(row, "Same-line text: centered on the item name")

		-- The indent meant for the second line must not widen the gap after the item name.
		row.secondaryText = "    (indented)"
		row.SecondaryText:Show()
		row:LayoutPrimaryLine()
		check(row.SecondaryText:GetText(), "(indented)", "Same-line text: leading spaces are trimmed")

		-- A smaller secondary font drops by half the difference; look again once it has settled.
		local path, size, flags = row.SecondaryText:GetFont()
		if path and size then
			row.SecondaryText:SetFont(path, math.max(6, size - 4), flags)
			row:LayoutPrimaryLine()
		end
		return {
			delay = 0.3,
			verify = function()
				checkCentered(row, "Same-line text: still centered with a smaller secondary font")
			end,
		}
	end, done)
end

--- The Square and EllesmereUI icon skins crop the icon and draw the quality border. WoW Forever masks
--- the item button's icon, which used to stop both, so the scenario puts a mask back on the icon and
--- checks that the skin takes it off again, which holds on every client, masked or not.
---@param skin string
---@param done fun()
local function verifyIconSkin(skin, done)
	local label = "Icon skin " .. skin
	if G_RLF.IconSkinResolver:Resolve(skin) ~= skin then
		note(label .. ": SKIPPED, it is not available on this client (EllesmereUI not loaded?)")
		done()
		return
	end
	runScenario(label, 2.5, function(undo, ctx)
		undo.set(styling(), "iconSkin", skin)
		undo.set(styling(), "enableIconQualityBorder", true)
		ctx.key = "VERIFY_ICON_SKIN"
		withItem(36, function(info)
			ctx.loaded = info ~= nil
			if not info then
				return
			end
			info.itemQuality = G_RLF.ItemQualEnum.Rare
			TestMode:ItemElement(info, 1, ctx.key):Show(info.itemName, info.itemQuality)
		end)
	end, function(ctx)
		isTrue(ctx.loaded, label .. ": the test item loaded")
		local row = mainFrame():GetRow(ctx.key)
		isTrue(row, label .. ": the row is on screen")
		if not row then
			return
		end
		local icon = row.Icon.icon
		note(("%s: Forever %s"):format(label, tostring(G_RLF:IsForever())))
		check(icon:GetNumMaskTextures(), 0, label .. ": the icon has no mask")
		check(row.squareCropApplied, true, label .. ": the icon is cropped")
		local ulx, _, _, _, _, _, lrx = icon:GetTexCoord()
		isTrue(ulx and lrx and math.abs(ulx - 0.08) < 0.001 and math.abs(lrx - 0.92) < 0.001, label .. ": crop edges")
		local shown = 0
		for _, edge in ipairs(row:GetSquareBorderEdges()) do
			if edge:IsShown() then
				shown = shown + 1
			end
		end
		check(shown, 4, label .. ": the quality border has four edges")
		check(row.Icon.IconBorder:IsShown(), false, label .. ": Blizzard's round border is gone")

		-- Positive control: a masked, uncropped icon, as Forever's button hands us.
		local mask = row.Icon:CreateMaskTexture()
		mask:SetAllPoints(icon)
		mask:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask")
		icon:AddMaskTexture(mask)
		icon:SetTexCoord(0, 1, 0, 1)
		row.squareCropApplied = false
		check(icon:GetNumMaskTextures(), 1, label .. ": (control) the icon is masked")
		row:UpdateIcon(row.key, row.icon, row.quality)
		return {
			delay = 0.5,
			verify = function()
				check(icon:GetNumMaskTextures(), 0, label .. ": the skin removes a mask it finds")
				check(row.squareCropApplied, true, label .. ": and then crops the icon")
			end,
		}
	end, done)
end

--- With no icon skin, the icon is left as the client draws it.
local function verifyIconSkinOff(done)
	runScenario("Icon skin off", 2.5, function(undo, ctx)
		undo.set(styling(), "iconSkin", G_RLF.IconSkin.NONE)
		ctx.key = "VERIFY_ICON_SKIN_OFF"
		withItem(36, function(info)
			ctx.loaded = info ~= nil
			if info then
				TestMode:ItemElement(info, 1, ctx.key):Show(info.itemName, info.itemQuality)
			end
		end)
	end, function(ctx)
		isTrue(ctx.loaded, "Icon skin off: the test item loaded")
		local row = mainFrame():GetRow(ctx.key)
		isTrue(row, "Icon skin off: the row is on screen")
		if row then
			isTrue(not row.squareCropApplied, "Icon skin off: the icon is not cropped")
		end
	end, done)
end

--- Party Loot's minimum quality, as the frame applies it.
local function verifyPartyLootFilter(done)
	local undo = newUndo()
	local ok, err = pcall(function()
		local partyLoot = features().partyLoot
		undo.set(partyLoot, "minQuality", 3)
		undo.set(partyLoot, "raidOverride", { enabled = false, minQuality = 4 })
		undo.set(partyLoot, "instanceOverride", { enabled = false, minQuality = 4 })
		local function passes(quality)
			return mainFrame():PassesPerFrameFilters({
				type = G_RLF.FeatureModule.PartyLoot,
				filterItemQuality = quality,
			})
		end
		check(passes(2), false, "Party Loot filter: below the minimum is hidden")
		check(passes(3), true, "Party Loot filter: the minimum itself is shown")
		check(passes(4), true, "Party Loot filter: better than the minimum is shown")
	end)
	undo.run()
	isTrue(ok, "Party Loot filter: the checks ran without an error: " .. tostring(err))
	done()
end

--- The coin sound mute only has to run without an error here; whether it is silent needs ears.
local function verifySoundControls(done)
	local ok, err = pcall(function()
		local sound = G_RLF.SoundService
		sound:BeginMoneyLootMute()
		sound:EndMoneyLootMute()
		sound:ReleaseMoneyLootMute()
	end)
	isTrue(ok, "Money sound: muting and releasing the coin sounds does not error: " .. tostring(err))
	-- Always leave the game's sound as the player had it.
	pcall(G_RLF.SoundService.ReleaseMoneyLootMute, G_RLF.SoundService)
	done()
end

--- Money rows come from public events: published, rendered, and filtered by each frame's
--- "only income".
local function verifyMoneyEvents(done)
	local money = G_RLF.RLF:GetModule(G_RLF.FeatureModule.Money) --[[@as RLF_Money]]
	if not money:IsEnabled() or not features().money.enabled then
		note("Money events: SKIPPED, Money is not on the main frame")
		done()
		return
	end
	local function publish(key, copper)
		local event = money:BuildEvent(copper)
		event.key = key
		return G_RLF.PublicStream:Publish(event)
	end
	local function onlyIncome(after)
		runScenario("Money events, only income", 2.5, function(undo, ctx)
			undo.set(features().money, "onlyIncome", true)
			ctx.published = publish("VERIFY_MONEY_INCOME", 12345)
		end, function(ctx)
			isTrue(ctx.published, "Money events: the event is published")
			ctx.row = mainFrame():GetRow("VERIFY_MONEY_INCOME")
			isTrue(ctx.row, "Money events: the row is on screen")
			if not ctx.row then
				return
			end
			check(ctx.row.amount, 12345, "Money events: the row holds the event's copper")
			publish("VERIFY_MONEY_INCOME", -100)
			return {
				delay = 1,
				verify = function()
					check(ctx.row.amount, 12345, "Money events: only income keeps spending off the frame")
				end,
			}
		end, after)
	end
	onlyIncome(function()
		runScenario("Money events, spending", 3, function(undo)
			undo.set(features().money, "onlyIncome", false)
			publish("VERIFY_MONEY_SPEND", 12345)
			publish("VERIFY_MONEY_SPEND", -100)
		end, function()
			local row = mainFrame():GetRow("VERIFY_MONEY_SPEND")
			isTrue(row, "Money events: the spending row is on screen")
			if row then
				check(row.amount, 12245, "Money events: spending merges into the row without only income")
			end
		end, done)
	end)
end

--- Item rows come from public events: the row keeps the event's own link, and each frame's
--- quality filter applies to it.
local function verifyItemEvents(done)
	local items = G_RLF.RLF:GetModule(G_RLF.FeatureModule.ItemLoot) --[[@as RLF_ItemLoot]]
	if not items:IsEnabled() or not features().itemLoot.enabled then
		note("Item events: SKIPPED, Item Loot is not on the main frame")
		done()
		return
	end
	runScenario("Item events", 3, function(undo, ctx)
		withItem(36, function(info)
			ctx.loaded = info ~= nil
			if not info then
				return
			end
			local tier = features().itemLoot.itemQualitySettings[info.itemQuality]
			undo.set(tier, "enabled", true)
			local shown = items:BuildEvent(info, 2)
			shown.key = "VERIFY_ITEM_EVENT"
			ctx.link = shown.link
			ctx.published = G_RLF.PublicStream:Publish(shown)
			-- A quality the frame has turned off: still published, never a row.
			info.itemQuality = G_RLF.ItemQualEnum.Legendary
			undo.set(features().itemLoot.itemQualitySettings[info.itemQuality], "enabled", false)
			local hidden = items:BuildEvent(info, 1)
			hidden.key = "VERIFY_ITEM_FILTERED"
			ctx.filteredPublished = G_RLF.PublicStream:Publish(hidden)
		end)
	end, function(ctx)
		isTrue(ctx.loaded, "Item events: the test item loaded")
		isTrue(ctx.published, "Item events: the event is published")
		isTrue(ctx.filteredPublished, "Item events: an event a frame filters out is still published")
		local row = mainFrame():GetRow("VERIFY_ITEM_EVENT")
		isTrue(row, "Item events: the row is on screen")
		if row then
			check(row.amount, 2, "Item events: the row holds the event's quantity")
			check(row.link, ctx.link, "Item events: the row keeps the event's link")
		end
		check(mainFrame():GetRow("VERIFY_ITEM_FILTERED"), nil, "Item events: the filtered quality has no row")
	end, done)
end

-- ── Item loot, from the chat line to the row ─────────────────────────────────

--- A sound path no setting would hold, so only these steps' requests are counted.
local VERIFY_SOUND = "RLF_VERIFY_SOUND"
--- Items every flavor has: a sellable trade good, a plain weapon, and a better shield.
local CLOTH_ID, SWORD_ID, SHIELD_ID = 2589, 25, 1168

--- Hand ItemLoot a loot chat line about the player.
---@param items RLF_ItemLoot
---@param link string
---@param quantity number
---@param fromLink? string The item an upgrade replaced
local function lootChat(items, link, quantity, fromLink)
	local api = items.itemLootApi
	local message = "Verify loot: "
		.. (fromLink and (fromLink .. " ") or "")
		.. link
		.. (quantity > 1 and ("x" .. quantity) or "")
		.. "."
	local name, guid = api.UnitName("player"), api.GetPlayerGuid()
	items:CHAT_MSG_LOOT("CHAT_MSG_LOOT", message, "", "", "", name, "", 0, 0, "", 0, 0, guid)
end

--- Show or hide a quality: shown on the main frame, hidden on every frame.
local function setQualityShown(undo, quality, shown)
	for id, frame in pairs(G_RLF.db.global.frames) do
		local itemLoot = frame.features and frame.features.itemLoot
		if itemLoot and (not shown or id == MAIN) then
			undo.set(itemLoot.itemQualitySettings[quality], "enabled", shown)
		end
	end
end

--- Settings the item steps rely on, and stand-ins that keep the made-up loot silent and out of
--- the junk summary. What was asked of them is recorded in ctx.sounds and ctx.summaries.
local function itemStage(undo, ctx)
	G_RLF.LootDisplay:HideLoot()
	ctx.sounds, ctx.summaries = {}, {}
	undo.set(G_RLF.SoundService, "PlaySound", function(_, sound)
		if sound == VERIFY_SOUND then
			table.insert(ctx.sounds, sound)
		end
		return true
	end)
	local summaries = G_RLF.RLF:GetModule(G_RLF.FeatureModule.Summaries)
	undo.set(summaries, "OnItemLooted", function(_, _, itemId, quality, key)
		table.insert(ctx.summaries, { itemId = itemId, quality = quality, key = key })
	end)
	local itemLoot = features().itemLoot
	undo.set(itemLoot, "enableIcon", true)
	undo.set(itemLoot, "ignoreItemIds", {})
	undo.set(itemLoot, "pricesForSellableItems", G_RLF.PricesEnum.Vendor)
	undo.set(itemLoot, "plainTextPrices", false)
	undo.set(itemLoot, "plainTextPricesColored", false)
	undo.set(G_RLF.db.global.misc, "hideAllIcons", false)
	undo.set(G_RLF.db.global.misc, "showBagBankCounts", false)
	undo.set(styling(), "enabledSecondaryRowText", true)
	undo.set(styling(), "enableTopLeftIconText", true)
end

--- Run a scenario on real items. Skipped, not failed, where the client does not load them.
---@param name string
---@param itemIds number[]
---@param setup fun(undo: table, ctx: table, items: RLF_ItemLoot, ...: RLF_ItemInfo)
---@param verify fun(ctx: table, ...: RLF_ItemInfo)
---@param done fun()
local function itemScenario(name, itemIds, setup, verify, done)
	local items = G_RLF.RLF:GetModule(G_RLF.FeatureModule.ItemLoot) --[[@as RLF_ItemLoot]]
	if not items:IsEnabled() or not features().itemLoot.enabled then
		note(name .. ": SKIPPED, Item Loot is not on the main frame")
		done()
		return
	end
	runScenario(name, 3.5, function(undo, ctx)
		itemStage(undo, ctx)
		-- Added last, so undone first: an item that loads too late must not start anything.
		undo.add(function()
			ctx.closed = true
		end)
		local infos = {}
		local function load(index)
			if index > #itemIds then
				ctx.infos = infos
				local ok, err = pcall(setup, undo, ctx, items, unpack(infos))
				ctx.ready = ok
				if not ok then
					check(false, true, name .. ": setup failed: " .. tostring(err))
				end
				return
			end
			withItem(itemIds[index], function(info)
				if info and not ctx.closed then
					infos[index] = info
					load(index + 1)
				end
			end)
		end
		load(1)
	end, function(ctx)
		if not ctx.infos then
			note(name .. ": SKIPPED, the test items did not load on this client")
		elseif ctx.ready then
			verify(ctx, unpack(ctx.infos))
		end
	end, done)
end

--- Text without its color codes, whose hex digits would answer a search for a number.
local function uncolored(text)
	return ((text or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""))
end

local function shownText(fontString)
	return fontString and fontString:IsShown() and fontString:GetText() or ""
end

local function coinsShown(row)
	return row.SecondaryCoinDisplay ~= nil and row.SecondaryCoinDisplay:IsShown()
end

--- The same item looted twice: one row with the item's link, the summed quantity, the price of
--- the whole stack as coins, and the item count.
local function verifyItemMerge(done)
	itemScenario("Item merge", { CLOTH_ID }, function(undo, ctx, items, info)
		setQualityShown(undo, info.itemQuality, true)
		undo.set(features().itemLoot, "itemCountTextEnabled", true)
		undo.set(items.itemLootApi, "GetItemCount", function()
			return 7
		end)
		lootChat(items, info.itemLink, 1)
		C_Timer.After(1.2, function()
			if not ctx.closed then
				lootChat(items, info.itemLink, 2)
			end
		end)
	end, function(_, info)
		local row = mainFrame():GetRow(info.itemLink)
		isTrue(row, "Item merge: the row is on screen")
		if not row then
			return
		end
		check(mainFrame():getNumberOfRows(), 1, "Item merge: both loots share one row")
		check(row.link, info.itemLink, "Item merge: the row has the item's link")
		check(row.amount, 3, "Item merge: the quantities add up")
		check(shownText(row.AmountText), "x3", "Item merge: the amount suffix")
		isTrue(uncolored(shownText(row.ItemCountText)):find("7", 1, true), "Item merge: the item count is shown")
		if (info.sellPrice or 0) <= 0 then
			note("Item merge: price SKIPPED, the item does not sell on this client")
			return
		end
		isTrue(coinsShown(row), "Item merge: the second line shows price coins")
		local coins = row._secondaryCoinData or {}
		check(
			(coins[1] or 0) * 10000 + (coins[2] or 0) * 100 + (coins[3] or 0),
			info.sellPrice * 3,
			"Item merge: the coins price the whole stack"
		)
	end, done)
end

--- Gear shows its item level on the icon and its type on the second line; with plain-text
--- prices a sellable item shows its price as text instead of coins.
local function verifyItemGearAndPlainPrices(done)
	itemScenario("Item gear and plain prices", { SWORD_ID, CLOTH_ID }, function(undo, _, items, sword, cloth)
		setQualityShown(undo, sword.itemQuality, true)
		setQualityShown(undo, cloth.itemQuality, true)
		undo.set(features().itemLoot, "plainTextPrices", true)
		lootChat(items, sword.itemLink, 1)
		lootChat(items, cloth.itemLink, 2)
	end, function(_, sword, cloth)
		local gear = mainFrame():GetRow(sword.itemLink)
		isTrue(gear, "Item gear: the row is on screen")
		if gear then
			check(shownText(gear.Icon.topLeftText), tostring(sword.itemLevel), "Item gear: item level on the icon")
			local text = gear.secondaryText or ""
			isTrue(
				text:find(sword.itemSubType, 1, true) or text:find(_G[sword.itemEquipLoc] or "?", 1, true),
				"Item gear: the second line names the equipment type: " .. text
			)
			check(coinsShown(gear), false, "Item gear: no price coins")
		end
		local goods = mainFrame():GetRow(cloth.itemLink)
		isTrue(goods, "Plain prices: the row is on screen")
		if not goods then
			return
		end
		if (cloth.sellPrice or 0) <= 0 then
			note("Plain prices: SKIPPED, the item does not sell on this client")
			return
		end
		local copper = (cloth.sellPrice * 2) % 100 .. G_RLF.WoWAPI.ItemLoot.GetCopperAmountSymbol()
		local text = goods.secondaryText or ""
		isTrue(text:find(copper, 1, true), "Plain prices: the stack's price as text: " .. text)
		check(coinsShown(goods), false, "Plain prices: no price coins")
	end, done)
end

--- With the quest color override on, only the displayed text is recolored: the row keeps the
--- item's own link, which is what hovering and shift-clicking use.
local function verifyItemQuestColor(done)
	local color = { 0, 1, 0.5, 1 }
	itemScenario("Item quest color", { questStarterItemId() }, function(undo, ctx, items, info)
		ctx.isQuestItem = info:IsQuestItem()
		if not ctx.isQuestItem then
			return
		end
		setQualityShown(undo, info.itemQuality, true)
		undo.set(features().itemLoot.textStyleOverrides, "quest", { enabled = true, color = color })
		lootChat(items, info.itemLink, 1)
	end, function(ctx, info)
		if not ctx.isQuestItem then
			note("Item quest color: SKIPPED, the test item is not a quest item on this client")
			return
		end
		local row = mainFrame():GetRow(info.itemLink)
		isTrue(row, "Item quest color: the row is on screen")
		if not row then
			return
		end
		local hex = G_RLF:RGBAToHexFormat(unpack(color))
		isTrue((row.rawPrimaryText or ""):find(hex, 1, true), "Item quest color: the displayed text is recolored")
		check(row.link, info.itemLink, "Item quest color: the row keeps the item's own link")
	end, done)
end

--- An upgrade's second line goes from the replaced item's level to the new one's.
local function verifyItemUpgrade(done)
	itemScenario("Item upgrade", { SWORD_ID, SHIELD_ID }, function(undo, _, items, old, new)
		setQualityShown(undo, new.itemQuality, true)
		lootChat(items, new.itemLink, 1, old.itemLink)
	end, function(_, old, new)
		if old.itemLevel == new.itemLevel then
			note("Item upgrade: SKIPPED, the two test items share an item level on this client")
			return
		end
		local row = mainFrame():GetRow("UPGRADE_" .. new.itemLink)
		isTrue(row, "Item upgrade: the row is on screen")
		if not row then
			return
		end
		-- Colors aside, the line reads "<old level> --> <new level>".
		local text = uncolored(row.secondaryText)
		isTrue(
			text:find(old.itemLevel .. " --> " .. new.itemLevel, 1, true),
			"Item upgrade: the second line shows the level change: " .. text
		)
	end, done)
end

--- Loot a made-up legendary with a legendary item sound set.
local function lootSoundItem(undo, items, info)
	info.itemQuality = G_RLF.ItemQualEnum.Legendary
	undo.set(features().itemLoot.sounds, "legendary", { enabled = true, sound = VERIFY_SOUND })
	items:OnItemReadyToShow(info, 1)
end

--- A shown item asks for its sound exactly once.
local function verifyItemSoundShown(done)
	itemScenario("Item sound, shown", { SWORD_ID }, function(undo, _, items, info)
		setQualityShown(undo, G_RLF.ItemQualEnum.Legendary, true)
		lootSoundItem(undo, items, info)
	end, function(ctx, info)
		isTrue(mainFrame():GetRow(info.itemLink), "Item sound: the row is on screen")
		check(#ctx.sounds, 1, "Item sound: requested exactly once for a shown item")
	end, done)
end

--- A quality every frame hides: no row and no sound, but Summaries still hears of the item.
local function verifyItemFiltered(done)
	itemScenario("Item filtered everywhere", { SWORD_ID }, function(undo, _, items, info)
		-- Undone last: the module state follows the setting, so it is updated after the setting is back.
		undo.add(function()
			G_RLF.DbAccessor:UpdateFeatureModuleState("summaries")
		end)
		undo.set(features().summaries, "enabled", true)
		G_RLF.DbAccessor:UpdateFeatureModuleState("summaries")
		setQualityShown(undo, G_RLF.ItemQualEnum.Legendary, false)
		lootSoundItem(undo, items, info)
	end, function(ctx, info)
		for id in pairs(G_RLF.db.global.frames) do
			local frame = G_RLF.LootDisplay:GetFrame(id)
			if frame then
				check(frame:GetRow(info.itemLink), nil, "Item filtered: no row on frame " .. id)
			end
		end
		check(#ctx.sounds, 0, "Item filtered: no sound")
		local told = ctx.summaries[1] or {}
		check(#ctx.summaries, 1, "Item filtered: Summaries is told once")
		check(told.itemId, info.itemId, "Item filtered: Summaries gets the item")
		check(told.key, info.itemLink, "Item filtered: Summaries gets the row key")
	end, done)
end

--- Test mode's item rows ask for no sound, even for an item that has one.
local function verifyItemTestModeSilent(done)
	itemScenario("Item test mode", { SWORD_ID }, function(undo, _, _, info)
		setQualityShown(undo, G_RLF.ItemQualEnum.Legendary, true)
		info.itemQuality = G_RLF.ItemQualEnum.Legendary
		undo.set(features().itemLoot.sounds, "legendary", { enabled = true, sound = VERIFY_SOUND })
		TestMode:ItemElement(info, 1):Show(info.itemName, info.itemQuality)
	end, function(ctx, info)
		isTrue(mainFrame():GetRow(info.itemLink), "Item test mode: the row is on screen")
		check(#ctx.sounds, 0, "Item test mode: no sound requested")
	end, done)
end

-- ── Per-frame settings ───────────────────────────────────────────────────────

local function deepCopy(value)
	if type(value) ~= "table" then
		return value
	end
	local out = {}
	for k, v in pairs(value) do
		out[k] = deepCopy(v)
	end
	return out
end

--- Saved on a temporary frame only, so no frame a player made can be mistaken for one.
local TEMP_FRAME_MARKER = "rlfVerifyTemporary"

--- Remove temporary frames that a reload or crash mid-step left in the saved settings.
local function destroyLeftoverTempFrames()
	local leftovers = {}
	for id, frame in pairs(G_RLF.db.global.frames) do
		if rawget(frame, TEMP_FRAME_MARKER) == true then
			table.insert(leftovers, id)
		end
	end
	for _, id in ipairs(leftovers) do
		G_RLF.LootDisplay:DestroyFrame(id)
	end
end

--- Money on the main frame and on a temporary second frame, and on no other, with settings
--- that make the two look different. The second frame is destroyed again by the undo.
---@param undo table
---@return integer frameId The temporary frame
local function moneyOnTwoFrames(undo)
	G_RLF.LootDisplay:HideLoot()
	destroyLeftoverTempFrames()
	local frames = G_RLF.db.global.frames
	for id, frame in pairs(frames) do
		if id ~= MAIN and frame.features and frame.features.money then
			undo.set(frame.features.money, "enabled", false)
		end
	end
	local secondId = 9000
	while rawget(frames, secondId) do
		secondId = secondId + 1
	end
	local second = deepCopy(frames[MAIN])
	second.name = "RLF Verify" -- nocheck
	second[TEMP_FRAME_MARKER] = true
	for _, feature in pairs(second.features) do
		feature.enabled = false
	end
	second.positioning.yOffset = (second.positioning.yOffset or 0) + 300
	frames[secondId] = second
	undo.add(function()
		G_RLF.LootDisplay:DestroyFrame(secondId)
	end)
	G_RLF.LootDisplay:InitFrame(secondId)

	local plain = second.features.money
	plain.enabled = true
	plain.plainTextMoney = true
	plain.accountantMode = true
	plain.enableIcon = false
	plain.showMoneyTotal = false
	plain.onlyIncome = false

	local main = features().money
	undo.set(main, "plainTextMoney", false)
	undo.set(main, "accountantMode", false)
	undo.set(main, "enableIcon", true)
	undo.set(main, "showMoneyTotal", true)
	undo.set(main, "onlyIncome", false)
	undo.set(main, "overrideMoneyLootSound", false)
	undo.set(G_RLF.db.global.misc, "hideAllIcons", false)
	undo.set(styling(), "enabledSecondaryRowText", true)
	return secondId
end

--- Run a step that needs Money on the main frame.
local function moneyScenario(name, delay, setup, verify, done)
	local money = G_RLF.RLF:GetModule(G_RLF.FeatureModule.Money) --[[@as RLF_Money]]
	if not money:IsEnabled() or not features().money.enabled then
		note(name .. ": SKIPPED, Money is not on the main frame")
		done()
		return
	end
	runScenario(name, delay, function(undo, ctx)
		ctx.secondId = moneyOnTwoFrames(undo)
		setup(undo, ctx, money)
	end, verify, done)
end

local function coinDisplayShown(row)
	return row.CoinDisplay ~= nil and row.CoinDisplay:IsShown()
end

--- Each frame renders money with its own settings: coins, icon and wallet total on the main
--- frame; plain text, no icon and accountant parentheses on the other. Only the second frame
--- has the sound override, which still plays once and still mutes the game's coin sound.
local function verifyMoneyPerFrame(done)
	moneyScenario("Money per frame", 2, function(undo, ctx, money)
		ctx.sounds, ctx.mutes = {}, 0
		undo.set(G_RLF.SoundService, "PlaySound", function(_, sound)
			table.insert(ctx.sounds, sound)
			return true
		end)
		undo.set(G_RLF.SoundService, "BeginMoneyLootMute", function()
			ctx.mutes = ctx.mutes + 1
		end)
		local second = G_RLF.db.global.frames[ctx.secondId].features.money
		second.overrideMoneyLootSound = true
		second.moneyLootSound = VERIFY_SOUND
		money:LOOT_OPENED()

		local api = money.moneyApi
		-- High enough that the spending below never takes the made-up wallet under zero.
		local wallet = api.GetMoney() + 100000
		undo.set(money, "startingMoney", money.startingMoney)
		local function change(copper)
			local getMoney = api.GetMoney
			money.startingMoney = wallet
			api.GetMoney = function()
				return wallet + copper
			end
			local ok, err = pcall(money.PLAYER_MONEY, money, "PLAYER_MONEY")
			api.GetMoney = getMoney
			assert(ok, err)
		end
		ctx.change = change
		change(12345)
	end, function(ctx)
		local main = mainFrame():GetRow("MONEY_LOOT")
		local other = G_RLF.LootDisplay:GetFrame(ctx.secondId):GetRow("MONEY_LOOT")
		isTrue(main, "Money per frame: the main frame has the row")
		isTrue(other, "Money per frame: the second frame has the row")
		check(ctx.mutes, 1, "Money per frame: the second frame's override mutes the coin sound")
		check(#ctx.sounds, 1, "Money per frame: the override is requested once")
		check(ctx.sounds[1], VERIFY_SOUND, "Money per frame: it is the second frame's sound")
		if not (main and other) then
			return
		end
		local copper = "45" .. G_RLF.WoWAPI.Money.GetCopperAmountSymbol()
		check(coinDisplayShown(main), true, "Money per frame: coins on the main frame")
		check(coinDisplayShown(other), false, "Money per frame: no coins on the plain text frame")
		isTrue(
			uncolored(other.rawPrimaryText):find(copper, 1, true),
			"Money per frame: the second frame writes the amount: " .. tostring(other.rawPrimaryText)
		)
		isTrue(main.icon, "Money per frame: an icon on the main frame")
		check(other.icon, nil, "Money per frame: no icon on the second frame")
		isTrue(main.secondaryText, "Money per frame: the wallet total on the main frame")
		check(other.secondaryText, nil, "Money per frame: no wallet total on the second frame")
		ctx.change(-20000)
		return {
			delay = 1,
			verify = function()
				check(main.amount, -7655, "Money per frame: the main frame's total")
				check(other.amount, -7655, "Money per frame: the second frame's total")
				check(shownText(main.AmountText), "", "Money per frame: no parentheses on the main frame")
				check(shownText(other.AmountText), ")", "Money per frame: the second frame closes the parenthesis")
				isTrue(
					uncolored(other.rawPrimaryText):sub(1, 1) == "(",
					"Money per frame: the second frame opens the parenthesis: " .. tostring(other.rawPrimaryText)
				)
			end,
		}
	end, done)
end

--- The options preview: one Money row on each frame, in that frame's format.
local function verifyMoneyPreview(done)
	moneyScenario("Money preview", 1.5, function(undo)
		-- Only Money on the main frame, so a short feed cannot leave its preview row queued.
		for key, feature in pairs(features()) do
			if key ~= "money" then
				undo.set(feature, "enabled", false)
			end
		end
		-- Added last, so undone first: the preview must be off before the frame is destroyed.
		undo.add(function()
			G_RLF.LootDisplay:HideSampleRows()
		end)
		G_RLF.LootDisplay:ShowSampleRows()
	end, function(ctx)
		local main = mainFrame():GetRow("sample_money_loot")
		local other = G_RLF.LootDisplay:GetFrame(ctx.secondId):GetRow("sample_money_loot")
		isTrue(main, "Money preview: the main frame has the row")
		isTrue(other, "Money preview: the second frame has the row")
		if not (main and other) then
			return
		end
		check(main.amount, 12345, "Money preview: the main frame's row was filled once")
		check(other.amount, 12345, "Money preview: the second frame's row was filled once")
		check(coinDisplayShown(main), true, "Money preview: coins on the main frame")
		check(coinDisplayShown(other), false, "Money preview: no coins with plain text")
		check(coinsShown(other), false, "Money preview: no wallet coins with the total off")
	end, done)
end

-- ── Running it all ───────────────────────────────────────────────────────────

--- Wait for the existing suites and probes, which do their own recording.
local function existing(name, start, wait)
	return {
		name = name,
		tags = { "core" },
		run = function(done)
			start()
			C_Timer.After(wait, done)
		end,
	}
end

--- Every check, with the tags that pick it. `core` always runs. `recent` marks the checks written
--- for the release being verified: a plain /rlf verify runs core plus recent, and when that release
--- ships its checks lose `recent` and stay available under their area tags and `all`.
local function buildSteps()
	return {
		existing("Integration test", function()
			TestMode:IntegrationTest()
		end, 3.5),
		existing("Config test", function()
			TestMode:ConfigTest()
		end, 5),
		existing("Item probe", function()
			TestMode:DebugProbe()
		end, 3),
		{
			name = "Test rows, then the edge audit", -- nocheck
			tags = { "core" },
			timeout = 20,
			run = function(done)
				TestMode:FireTestRows()
				C_Timer.After(5, function()
					TestMode:AuditRowEdges()
					C_Timer.After(1, done)
				end)
			end,
		},
		{ name = "Options render", tags = { "core" }, run = verifyOptionsRender }, -- nocheck
		{
			name = "Highlight styles and corner indicators", -- nocheck
			tags = { "highlights" },
			timeout = 25,
			run = verifyHighlightRows,
		},
		{ name = "Junk coin", tags = { "highlights" }, timeout = 25, run = verifyJunkCoin }, -- nocheck
		{
			name = "Quest item and quest starter highlights", -- nocheck
			tags = { "highlights" },
			timeout = 25,
			run = verifyQuestHighlights,
		},
		{ name = "Summaries", tags = { "rows" }, timeout = 25, run = verifySummaries }, -- nocheck
		{ name = "Keep rows until dismissed", tags = { "rows" }, timeout = 25, run = verifyKeepRows }, -- nocheck
		{
			name = "Secondary text on the same line", -- nocheck
			tags = { "text" },
			timeout = 25,
			run = verifyInlineSecondaryText,
		},
		{
			name = "Icon skin Square", -- nocheck
			tags = { "icons" },
			timeout = 25,
			run = function(done)
				verifyIconSkin(G_RLF.IconSkin.SQUARE, done)
			end,
		},
		{
			name = "Icon skin EllesmereUI", -- nocheck
			tags = { "icons" },
			timeout = 25,
			run = function(done)
				verifyIconSkin(G_RLF.IconSkin.ELLESMERE, done)
			end,
		},
		{ name = "Icon skin off", tags = { "icons" }, timeout = 25, run = verifyIconSkinOff }, -- nocheck
		{ name = "Party Loot minimum quality", tags = { "party" }, run = verifyPartyLootFilter }, -- nocheck
		{ name = "Item events", tags = { "items" }, timeout = 25, run = verifyItemEvents }, -- nocheck
		{ name = "Item merge", tags = { "items" }, timeout = 25, run = verifyItemMerge }, -- nocheck
		{
			name = "Item gear and plain prices", -- nocheck
			tags = { "items" },
			timeout = 25,
			run = verifyItemGearAndPlainPrices,
		}, -- nocheck
		{ name = "Item quest color", tags = { "items" }, timeout = 25, run = verifyItemQuestColor }, -- nocheck
		{ name = "Item upgrade", tags = { "items" }, timeout = 25, run = verifyItemUpgrade }, -- nocheck
		{ name = "Item sound, shown", tags = { "items" }, timeout = 25, run = verifyItemSoundShown }, -- nocheck
		{ name = "Item filtered everywhere", tags = { "items" }, timeout = 25, run = verifyItemFiltered }, -- nocheck
		{ name = "Item test mode sound", tags = { "items" }, timeout = 25, run = verifyItemTestModeSilent }, -- nocheck
		{ name = "Money events", tags = { "money" }, timeout = 25, run = verifyMoneyEvents }, -- nocheck
		{ name = "Money per frame", tags = { "money", "recent" }, timeout = 25, run = verifyMoneyPerFrame }, -- nocheck
		{ name = "Money preview", tags = { "money", "recent" }, timeout = 25, run = verifyMoneyPreview }, -- nocheck
		{ name = "Money sound controls", tags = { "sound" }, run = verifySoundControls }, -- nocheck
	}
end

--- Every tag the steps carry, sorted, for /rlf verify list and the unknown-tag message.
local function allTags(steps)
	local seen, list = {}, {}
	for _, step in ipairs(steps) do
		for _, tag in ipairs(step.tags or {}) do
			if not seen[tag] then
				seen[tag] = true
				table.insert(list, tag)
			end
		end
	end
	table.sort(list)
	return list
end

local function hasTag(step, wanted)
	for _, tag in ipairs(step.tags or {}) do
		if wanted[tag] then
			return true
		end
	end
	return false
end

--- Split what was typed after "verify" into words: `noreload`, `all`, `list`, and tags.
---@param args string?
---@return table
local function parseArgs(args)
	local parsed = { tags = {}, tagCount = 0 }
	for word in (args or ""):lower():gmatch("%S+") do
		if word == "noreload" then
			parsed.noReload = true
		elseif word == "all" then
			parsed.all = true
		elseif word == "list" then
			parsed.list = true
		else
			parsed.tags[word] = true
			parsed.tagCount = parsed.tagCount + 1
		end
	end
	return parsed
end

--- The steps a run covers. Nothing named: core and recent. Tags named: core and those tags.
--- `all`: everything. Also returns the tags nobody carries, so a typo is reported rather than
--- quietly running less than was asked for.
---@return table[] selected, string[] unknown, table[] skipped
local function selectSteps(steps, parsed)
	local known = {}
	for _, tag in ipairs(allTags(steps)) do
		known[tag] = true
	end
	local unknown = {}
	for tag in pairs(parsed.tags) do
		if not known[tag] then
			table.insert(unknown, tag)
		end
	end
	table.sort(unknown)

	local wanted = { core = true }
	if parsed.tagCount == 0 then
		wanted.recent = true
	else
		for tag in pairs(parsed.tags) do
			wanted[tag] = true
		end
	end

	local selected, skipped = {}, {}
	for _, step in ipairs(steps) do
		if parsed.all or hasTag(step, wanted) then
			table.insert(selected, step)
		else
			table.insert(skipped, step)
		end
	end
	return selected, unknown, skipped
end

local function stepNames(steps)
	local names = {}
	for _, step in ipairs(steps) do
		table.insert(names, step.name)
	end
	return table.concat(names, ", ")
end

local function printList(steps)
	G_RLF:Print("Verify steps (tag: steps). A plain /rlf verify runs core and recent.") -- nocheck
	for _, step in ipairs(steps) do
		G_RLF:Print(("  %s [%s]"):format(step.name, table.concat(step.tags or {}, ", "))) -- nocheck
	end
end

local function runSequence(steps, index, onDone)
	local step = steps[index]
	if not step then
		onDone()
		return
	end
	note("-- " .. step.name)
	G_RLF.LootDisplay:HideLoot()
	local finished = false
	local function proceed()
		if finished then
			return
		end
		finished = true
		runSequence(steps, index + 1, onDone)
	end
	local ok, err = pcall(step.run, proceed)
	if not ok then
		check(false, true, step.name .. ": " .. tostring(err))
		proceed()
		return
	end
	-- A step that never says it is done must not stall the whole run.
	C_Timer.After(step.timeout or 15, function()
		if not finished then
			check(false, true, step.name .. ": did not finish in time")
			proceed()
		end
	end)
end

--- ReloadUI is protected: it only works from a click. Blizzard's StaticPopup code touches a
--- protected gamepad function when it is shown from addon code, so this is a small frame of our own.
local reloadPrompt
local function showReloadPrompt()
	if not reloadPrompt then
		reloadPrompt = CreateFrame("Frame", nil, UIParent, "BackdropTemplate")
		reloadPrompt:SetSize(320, 90)
		reloadPrompt:SetPoint("CENTER", UIParent, "CENTER", 0, 120)
		reloadPrompt:SetFrameStrata("DIALOG")
		reloadPrompt:SetBackdrop({
			bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background",
			edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
			edgeSize = 16,
			insets = { left = 4, right = 4, top = 4, bottom = 4 },
		})
		local label = reloadPrompt:CreateFontString(nil, "OVERLAY", "GameFontNormal")
		label:SetPoint("TOP", 0, -16)
		label:SetText("RPGLootFeed Verify finished. Reload to save the results.") -- nocheck
		local button = CreateFrame("Button", nil, reloadPrompt, "UIPanelButtonTemplate")
		button:SetSize(120, 26)
		button:SetPoint("BOTTOM", 0, 14)
		button:SetText(RELOADUI)
		button:SetScript("OnClick", function()
			ReloadUI()
		end)
	end
	reloadPrompt:Show()
end

--- Check this build on the client it is running on, with nobody playing. Ends by asking for a click
--- on Reload, which saves the results to disk, unless `noreload` is among the words.
--- With no words it runs core and recent; `all` runs every step; any other words are tags (see
--- `list`) and pick the steps beside core.
---@param args? string
function TestMode:VerifyAll(args)
	local parsed = parseArgs(args)
	local steps = buildSteps()
	if parsed.list then
		printList(steps)
		return
	end
	local selected, unknown, skipped = selectSteps(steps, parsed)
	if #unknown > 0 then
		G_RLF:Print( -- nocheck
			("Verify: no step has the tag %s. Tags: %s, all, noreload."):format(
				table.concat(unknown, ", "),
				table.concat(allTags(steps), ", ")
			)
		)
		return
	end
	if not self.integrationTestReady then
		note("Verify: the loot display is not ready yet; try again in a moment")
		G_RLF:Print("Verify: the loot display is not ready yet; try again in a moment") -- nocheck
		return
	end
	if self.verifying then
		G_RLF:Print("Verify is already running") -- nocheck
		return
	end
	self.verifying = true

	runner:reset()
	TestMode:BeginTestRun(SUITE)
	local _, _, _, interface = GetBuildInfo()
	note(
		("Verify on %s, interface %s, Forever: %s, project %s, Vendor addon: %s"):format(
			tostring(G_RLF.addonVersion),
			tostring(interface),
			tostring(G_RLF:IsForever()),
			tostring(WOW_PROJECT_ID),
			tostring(G_RLF.WoWAPI.Summaries.IsVendorAvailable())
		)
	)
	note(("Verify ran %d of %d steps: %s"):format(#selected, #steps, stepNames(selected)))
	if #skipped > 0 then
		note("Verify did not run: " .. stepNames(skipped))
	end
	G_RLF:Print( -- nocheck
		("Verify started (%d of %d steps); it takes up to a minute, then asks you to click Reload."):format(
			#selected,
			#steps
		)
	)

	runSequence(selected, 1, function()
		G_RLF.LootDisplay:HideLoot()
		runner:displayResults()
		self.verifying = false
		if parsed.noReload then
			G_RLF:Print("Verify done. /reload to save the results.") -- nocheck
			return
		end
		-- ReloadUI is protected: it only works from a click, so ask for one.
		G_RLF:Print("Verify done. Click Reload to save the results.") -- nocheck
		showReloadPrompt()
	end)
end

-- trunk-ignore-end(no-invalid-prints/invalid-print)
--@end-alpha@
