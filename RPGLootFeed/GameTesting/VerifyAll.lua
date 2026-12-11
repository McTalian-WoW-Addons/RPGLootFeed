---@type string, table
local addonName, ns = ...

---@class G_RLF
local G_RLF = ns

--@alpha@
---@type RLF_TestMode
local TestMode = G_RLF.RLF:GetModule(G_RLF.SupportModule.TestMode) --[[@as RLF_TestMode]]

--- One command that checks a build on a client without anyone playing: /rlf verify.
---
--- It runs the existing suites and probes in order, then new checks that drive this release's
--- features with made-up input (a looted item, a full bag, a quest-starting item) and assert on what
--- the rows actually did: which textures are shown, in which corner, with what text. LibGameTest's
--- NewVerify picks the steps, saves everything to the "Verify" suite and ends with a Reload button,
--- since the file is only written on a reload. Nothing here can hear a sound or judge how a row
--- looks; it checks that the row has the right parts, in the right places, which is what differs
--- from one client to another.
---
--- Searching for the steps: there is no `name =` or `tags =` per step. They are registered at the
--- bottom of this file as step(name, { tags }, run, opts), and existing(name, start, wait) for the
--- `core` ones that wrap another suite.
---
--- `t` is a step's LibGameTest context. Its calls do nothing once the step has ended, so a late
--- callback cannot add to a later step. `ctx` is a scenario's own state.

local SUITE = "Verify"
local MAIN = G_RLF.Frames.MAIN

local verify = TestMode:NewVerify({
	suite = SUITE,
	printHeader = function(msg)
		G_RLF:Print(msg)
	end,
	printLine = function(msg)
		G_RLF:Print(msg)
	end,
})

--- Atlas names are case-insensitive to the client, and GetAtlas returns the name as the client
--- stores it, so compare them lowercased.
local function checkAtlas(t, actual, expected, name)
	t:check(type(actual) == "string" and actual:lower() or actual, expected:lower(), name)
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

--- Run `fn` when the step's settings are put back, in turn with them: registered first, it runs
--- after they are all restored. `t.undo` only sets keys, so this sets one on a table that stores
--- nothing and calls `fn` when the old value (nil) comes back.
local function onUndo(t, fn)
	local hook = setmetatable({}, {
		__newindex = function(_, _, value)
			if value == nil then
				fn()
			end
		end,
	})
	t.undo:set(hook, "restore", true)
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

--- Run one scenario: set things up, wait for the rows to settle, check, end the step (which puts
--- every setting back). `verifyFn`, and each later look, may return { delay, verify } to look
--- again after more time. With `after`, it runs instead of ending the step, also when `setup` or a
--- look errors, so a step's next scenario does not depend on this one.
---@param t LibGameTestContext
---@param name string
---@param delay number Seconds to wait before verifying
---@param setup fun(ctx: table)
---@param verifyFn fun(ctx: table): table?
---@param after? fun()
local function runScenario(t, name, delay, setup, verifyFn, after)
	local ctx = {}
	local function finish()
		-- An item that loads after this must not start anything.
		ctx.closed = true
		if after then
			G_RLF.LootDisplay:HideLoot()
			after()
		else
			t:done()
			G_RLF.LootDisplay:HideLoot()
		end
	end
	local ok, err = pcall(setup, ctx)
	if not ok then
		t:check(false, true, name .. ": setup failed: " .. tostring(err))
		finish()
		return
	end
	local function look(wait, fn, label)
		C_Timer.After(wait, function()
			local fok, result = pcall(fn, ctx)
			if not fok then
				t:check(false, true, label .. ": " .. tostring(result))
			elseif type(result) == "table" then
				look(result.delay, result.verify, name .. " (later)")
				return
			end
			finish()
		end)
	end
	look(delay, verifyFn, name)
end

-- ── The scenarios ────────────────────────────────────────────────────────────

--- Every options page renders. Opening a page builds its widgets, so a broken option or a custom
--- widget the client cannot create shows up here as an error.
local function verifyOptionsRender(t)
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
	t:isTrue(#pages > 5, "Options: found " .. #pages .. " pages to open")

	acd:Open(addonName)
	local failures = 0
	for index, path in ipairs(pages) do
		if index > 150 then
			break
		end
		local ok, err = pcall(acd.SelectGroup, acd, addonName, unpack(path))
		if not ok then
			failures = failures + 1
			t:note("Options page " .. table.concat(path, " > ") .. " failed: " .. tostring(err))
		end
	end
	t:check(failures, 0, "Options: every page opens without an error")
	acd:Close(addonName)
	C_Timer.After(0.5, function()
		t:done()
	end)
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
local function verifyHighlightRows(t)
	runScenario(t, "Highlights", 3, function(ctx)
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
		t:isTrue(ctx.loaded, "Highlights: the test item loaded")
		for index, spec in ipairs(HIGHLIGHT_ROWS) do
			local label = ("Highlight %d (%s, %s)"):format(index, spec.style, spec.reason)
			local row = ctx.keys[index] and mainFrame():GetRow(ctx.keys[index])
			t:isTrue(row, label .. ": the row is on screen")
			if row then
				if spec.style == "glow" then
					t:isTrue(row.glowTexture and row.glowTexture:IsShown(), label .. ": the glow is shown")
				elseif spec.style == "iconBorder" then
					t:isTrue(
						row.highlightIconFrame and row.highlightIconFrame:IsShown(),
						label .. ": the icon border is shown"
					)
				elseif spec.style == "rowTint" then
					t:isTrue(
						row.highlightRowTint and row.highlightRowTint:IsShown(),
						label .. ": the row tint is shown"
					)
				elseif spec.style == "none" then
					t:check(row.glowTexture and row.glowTexture:IsShown() or false, false, label .. ": no glow")
					t:check(
						row.highlightIndicatorIcon and row.highlightIndicatorIcon:IsShown() or false,
						false,
						label .. ": no indicator"
					)
				elseif spec.style == "indicator" then
					local icon = row.highlightIndicatorIcon
					t:isTrue(icon and icon:IsShown(), label .. ": the indicator is shown")
					if icon then
						checkAtlas(
							t,
							icon:GetAtlas(),
							G_RLF.HighlightIndicatorAtlases[spec.reason],
							label .. ": the indicator's atlas"
						)
						local _, relativeTo, relativePoint = row.highlightIndicatorBackdrop:GetPoint(1)
						t:check(relativePoint, spec.corner, label .. ": the indicator's corner")
						t:check(relativeTo, row.Icon, label .. ": anchored to the icon")
					end
				end
			end
		end
	end)
end

--- The junk coin on a poor quality item's icon, and the call that adds it to a Vendor item's row.
local function verifyJunkCoin(t)
	runScenario(t, "Junk coin", 2.5, function(ctx)
		t.undo:set(features().itemLoot, "junkIndicator", { enabled = true, corner = "TOPRIGHT" })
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
		t:isTrue(ctx.loaded, "Junk coin: the test item loaded")
		t:isTrue(ctx.hasIndicator, "Junk coin: a poor quality item's row asks for the coin")
		local row = mainFrame():GetRow(ctx.key)
		t:isTrue(row, "Junk coin: the row is on screen")
		if row then
			local icon = row.junkIndicatorIcon
			t:isTrue(icon and icon:IsShown(), "Junk coin: the coin is shown")
			if icon then
				checkAtlas(t, icon:GetAtlas(), G_RLF.JUNK_COIN_ATLAS, "Junk coin: the atlas")
				local point, relativeTo = icon:GetPoint(1)
				t:check(point, "TOPRIGHT", "Junk coin: the corner")
				t:check(relativeTo, row.Icon, "Junk coin: anchored to the icon")
			end
			-- What Summaries does for a Vendor item: add the coin to a row that already exists.
			local summaries = G_RLF.RLF:GetModule(G_RLF.FeatureModule.Summaries)
			local ok, err = pcall(summaries.MarkVendorRow, summaries, ctx.key)
			t:isTrue(ok, "Junk coin: marking a Vendor item's row does not error: " .. tostring(err))
		end
	end)
end

--- Quest items and items that start a quest are separate highlights, by their own settings.
local function verifyQuestHighlights(t)
	local itemId = questStarterItemId()
	withItem(itemId, function(info)
		local ok, err = pcall(function()
			t:isTrue(info ~= nil, "Quest highlights: the quest-starting item " .. itemId .. " loaded")
			if not info then
				return
			end
			local highlights = features().itemLoot.itemHighlights
			local colors = features().itemLoot.itemHighlightColors
			local function highlightColor()
				local element = TestMode:ItemElement(info, 1).ForFrame(MAIN)
				return element.highlight, element.highlightColor
			end
			-- Only the other reasons that could win are switched off, so the item's own reason shows.
			for _, reason in ipairs({ "mounts", "legendary", "betterThanEquipped" }) do
				t.undo:set(highlights, reason, false)
			end
			local started = pcall(function()
				t.undo:set(highlights, "quest", true)
				t.undo:set(highlights, "questStarter", true)
				t:isTrue(info:StartsQuest(), "Quest highlights: the item starts a quest")
				local on, color = highlightColor()
				t:isTrue(on, "Quest highlights: both on, the item is highlighted")
				t:check(
					color and color[1],
					colors.questStarter[1],
					"Quest highlights: a quest starter uses the starter color"
				)
				t:check(color and color[3], colors.questStarter[3], "Quest highlights: (blue channel)")

				t.undo:set(highlights, "questStarter", false)
				if info:IsQuestClassItem() then
					local on2, color2 = highlightColor()
					t:isTrue(on2, "Quest highlights: starter off, the quest item setting still highlights it")
					t:check(color2 and color2[1], colors.quest[1], "Quest highlights: and uses the quest item color")
				end

				t.undo:set(highlights, "quest", false)
				local on3 = highlightColor()
				t:check(on3 or false, false, "Quest highlights: both off, no highlight")
			end)
			t:isTrue(started, "Quest highlights: the checks ran without an error")
		end)
		if not ok then
			t:check(false, true, "Quest highlights: " .. tostring(err))
		end
		t:done()
	end)
end

--- Summary rows: a bag space warning, and a junk summary built from a made-up bag.
local function verifySummaries(t)
	runScenario(t, "Summaries", 3, function(ctx)
		local summaries = G_RLF.RLF:GetModule(G_RLF.FeatureModule.Summaries)
		-- Undone last: the module state follows the setting, so it is updated after the setting is back.
		onUndo(t, function()
			G_RLF.DbAccessor:UpdateFeatureModuleState("summaries")
		end)
		t.undo:set(features().summaries, "enabled", true)
		G_RLF.DbAccessor:UpdateFeatureModuleState("summaries")
		t:isTrue(summaries:IsEnabled(), "Summaries: the module turns on with the setting")

		-- A full bag.
		local free, total = summaries:ScanBagSpace()
		t:isTrue(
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
		local getContainerItemInfo = api.GetContainerItemInfo
		t.undo:set(api, "IsVendorAvailable", function()
			return false
		end)
		t.undo:set(api, "GetContainerItemInfo", function(bag, slot)
			if bag == 0 and slot == 1 then
				return { itemID = 36, quality = G_RLF.ItemQualEnum.Poor, stackCount = 3 }
			end
			return getContainerItemInfo(bag, slot)
		end)
		summaries:OnItemLooted("RLF_ITEM_LOOTED", 36, G_RLF.ItemQualEnum.Poor, "VERIFY_JUNK_SUMMARY_ITEM")
		summaries:CheckJunk()
		ctx.junkKey = "SUMMARY_JUNK"
	end, function(ctx)
		local bagRow = mainFrame():GetRow(ctx.bagKey)
		t:isTrue(bagRow, "Summaries: the bag space row is on screen")
		if bagRow then
			t:check(bagRow.rawPrimaryText, G_RLF.L["BagsFull"], "Summaries: the bag row says the bags are full")
			if ctx.bagShowFor then
				t:check(bagRow.showForSeconds, ctx.bagShowFor, "Summaries: the bag row stays for the set time")
			end
		end
		local junkRow = mainFrame():GetRow(ctx.junkKey)
		t:isTrue(junkRow, "Summaries: the junk summary row is on screen")
		if junkRow then
			t:isTrue(
				(junkRow.rawPrimaryText or ""):find("^" .. G_RLF.L["JunkSummary"]) ~= nil,
				"Summaries: the junk row says 'Junk to sell'"
			)
			t:isTrue(
				junkRow.CoinDisplay and junkRow.CoinDisplay:IsShown(),
				"Summaries: the junk row shows a coin total"
			)
		end
	end)
end

--- A row kept until dismissed: it never fades, shows no countdown bar, and a right-click clears it.
local function verifyKeepRows(t)
	runScenario(t, "Keep rows", 2, function(ctx)
		-- Rows are only kept where a right-click can dismiss them. Give the main frame that for the
		-- length of the step, whatever the player's own settings are (disable all interaction too).
		local interactions = G_RLF.DbAccessor:Interactions(MAIN)
		t.undo:set(interactions, "override", true)
		t.undo:set(interactions, "rightClickDismiss", true)
		t:isTrue(
			G_RLF.DbAccessor:InteractionAllowed(MAIN, "rightClickDismiss"),
			"Keep rows: right-click dismissal is on for the main frame (it must be, for this to work)"
		)
		t.undo:set(features().experience, "keepUntilDismissed", true)
		local module = G_RLF.RLF:GetModule(G_RLF.FeatureModule.Experience)
		local event = module:BuildEvent(1336)
		ctx.key = event and event.key
		if event then
			G_RLF.PublicEventRows:BuildElement(event):Show()
		end
	end, function(ctx)
		local row = ctx.key and mainFrame():GetRow(ctx.key)
		t:isTrue(row, "Keep rows: the experience row is on screen")
		if not row then
			return
		end
		t:isTrue(row.keepsUntilDismissed, "Keep rows: the row is marked as kept")
		t:isTrue(row.showForSeconds >= 2 ^ 19, "Keep rows: the row never fades")
		t:check(row.TimerBar and row.TimerBar:IsShown() or false, false, "Keep rows: no countdown bar")
		local onMouseUp = row:GetScript("OnMouseUp")
		t:isTrue(onMouseUp, "Keep rows: the row handles a right-click")
		if onMouseUp then
			onMouseUp(row, "RightButton")
		end
		return {
			delay = 3,
			verify = function()
				t:check(mainFrame():GetRow(ctx.key) == nil, true, "Keep rows: a right-click clears the row")
			end,
		}
	end)
end

--- The secondary text sits on the item name's line: its vertical middle is the name's, within
--- half a pixel. Reported as skipped when the client has not resolved the rows' positions yet.
local function checkCentered(t, row, name)
	local pTop, pBottom = row.PrimaryText:GetTop(), row.PrimaryText:GetBottom()
	local sTop, sBottom = row.SecondaryText:GetTop(), row.SecondaryText:GetBottom()
	if not (pTop and pBottom and sTop and sBottom) then
		t:skip(name, "the row has no resolved position")
		return
	end
	local offset = ((sTop + sBottom) - (pTop + pBottom)) / 2
	t:isTrue(math.abs(offset) <= 0.5, name .. " (off by " .. ("%.2f"):format(offset) .. ")")
end

--- Secondary text on the same line: it sits in the primary line, level with the item name.
local function verifyInlineSecondaryText(t)
	runScenario(t, "Same-line secondary text", 2.5, function(ctx)
		t.undo:set(styling(), "enabledSecondaryRowText", true)
		t.undo:set(styling(), "secondaryRowTextInline", true)
		ctx.key = "VERIFY_INLINE_SECONDARY"
		withItem(36, function(info)
			ctx.loaded = info ~= nil
			if not info then
				return
			end
			TestMode:ItemElement(info, 1, ctx.key):Show(info.itemName, info.itemQuality)
		end)
	end, function(ctx)
		t:isTrue(ctx.loaded, "Same-line text: the test item loaded")
		local row = mainFrame():GetRow(ctx.key)
		t:isTrue(row, "Same-line text: the row is on screen")
		if not row then
			return
		end
		t:isTrue(row.secondaryText and row.secondaryText ~= "", "Same-line text: the row has secondary text")
		t:check(
			row.SecondaryText:GetParent() == row.PrimaryLineLayout,
			true,
			"Same-line text: it is part of the primary line"
		)
		t:check(row.SecondaryLineLayout:IsShown(), false, "Same-line text: the second line is not used")
		local secondaryTop, primaryBottom = row.SecondaryText:GetTop(), row.PrimaryText:GetBottom()
		if secondaryTop and primaryBottom then
			t:isTrue(secondaryTop > primaryBottom, "Same-line text: it is level with the item name, not below it")
		end
		checkCentered(t, row, "Same-line text: centered on the item name")

		-- The indent meant for the second line must not widen the gap after the item name.
		row.secondaryText = "    (indented)"
		row.SecondaryText:Show()
		row:LayoutPrimaryLine()
		t:check(row.SecondaryText:GetText(), "(indented)", "Same-line text: leading spaces are trimmed")

		-- A smaller secondary font drops by half the difference; look again once it has settled.
		local path, size, flags = row.SecondaryText:GetFont()
		if path and size then
			row.SecondaryText:SetFont(path, math.max(6, size - 4), flags)
			row:LayoutPrimaryLine()
		end
		return {
			delay = 0.3,
			verify = function()
				checkCentered(t, row, "Same-line text: still centered with a smaller secondary font")
			end,
		}
	end)
end

--- The Square and EllesmereUI icon skins crop the icon and draw the quality border. WoW Forever masks
--- the item button's icon, which used to stop both, so the scenario puts a mask back on the icon and
--- checks that the skin takes it off again, which holds on every client, masked or not.
---@param skin string
---@param t LibGameTestContext
local function verifyIconSkin(skin, t)
	local label = "Icon skin " .. skin
	if G_RLF.IconSkinResolver:Resolve(skin) ~= skin then
		t:skip(label, "it is not available on this client (EllesmereUI not loaded?)")
		t:done()
		return
	end
	runScenario(t, label, 2.5, function(ctx)
		t.undo:set(styling(), "iconSkin", skin)
		t.undo:set(styling(), "enableIconQualityBorder", true)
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
		t:isTrue(ctx.loaded, label .. ": the test item loaded")
		local row = mainFrame():GetRow(ctx.key)
		t:isTrue(row, label .. ": the row is on screen")
		if not row then
			return
		end
		local icon = row.Icon.icon
		t:note(("%s: Forever %s"):format(label, tostring(G_RLF:IsForever())))
		t:check(icon:GetNumMaskTextures(), 0, label .. ": the icon has no mask")
		t:check(row.squareCropApplied, true, label .. ": the icon is cropped")
		local ulx, _, _, _, _, _, lrx = icon:GetTexCoord()
		t:isTrue(ulx and lrx and math.abs(ulx - 0.08) < 0.001 and math.abs(lrx - 0.92) < 0.001, label .. ": crop edges")
		local shown = 0
		for _, edge in ipairs(row:GetSquareBorderEdges()) do
			if edge:IsShown() then
				shown = shown + 1
			end
		end
		t:check(shown, 4, label .. ": the quality border has four edges")
		t:check(row.Icon.IconBorder:IsShown(), false, label .. ": Blizzard's round border is gone")

		-- Positive control: a masked, uncropped icon, as Forever's button hands us.
		local mask = row.Icon:CreateMaskTexture()
		mask:SetAllPoints(icon)
		mask:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask")
		icon:AddMaskTexture(mask)
		icon:SetTexCoord(0, 1, 0, 1)
		row.squareCropApplied = false
		t:check(icon:GetNumMaskTextures(), 1, label .. ": (control) the icon is masked")
		row:UpdateIcon(row.key, row.icon, row.quality)
		return {
			delay = 0.5,
			verify = function()
				t:check(icon:GetNumMaskTextures(), 0, label .. ": the skin removes a mask it finds")
				t:check(row.squareCropApplied, true, label .. ": and then crops the icon")
			end,
		}
	end)
end

--- With no icon skin, the icon is left as the client draws it.
local function verifyIconSkinOff(t)
	runScenario(t, "Icon skin off", 2.5, function(ctx)
		t.undo:set(styling(), "iconSkin", G_RLF.IconSkin.NONE)
		ctx.key = "VERIFY_ICON_SKIN_OFF"
		withItem(36, function(info)
			ctx.loaded = info ~= nil
			if info then
				TestMode:ItemElement(info, 1, ctx.key):Show(info.itemName, info.itemQuality)
			end
		end)
	end, function(ctx)
		t:isTrue(ctx.loaded, "Icon skin off: the test item loaded")
		local row = mainFrame():GetRow(ctx.key)
		t:isTrue(row, "Icon skin off: the row is on screen")
		if row then
			t:isTrue(not row.squareCropApplied, "Icon skin off: the icon is not cropped")
		end
	end)
end

--- Party Loot's minimum quality, as the frame applies it.
local function verifyPartyLootFilter(t)
	local ok, err = pcall(function()
		local partyLoot = features().partyLoot
		t.undo:set(partyLoot, "minQuality", 3)
		t.undo:set(partyLoot, "raidOverride", { enabled = false, minQuality = 4 })
		t.undo:set(partyLoot, "instanceOverride", { enabled = false, minQuality = 4 })
		local function passes(quality)
			return mainFrame():PassesPerFrameFilters({
				type = G_RLF.FeatureModule.PartyLoot,
				filterItemQuality = quality,
			})
		end
		t:check(passes(2), false, "Party Loot filter: below the minimum is hidden")
		t:check(passes(3), true, "Party Loot filter: the minimum itself is shown")
		t:check(passes(4), true, "Party Loot filter: better than the minimum is shown")
	end)
	t:isTrue(ok, "Party Loot filter: the checks ran without an error: " .. tostring(err))
end

--- The coin sound mute only has to run without an error here; whether it is silent needs ears.
local function verifySoundControls(t)
	local ok, err = pcall(function()
		local sound = G_RLF.SoundService
		sound:BeginMoneyLootMute()
		sound:EndMoneyLootMute()
		sound:ReleaseMoneyLootMute()
	end)
	t:isTrue(ok, "Money sound: muting and releasing the coin sounds does not error: " .. tostring(err))
	-- Always leave the game's sound as the player had it.
	pcall(G_RLF.SoundService.ReleaseMoneyLootMute, G_RLF.SoundService)
end

--- Money rows come from public events: published, rendered, and filtered by each frame's
--- "only income".
local function verifyMoneyEvents(t)
	local money = G_RLF.RLF:GetModule(G_RLF.FeatureModule.Money) --[[@as RLF_Money]]
	if not money:IsEnabled() or not features().money.enabled then
		t:skip("Money events", "Money is not on the main frame")
		t:done()
		return
	end
	local function publish(key, copper)
		local event = money:BuildEvent(copper)
		event.key = key
		return G_RLF.PublicStream:Publish(event)
	end
	local function spending()
		runScenario(t, "Money events, spending", 3, function()
			t.undo:set(features().money, "onlyIncome", false)
			publish("VERIFY_MONEY_SPEND", 12345)
			publish("VERIFY_MONEY_SPEND", -100)
		end, function()
			local row = mainFrame():GetRow("VERIFY_MONEY_SPEND")
			t:isTrue(row, "Money events: the spending row is on screen")
			if row then
				t:check(row.amount, 12245, "Money events: spending merges into the row without only income")
			end
		end)
	end
	runScenario(t, "Money events, only income", 2.5, function(ctx)
		t.undo:set(features().money, "onlyIncome", true)
		ctx.published = publish("VERIFY_MONEY_INCOME", 12345)
	end, function(ctx)
		t:isTrue(ctx.published, "Money events: the event is published")
		local row = mainFrame():GetRow("VERIFY_MONEY_INCOME")
		t:isTrue(row, "Money events: the row is on screen")
		if not row then
			return
		end
		t:check(row.amount, 12345, "Money events: the row holds the event's copper")
		publish("VERIFY_MONEY_INCOME", -100)
		return {
			delay = 1,
			verify = function()
				t:check(row.amount, 12345, "Money events: only income keeps spending off the frame")
			end,
		}
	end, spending)
end

--- Item rows come from public events: the row keeps the event's own link, and each frame's
--- quality filter applies to it.
local function verifyItemEvents(t)
	local items = G_RLF.RLF:GetModule(G_RLF.FeatureModule.ItemLoot) --[[@as RLF_ItemLoot]]
	if not items:IsEnabled() or not features().itemLoot.enabled then
		t:skip("Item events", "Item Loot is not on the main frame")
		t:done()
		return
	end
	runScenario(t, "Item events", 3, function(ctx)
		withItem(36, function(info)
			ctx.loaded = info ~= nil
			if not info then
				return
			end
			local tier = features().itemLoot.itemQualitySettings[info.itemQuality]
			t.undo:set(tier, "enabled", true)
			local shown = items:BuildEvent(info, 2)
			shown.key = "VERIFY_ITEM_EVENT"
			ctx.link = shown.link
			ctx.published = G_RLF.PublicStream:Publish(shown)
			-- A quality the frame has turned off: still published, never a row.
			info.itemQuality = G_RLF.ItemQualEnum.Legendary
			t.undo:set(features().itemLoot.itemQualitySettings[info.itemQuality], "enabled", false)
			local hidden = items:BuildEvent(info, 1)
			hidden.key = "VERIFY_ITEM_FILTERED"
			ctx.filteredPublished = G_RLF.PublicStream:Publish(hidden)
		end)
	end, function(ctx)
		t:isTrue(ctx.loaded, "Item events: the test item loaded")
		t:isTrue(ctx.published, "Item events: the event is published")
		t:isTrue(ctx.filteredPublished, "Item events: an event a frame filters out is still published")
		local row = mainFrame():GetRow("VERIFY_ITEM_EVENT")
		t:isTrue(row, "Item events: the row is on screen")
		if row then
			t:check(row.amount, 2, "Item events: the row holds the event's quantity")
			t:check(row.link, ctx.link, "Item events: the row keeps the event's link")
		end
		t:check(mainFrame():GetRow("VERIFY_ITEM_FILTERED"), nil, "Item events: the filtered quality has no row")
	end)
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
local function setQualityShown(t, quality, shown)
	for id, frame in pairs(G_RLF.db.global.frames) do
		local itemLoot = frame.features and frame.features.itemLoot
		if itemLoot and (not shown or id == MAIN) then
			t.undo:set(itemLoot.itemQualitySettings[quality], "enabled", shown)
		end
	end
end

--- Settings the item steps rely on, and stand-ins that keep the made-up loot silent and out of
--- the junk summary. What was asked of them is recorded in ctx.sounds and ctx.summaries.
local function itemStage(t, ctx)
	G_RLF.LootDisplay:HideLoot()
	ctx.sounds, ctx.summaries = {}, {}
	t.undo:set(G_RLF.SoundService, "PlaySound", function(_, sound)
		if sound == VERIFY_SOUND then
			table.insert(ctx.sounds, sound)
		end
		return true
	end)
	local summaries = G_RLF.RLF:GetModule(G_RLF.FeatureModule.Summaries)
	t.undo:set(summaries, "OnItemLooted", function(_, _, itemId, quality, key)
		table.insert(ctx.summaries, { itemId = itemId, quality = quality, key = key })
	end)
	local itemLoot = features().itemLoot
	t.undo:set(itemLoot, "enableIcon", true)
	t.undo:set(itemLoot, "ignoreItemIds", {})
	t.undo:set(itemLoot, "pricesForSellableItems", G_RLF.PricesEnum.Vendor)
	t.undo:set(itemLoot, "plainTextPrices", false)
	t.undo:set(itemLoot, "plainTextPricesColored", false)
	t.undo:set(G_RLF.db.global.misc, "hideAllIcons", false)
	t.undo:set(G_RLF.db.global.misc, "showBagBankCounts", false)
	t.undo:set(styling(), "enabledSecondaryRowText", true)
	t.undo:set(styling(), "enableTopLeftIconText", true)
end

--- Run a scenario on real items. Skipped, not failed, where the client does not load them.
---@param t LibGameTestContext
---@param name string
---@param itemIds number[]
---@param setup fun(ctx: table, items: RLF_ItemLoot, ...: RLF_ItemInfo)
---@param verifyFn fun(ctx: table, ...: RLF_ItemInfo): table?
local function itemScenario(t, name, itemIds, setup, verifyFn)
	local items = G_RLF.RLF:GetModule(G_RLF.FeatureModule.ItemLoot) --[[@as RLF_ItemLoot]]
	if not items:IsEnabled() or not features().itemLoot.enabled then
		t:skip(name, "Item Loot is not on the main frame")
		t:done()
		return
	end
	runScenario(t, name, 3.5, function(ctx)
		itemStage(t, ctx)
		local infos = {}
		local function load(index)
			if index > #itemIds then
				ctx.infos = infos
				local ok, err = pcall(setup, ctx, items, unpack(infos))
				ctx.ready = ok
				if not ok then
					t:check(false, true, name .. ": setup failed: " .. tostring(err))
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
			t:skip(name, "the test items did not load on this client")
		elseif ctx.ready then
			return verifyFn(ctx, unpack(ctx.infos))
		end
	end)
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
local function verifyItemMerge(t)
	itemScenario(t, "Item merge", { CLOTH_ID }, function(ctx, items, info)
		setQualityShown(t, info.itemQuality, true)
		t.undo:set(features().itemLoot, "itemCountTextEnabled", true)
		t.undo:set(items.itemLootApi, "GetItemCount", function()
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
		t:isTrue(row, "Item merge: the row is on screen")
		if not row then
			return
		end
		t:check(mainFrame():getNumberOfRows(), 1, "Item merge: both loots share one row")
		t:check(row.link, info.itemLink, "Item merge: the row has the item's link")
		t:check(row.amount, 3, "Item merge: the quantities add up")
		t:check(shownText(row.AmountText), "x3", "Item merge: the amount suffix")
		t:isTrue(uncolored(shownText(row.ItemCountText)):find("7", 1, true), "Item merge: the item count is shown")
		if (info.sellPrice or 0) <= 0 then
			t:skip("Item merge: price", "the item does not sell on this client")
			return
		end
		t:isTrue(coinsShown(row), "Item merge: the second line shows price coins")
		local coins = row._secondaryCoinData or {}
		t:check(
			(coins[1] or 0) * 10000 + (coins[2] or 0) * 100 + (coins[3] or 0),
			info.sellPrice * 3,
			"Item merge: the coins price the whole stack"
		)
	end)
end

--- Gear shows its item level on the icon and its type on the second line; with plain-text
--- prices a sellable item shows its price as text instead of coins.
local function verifyItemGearAndPlainPrices(t)
	itemScenario(t, "Item gear and plain prices", { SWORD_ID, CLOTH_ID }, function(_, items, sword, cloth)
		setQualityShown(t, sword.itemQuality, true)
		setQualityShown(t, cloth.itemQuality, true)
		t.undo:set(features().itemLoot, "plainTextPrices", true)
		lootChat(items, sword.itemLink, 1)
		lootChat(items, cloth.itemLink, 2)
	end, function(_, sword, cloth)
		local gear = mainFrame():GetRow(sword.itemLink)
		t:isTrue(gear, "Item gear: the row is on screen")
		if gear then
			t:check(shownText(gear.Icon.topLeftText), tostring(sword.itemLevel), "Item gear: item level on the icon")
			local text = gear.secondaryText or ""
			t:isTrue(
				text:find(sword.itemSubType, 1, true) or text:find(_G[sword.itemEquipLoc] or "?", 1, true),
				"Item gear: the second line names the equipment type: " .. text
			)
			t:check(coinsShown(gear), false, "Item gear: no price coins")
		end
		local goods = mainFrame():GetRow(cloth.itemLink)
		t:isTrue(goods, "Plain prices: the row is on screen")
		if not goods then
			return
		end
		if (cloth.sellPrice or 0) <= 0 then
			t:skip("Plain prices", "the item does not sell on this client")
			return
		end
		local copper = (cloth.sellPrice * 2) % 100 .. G_RLF.WoWAPI.ItemLoot.GetCopperAmountSymbol()
		local text = goods.secondaryText or ""
		t:isTrue(text:find(copper, 1, true), "Plain prices: the stack's price as text: " .. text)
		t:check(coinsShown(goods), false, "Plain prices: no price coins")
	end)
end

--- With the quest color override on, only the displayed text is recolored: the row keeps the
--- item's own link, which is what hovering and shift-clicking use.
local function verifyItemQuestColor(t)
	local color = { 0, 1, 0.5, 1 }
	itemScenario(t, "Item quest color", { questStarterItemId() }, function(ctx, items, info)
		ctx.isQuestItem = info:IsQuestItem()
		if not ctx.isQuestItem then
			return
		end
		setQualityShown(t, info.itemQuality, true)
		t.undo:set(features().itemLoot.textStyleOverrides, "quest", { enabled = true, color = color })
		lootChat(items, info.itemLink, 1)
	end, function(ctx, info)
		if not ctx.isQuestItem then
			t:skip("Item quest color", "the test item is not a quest item on this client")
			return
		end
		local row = mainFrame():GetRow(info.itemLink)
		t:isTrue(row, "Item quest color: the row is on screen")
		if not row then
			return
		end
		local hex = G_RLF:RGBAToHexFormat(unpack(color))
		t:isTrue((row.rawPrimaryText or ""):find(hex, 1, true), "Item quest color: the displayed text is recolored")
		t:check(row.link, info.itemLink, "Item quest color: the row keeps the item's own link")
	end)
end

--- An upgrade's second line goes from the replaced item's level to the new one's.
local function verifyItemUpgrade(t)
	itemScenario(t, "Item upgrade", { SWORD_ID, SHIELD_ID }, function(_, items, old, new)
		setQualityShown(t, new.itemQuality, true)
		lootChat(items, new.itemLink, 1, old.itemLink)
	end, function(_, old, new)
		if old.itemLevel == new.itemLevel then
			t:skip("Item upgrade", "the two test items share an item level on this client")
			return
		end
		local row = mainFrame():GetRow("UPGRADE_" .. new.itemLink)
		t:isTrue(row, "Item upgrade: the row is on screen")
		if not row then
			return
		end
		-- Colors aside, the line reads "<old level> --> <new level>".
		local text = uncolored(row.secondaryText)
		t:isTrue(
			text:find(old.itemLevel .. " --> " .. new.itemLevel, 1, true),
			"Item upgrade: the second line shows the level change: " .. text
		)
	end)
end

--- Loot a made-up legendary with a legendary item sound set.
local function lootSoundItem(t, items, info)
	info.itemQuality = G_RLF.ItemQualEnum.Legendary
	t.undo:set(features().itemLoot.sounds, "legendary", { enabled = true, sound = VERIFY_SOUND })
	items:OnItemReadyToShow(info, 1)
end

--- A shown item asks for its sound exactly once.
local function verifyItemSoundShown(t)
	itemScenario(t, "Item sound, shown", { SWORD_ID }, function(_, items, info)
		setQualityShown(t, G_RLF.ItemQualEnum.Legendary, true)
		lootSoundItem(t, items, info)
	end, function(ctx, info)
		t:isTrue(mainFrame():GetRow(info.itemLink), "Item sound: the row is on screen")
		t:check(#ctx.sounds, 1, "Item sound: requested exactly once for a shown item")
	end)
end

--- A quality every frame hides: no row and no sound, but Summaries still hears of the item.
local function verifyItemFiltered(t)
	itemScenario(t, "Item filtered everywhere", { SWORD_ID }, function(_, items, info)
		-- Undone last: the module state follows the setting, so it is updated after the setting is back.
		onUndo(t, function()
			G_RLF.DbAccessor:UpdateFeatureModuleState("summaries")
		end)
		t.undo:set(features().summaries, "enabled", true)
		G_RLF.DbAccessor:UpdateFeatureModuleState("summaries")
		setQualityShown(t, G_RLF.ItemQualEnum.Legendary, false)
		lootSoundItem(t, items, info)
	end, function(ctx, info)
		for id in pairs(G_RLF.db.global.frames) do
			local frame = G_RLF.LootDisplay:GetFrame(id)
			if frame then
				t:check(frame:GetRow(info.itemLink), nil, "Item filtered: no row on frame " .. id)
			end
		end
		t:check(#ctx.sounds, 0, "Item filtered: no sound")
		local told = ctx.summaries[1] or {}
		t:check(#ctx.summaries, 1, "Item filtered: Summaries is told once")
		t:check(told.itemId, info.itemId, "Item filtered: Summaries gets the item")
		t:check(told.key, info.itemLink, "Item filtered: Summaries gets the row key")
	end)
end

--- Test mode's item rows ask for no sound, even for an item that has one.
local function verifyItemTestModeSilent(t)
	itemScenario(t, "Item test mode", { SWORD_ID }, function(_, _, info)
		setQualityShown(t, G_RLF.ItemQualEnum.Legendary, true)
		info.itemQuality = G_RLF.ItemQualEnum.Legendary
		t.undo:set(features().itemLoot.sounds, "legendary", { enabled = true, sound = VERIFY_SOUND })
		TestMode:ItemElement(info, 1):Show(info.itemName, info.itemQuality)
	end, function(ctx, info)
		t:isTrue(mainFrame():GetRow(info.itemLink), "Item test mode: the row is on screen")
		t:check(#ctx.sounds, 0, "Item test mode: no sound requested")
	end)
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

--- A temporary copy of the main frame with every feature off, above it. Destroyed again when
--- the step ends, after the settings changed from here on are put back.
---@param t LibGameTestContext
---@return integer frameId
---@return table frame Its saved settings
local function temporaryFrame(t)
	G_RLF.LootDisplay:HideLoot()
	destroyLeftoverTempFrames()
	local frames = G_RLF.db.global.frames
	local id = 9000
	while rawget(frames, id) do
		id = id + 1
	end
	local frame = deepCopy(frames[MAIN])
	frame.name = "RLF Verify" -- nocheck
	frame[TEMP_FRAME_MARKER] = true
	for _, feature in pairs(frame.features) do
		feature.enabled = false
	end
	frame.positioning.yOffset = (frame.positioning.yOffset or 0) + 300
	frames[id] = frame
	onUndo(t, function()
		G_RLF.LootDisplay:DestroyFrame(id)
	end)
	G_RLF.LootDisplay:InitFrame(id)
	return id, frame
end

--- Money on the main frame and on a temporary second frame, and on no other, with settings
--- that make the two look different.
---@param t LibGameTestContext
---@return integer frameId The temporary frame
local function moneyOnTwoFrames(t)
	local secondId, second = temporaryFrame(t)
	for id, frame in pairs(G_RLF.db.global.frames) do
		if id ~= MAIN and id ~= secondId and frame.features and frame.features.money then
			t.undo:set(frame.features.money, "enabled", false)
		end
	end

	local plain = second.features.money
	plain.enabled = true
	plain.plainTextMoney = true
	plain.accountantMode = true
	plain.enableIcon = false
	plain.showMoneyTotal = false
	plain.onlyIncome = false

	local main = features().money
	t.undo:set(main, "plainTextMoney", false)
	t.undo:set(main, "accountantMode", false)
	t.undo:set(main, "enableIcon", true)
	t.undo:set(main, "showMoneyTotal", true)
	t.undo:set(main, "onlyIncome", false)
	t.undo:set(main, "overrideMoneyLootSound", false)
	t.undo:set(G_RLF.db.global.misc, "hideAllIcons", false)
	t.undo:set(styling(), "enabledSecondaryRowText", true)
	return secondId
end

--- Run a step that needs Money on the main frame.
---@param t LibGameTestContext
---@param name string
---@param delay number
---@param setup fun(ctx: table, money: RLF_Money)
---@param verifyFn fun(ctx: table): table?
local function moneyScenario(t, name, delay, setup, verifyFn)
	local money = G_RLF.RLF:GetModule(G_RLF.FeatureModule.Money) --[[@as RLF_Money]]
	if not money:IsEnabled() or not features().money.enabled then
		t:skip(name, "Money is not on the main frame")
		t:done()
		return
	end
	runScenario(t, name, delay, function(ctx)
		ctx.secondId = moneyOnTwoFrames(t)
		setup(ctx, money)
	end, verifyFn)
end

local function coinDisplayShown(row)
	return row.CoinDisplay ~= nil and row.CoinDisplay:IsShown()
end

--- Stand-ins that keep made-up money silent, recording what was asked in ctx.sounds and ctx.mutes.
local function recordMoneySounds(t, ctx)
	ctx.sounds, ctx.mutes = {}, 0
	t.undo:set(G_RLF.SoundService, "PlaySound", function(_, sound)
		table.insert(ctx.sounds, sound)
		return true
	end)
	t.undo:set(G_RLF.SoundService, "BeginMoneyLootMute", function()
		ctx.mutes = ctx.mutes + 1
	end)
end

--- A function that hands Money a made-up wallet change through its own event handler.
---@param t LibGameTestContext
---@param money RLF_Money
---@return fun(copper: number)
local function walletChanger(t, money)
	local api = money.moneyApi
	-- High enough that spending never takes the made-up wallet under zero.
	local wallet = api.GetMoney() + 100000
	t.undo:set(money, "startingMoney", money.startingMoney)
	return function(copper)
		local getMoney = api.GetMoney
		money.startingMoney = wallet
		api.GetMoney = function()
			return wallet + copper
		end
		local ok, err = pcall(money.PLAYER_MONEY, money, "PLAYER_MONEY")
		api.GetMoney = getMoney
		assert(ok, err)
	end
end

--- Each frame renders money with its own settings: coins, icon and wallet total on the main
--- frame; plain text, no icon and accountant parentheses on the other. Only the second frame
--- has the sound override, which still plays once and still mutes the game's coin sound.
local function verifyMoneyPerFrame(t)
	moneyScenario(t, "Money per frame", 2, function(ctx, money)
		recordMoneySounds(t, ctx)
		local second = G_RLF.db.global.frames[ctx.secondId].features.money
		second.overrideMoneyLootSound = true
		second.moneyLootSound = VERIFY_SOUND
		money:LOOT_OPENED()
		ctx.change = walletChanger(t, money)
		ctx.change(12345)
	end, function(ctx)
		local main = mainFrame():GetRow("MONEY_LOOT")
		local other = G_RLF.LootDisplay:GetFrame(ctx.secondId):GetRow("MONEY_LOOT")
		t:isTrue(main, "Money per frame: the main frame has the row")
		t:isTrue(other, "Money per frame: the second frame has the row")
		t:check(ctx.mutes, 1, "Money per frame: the second frame's override mutes the coin sound")
		t:check(#ctx.sounds, 1, "Money per frame: the override is requested once")
		t:check(ctx.sounds[1], VERIFY_SOUND, "Money per frame: it is the second frame's sound")
		if not (main and other) then
			return
		end
		local copper = "45" .. G_RLF.WoWAPI.Money.GetCopperAmountSymbol()
		t:check(coinDisplayShown(main), true, "Money per frame: coins on the main frame")
		t:check(coinDisplayShown(other), false, "Money per frame: no coins on the plain text frame")
		t:isTrue(
			uncolored(other.rawPrimaryText):find(copper, 1, true),
			"Money per frame: the second frame writes the amount: " .. tostring(other.rawPrimaryText)
		)
		t:isTrue(main.icon, "Money per frame: an icon on the main frame")
		t:check(other.icon, nil, "Money per frame: no icon on the second frame")
		t:isTrue(main.secondaryText, "Money per frame: the wallet total on the main frame")
		t:check(other.secondaryText, nil, "Money per frame: no wallet total on the second frame")
		ctx.change(-20000)
		return {
			delay = 1,
			verify = function()
				t:check(main.amount, -7655, "Money per frame: the main frame's total")
				t:check(other.amount, -7655, "Money per frame: the second frame's total")
				t:check(shownText(main.AmountText), "", "Money per frame: no parentheses on the main frame")
				t:check(shownText(other.AmountText), ")", "Money per frame: the second frame closes the parenthesis")
				t:isTrue(
					uncolored(other.rawPrimaryText):sub(1, 1) == "(",
					"Money per frame: the second frame opens the parenthesis: " .. tostring(other.rawPrimaryText)
				)
			end,
		}
	end)
end

--- The options preview: one Money row on each frame, in that frame's format.
local function verifyMoneyPreview(t)
	moneyScenario(t, "Money preview", 1.5, function()
		-- Only Money on the main frame, so a short feed cannot leave its preview row queued.
		for key, feature in pairs(features()) do
			if key ~= "money" then
				t.undo:set(feature, "enabled", false)
			end
		end
		-- Added last, so undone first: the preview must be off before the frame is destroyed.
		onUndo(t, function()
			G_RLF.LootDisplay:HideSampleRows()
		end)
		G_RLF.LootDisplay:ShowSampleRows()
	end, function(ctx)
		local main = mainFrame():GetRow("sample_money_loot")
		local other = G_RLF.LootDisplay:GetFrame(ctx.secondId):GetRow("sample_money_loot")
		t:isTrue(main, "Money preview: the main frame has the row")
		t:isTrue(other, "Money preview: the second frame has the row")
		if not (main and other) then
			return
		end
		t:check(main.amount, 12345, "Money preview: the main frame's row was filled once")
		t:check(other.amount, 12345, "Money preview: the second frame's row was filled once")
		t:check(coinDisplayShown(main), true, "Money preview: coins on the main frame")
		t:check(coinDisplayShown(other), false, "Money preview: no coins with plain text")
		t:check(coinsShown(other), false, "Money preview: no wallet coins with the total off")
	end)
end

--- With the override on both frames, the lower-numbered frame's sound plays, once. An override
--- on a frame that does not show Money mutes nothing.
local function verifyMoneyTwoOverrides(t)
	moneyScenario(t, "Money sounds", 2, function(ctx, money)
		recordMoneySounds(t, ctx)
		local main = features().money
		t.undo:set(main, "overrideMoneyLootSound", true)
		t.undo:set(main, "moneyLootSound", VERIFY_SOUND)
		local second = G_RLF.db.global.frames[ctx.secondId].features.money
		second.overrideMoneyLootSound = true
		second.moneyLootSound = VERIFY_SOUND .. "_SECOND"
		walletChanger(t, money)(12345)
	end, function(ctx)
		t:check(#ctx.sounds, 1, "Money sounds: one request with two overriding frames")
		t:check(ctx.sounds[1], VERIFY_SOUND, "Money sounds: it is the lower-numbered frame's sound")
		local money = G_RLF.RLF:GetModule(G_RLF.FeatureModule.Money) --[[@as RLF_Money]]
		features().money.overrideMoneyLootSound = false
		G_RLF.db.global.frames[ctx.secondId].features.money.enabled = false
		ctx.mutes = 0
		money:LOOT_OPENED()
		t:check(ctx.mutes, 0, "Money sounds: no mute when no frame showing Money has the override")
	end)
end

--- Preview rows of modules other than Money: each goes to the frame it was built for. A module
--- not scoped to its frame would fill each row once per frame, so the amounts would add up.
local function verifyPreviewRouting(t)
	local name = "Preview routing" -- nocheck
	local function module(featureName)
		local found = G_RLF.RLF:GetModule(G_RLF.FeatureModule[featureName])
		return found and found:IsEnabled()
	end
	local other
	if module("Experience") then
		other = { feature = "experience", key = "sample_xp", amount = 1500 }
	elseif module("Currency") then
		other = { feature = "currency", key = "sample_currency", amount = 50 }
	end
	if not (module("ItemLoot") and module("Money") and other) then
		t:skip(name, "needs Item Loot, Money, and Experience or Currency")
		t:done()
		return
	end
	runScenario(t, name, 1.5, function(ctx)
		local secondId, second = temporaryFrame(t)
		ctx.secondId = secondId
		-- Money is on the main frame only; the other two are on both.
		local onMain = { itemLoot = true, money = true, [other.feature] = true }
		for key, feature in pairs(features()) do
			t.undo:set(feature, "enabled", onMain[key] or false)
		end
		second.features.itemLoot.enabled = true
		second.features[other.feature].enabled = true
		-- Added last, so undone first: the preview must be off before the frame is destroyed.
		onUndo(t, function()
			G_RLF.LootDisplay:HideSampleRows()
		end)
		G_RLF.LootDisplay:ShowSampleRows()
	end, function(ctx)
		local second = G_RLF.LootDisplay:GetFrame(ctx.secondId)
		for label, frame in pairs({ main = mainFrame(), second = second }) do
			local item = frame:GetRow("sample_item_loot")
			t:check(item and item.amount, 2, name .. ": the " .. label .. " frame's item row was filled once")
			local row = frame:GetRow(other.key)
			t:check(
				row and row.amount,
				other.amount,
				name .. ": the " .. label .. " frame's " .. other.feature .. " row was filled once"
			)
		end
		t:isTrue(mainFrame():GetRow("sample_money_loot"), name .. ": the main frame has the Money row")
		t:check(
			second:GetRow("sample_money_loot"),
			nil,
			name .. ": a module off on the second frame has no preview row there"
		)
	end)
end

-- ── Item Loot per frame ──────────────────────────────────────────────────────

--- Item Loot on the main frame and on a temporary second frame, and on no other. The main frame
--- shows the icon, price coins and the item count; the second differs per step.
---@param t LibGameTestContext
---@return integer frameId The temporary frame
---@return table itemLoot Its Item Loot settings
---@return table styles Its styling
local function itemLootOnTwoFrames(t)
	local secondId, second = temporaryFrame(t)
	for id, frame in pairs(G_RLF.db.global.frames) do
		if id ~= MAIN and id ~= secondId and frame.features and frame.features.itemLoot then
			t.undo:set(frame.features.itemLoot, "enabled", false)
		end
	end
	local main = features().itemLoot
	t.undo:set(main, "itemCountTextEnabled", true)
	t.undo:set(main, "junkIndicator", { enabled = false, corner = G_RLF.HighlightCorner.BOTTOMRIGHT })
	t.undo:set(styling(), "fontSize", 10)
	t.undo:set(styling(), "secondaryFontSize", 8)

	local itemLoot = second.features.itemLoot
	-- The main frame's settings as the stage set them, not as the player saved them.
	for key, value in pairs(main) do
		itemLoot[key] = deepCopy(value)
	end
	itemLoot.enabled = true
	second.styling.enabledSecondaryRowText = true
	return secondId, itemLoot, second.styling
end

--- Show every quality's rows on both frames.
local function showQualityOnBoth(t, quality, second)
	setQualityShown(t, quality, true)
	second.itemQualitySettings[quality].enabled = true
end

--- One looted item, two looks: icon, price coins and no junk coin on the main frame; no icon,
--- the price as text, no item count and a junk coin setting on the other.
local function verifyItemPerFrame(t)
	local name = "Item per frame" -- nocheck
	itemScenario(t, name, { CLOTH_ID }, function(ctx, items, info)
		local secondId, second = itemLootOnTwoFrames(t)
		ctx.secondId = secondId
		second.plainTextPrices = true
		second.itemCountTextEnabled = false
		second.enableIcon = false
		t.undo:set(items.itemLootApi, "GetItemCount", function()
			return 7
		end)
		showQualityOnBoth(t, info.itemQuality, second)
		items:OnItemReadyToShow(info, 2)
	end, function(ctx, info)
		local main = mainFrame():GetRow(info.itemLink)
		local other = G_RLF.LootDisplay:GetFrame(ctx.secondId):GetRow(info.itemLink)
		t:isTrue(main, name .. ": the main frame has the row")
		t:isTrue(other, name .. ": the second frame has the row")
		if not (main and other) then
			return
		end
		t:isTrue(main.icon, name .. ": an icon on the main frame")
		t:check(other.icon, nil, name .. ": no icon on the second frame")
		t:isTrue(uncolored(shownText(main.ItemCountText)):find("7", 1, true), name .. ": a count on the main frame")
		t:check(shownText(other.ItemCountText), "", name .. ": no count on the second frame")
		if (info.sellPrice or 0) <= 0 then
			t:skip(name .. ": price", "the item does not sell on this client")
			return
		end
		t:check(coinsShown(main), true, name .. ": price coins on the main frame")
		t:check(coinsShown(other), false, name .. ": no price coins on the plain text frame")
		local copper = (info.sellPrice * 2) % 100 .. G_RLF.WoWAPI.ItemLoot.GetCopperAmountSymbol()
		t:isTrue(
			uncolored(other.secondaryText):find(copper, 1, true),
			name .. ": the second frame writes the price: " .. tostring(other.secondaryText)
		)
	end)
end

--- The price icon and the bag count icons are sized from the font of the frame they are on.
local function verifyItemFontSizes(t)
	local name = "Item font sizes" -- nocheck
	itemScenario(t, name, { CLOTH_ID }, function(ctx, items, info)
		local secondId, second, secondStyling = itemLootOnTwoFrames(t)
		ctx.secondId = secondId
		secondStyling.fontSize = 18
		secondStyling.secondaryFontSize = 16
		t.undo:set(G_RLF.db.global.misc, "showBagBankCounts", true)
		t.undo:set(items.itemLootApi, "GetItemCount", function()
			return 7
		end)
		showQualityOnBoth(t, info.itemQuality, second)
		items:OnItemReadyToShow(info, 1)
	end, function(ctx, info)
		local main = mainFrame():GetRow(info.itemLink)
		local other = G_RLF.LootDisplay:GetFrame(ctx.secondId):GetRow(info.itemLink)
		t:isTrue(main and other, name .. ": both frames have the row")
		if not (main and other) then
			return
		end
		local mainCount, otherCount = shownText(main.ItemCountText), shownText(other.ItemCountText)
		t:isTrue(mainCount:find(":14:14|t", 1, true), name .. ": bag icon follows the main font: " .. mainCount)
		t:isTrue(otherCount:find(":22:22|t", 1, true), name .. ": bag icon follows the second font: " .. otherCount)
		if (info.sellPrice or 0) <= 0 then
			t:skip(name .. ": price icon", "the item does not sell on this client")
			return
		end
		local coefficient = G_RLF.AtlasIconCoefficients[features().itemLoot.vendorIconTexture] or 1
		local mainCoins, otherCoins = main._secondaryCoinData or {}, other._secondaryCoinData or {}
		t:check(mainCoins[5], 8 * coefficient, name .. ": price icon follows the main secondary font")
		t:check(otherCoins[5], 16 * coefficient, name .. ": price icon follows the second secondary font")
	end)
end

--- A junk coin on the second frame only.
local function verifyItemJunkCoinPerFrame(t)
	local name = "Item junk coin per frame" -- nocheck
	itemScenario(t, name, { CLOTH_ID }, function(ctx, items, info)
		local secondId, second = itemLootOnTwoFrames(t)
		ctx.secondId = secondId
		second.junkIndicator = { enabled = true, corner = G_RLF.HighlightCorner.BOTTOMRIGHT }
		info.itemQuality = G_RLF.ItemQualEnum.Poor
		showQualityOnBoth(t, info.itemQuality, second)
		items:OnItemReadyToShow(info, 1)
	end, function(ctx, info)
		local main = mainFrame():GetRow(info.itemLink)
		local other = G_RLF.LootDisplay:GetFrame(ctx.secondId):GetRow(info.itemLink)
		t:isTrue(main and other, name .. ": both frames have the row")
		if not (main and other) then
			return
		end
		t:isTrue(not (main.junkIndicatorIcon and main.junkIndicatorIcon:IsShown()), name .. ": none on the main frame")
		t:isTrue(other.junkIndicatorIcon and other.junkIndicatorIcon:IsShown(), name .. ": one on the second frame")
	end)
end

--- Only the second frame has an item sound: it plays, once. With one on both frames, the
--- lower-numbered frame's plays instead.
local function verifyItemSoundPerFrame(t)
	local name = "Item sound per frame" -- nocheck
	itemScenario(t, name, { SWORD_ID, SHIELD_ID }, function(ctx, items, sword, shield)
		local _, second = itemLootOnTwoFrames(t)
		local main = features().itemLoot.sounds
		t.undo:set(main, "legendary", { enabled = false, sound = "" })
		second.sounds.legendary = { enabled = true, sound = VERIFY_SOUND }
		showQualityOnBoth(t, G_RLF.ItemQualEnum.Legendary, second)
		sword.itemQuality = G_RLF.ItemQualEnum.Legendary
		items:OnItemReadyToShow(sword, 1)
		-- A row is delivered a frame later and its sound is read from the settings then, so
		-- change them only after the sword's is in.
		C_Timer.After(1.2, function()
			if ctx.closed then
				return
			end
			local ok, err = pcall(function()
				ctx.first = #ctx.sounds
				main.legendary = { enabled = true, sound = VERIFY_SOUND }
				second.sounds.legendary = { enabled = true, sound = VERIFY_SOUND .. "_SECOND" }
				shield.itemQuality = G_RLF.ItemQualEnum.Legendary
				items:OnItemReadyToShow(shield, 1)
			end)
			if not ok then
				t:check(false, true, name .. ": the second loot failed: " .. tostring(err))
			end
			ctx.secondSent = true
		end)
	end, function(ctx)
		local function checks()
			t:check(ctx.first, 1, name .. ": the second frame's sound is requested once")
			-- The stand-in records only VERIFY_SOUND, so the second frame's other sound adds nothing.
			t:check(#ctx.sounds, 2, name .. ": with two, the lower-numbered frame's sound is requested")
		end
		-- The second loot is sent after the items load, which can be late in the first wait.
		local function awaitSecond()
			if not ctx.secondSent then
				return { delay = 0.5, verify = awaitSecond }
			end
			return { delay = 1.2, verify = checks }
		end
		return awaitSecond()
	end)
end

--- The options preview: one Item Loot row on each frame, in that frame's format.
local function verifyItemPreview(t)
	local name = "Item preview" -- nocheck
	itemScenario(t, name, { CLOTH_ID }, function(ctx)
		local secondId, second = itemLootOnTwoFrames(t)
		ctx.secondId = secondId
		second.enableIcon = false
		second.itemCountTextEnabled = false
		-- Only Item Loot on the main frame, so a short feed cannot leave its preview row queued.
		for key, feature in pairs(features()) do
			if key ~= "itemLoot" then
				t.undo:set(feature, "enabled", false)
			end
		end
		-- Added last, so undone first: the preview must be off before the frame is destroyed.
		onUndo(t, function()
			G_RLF.LootDisplay:HideSampleRows()
		end)
		G_RLF.LootDisplay:ShowSampleRows()
	end, function(ctx)
		local main = mainFrame():GetRow("sample_item_loot")
		local other = G_RLF.LootDisplay:GetFrame(ctx.secondId):GetRow("sample_item_loot")
		t:isTrue(main, name .. ": the main frame has the row")
		t:isTrue(other, name .. ": the second frame has the row")
		if not (main and other) then
			return
		end
		t:check(main.amount, 2, name .. ": the main frame's row was filled once")
		t:isTrue(main.icon, name .. ": an icon on the main frame")
		t:check(other.icon, nil, name .. ": no icon on the second frame")
		t:isTrue(uncolored(shownText(main.ItemCountText)):find("14", 1, true), name .. ": a count on the main frame")
		t:check(shownText(other.ItemCountText), "", name .. ": no count on the second frame")
	end)
end

--- Not a timing pass or fail: notes how long delivering one item takes with one frame and with
--- two. Timed: building the element, the frames' filters, rendering for each frame and leasing its
--- row. Not timed: the row's layout, which runs a frame later.
local function verifyItemRenderTime(t)
	local name = "Item render time" -- nocheck
	local ROUNDS = 5
	itemScenario(t, name, { CLOTH_ID }, function(ctx, items, info)
		local secondId, second = itemLootOnTwoFrames(t)
		showQualityOnBoth(t, info.itemQuality, second)
		-- Added first, so undone last: show the history tab again once history is back on.
		onUndo(t, function()
			G_RLF.LootDisplay:RefreshLootHistory()
		end)
		-- Rows cleared between rounds have no text yet, so keep them out of loot history.
		for _, id in ipairs({ MAIN, secondId }) do
			t.undo:set(G_RLF.DbAccessor:LootHistory(id), "enabled", false)
		end
		-- Added last, so undone first: the last rows must be cleared while history is still off.
		onUndo(t, function()
			G_RLF.LootDisplay:HideLoot()
		end)
		local function measure(label)
			local total = 0
			for i = 1, ROUNDS do
				G_RLF.LootDisplay:HideLoot()
				local event = items:BuildEvent(info, 1)
				event.key = "VERIFY_TIMING_" .. label .. i
				local start = debugprofilestop()
				-- Consume would only schedule the delivery.
				G_RLF.LootDisplay:OnLootReady(nil, G_RLF.PublicEventRows:BuildElement(event))
				total = total + (debugprofilestop() - start)
			end
			return total / ROUNDS
		end
		second.enabled = false
		ctx.one = measure("one")
		second.enabled = true
		ctx.two = measure("two")
		ctx.rows = G_RLF.LootDisplay:GetFrame(secondId):getNumberOfRows()
	end, function(ctx)
		t:check(ctx.rows, 1, name .. ": the second frame took its row")
		t:note(("%s: %.2f ms on 1 frame, %.2f ms on 2 frames, without row layout (average of %d)"):format( -- nocheck
			name,
			ctx.one or 0,
			ctx.two or 0,
			ROUNDS
		))
	end)
end

-- ── Currency ─────────────────────────────────────────────────────────────────

--- No client has this currency, so made-up gains never merge with a real one.
local VERIFY_CURRENCY_ID = 999999
local ETHEREAL_STRANDS_ID = 3278

--- Run a step that needs Currency on the main frame.
---@param t LibGameTestContext
---@param name string
---@param delay number
---@param setup fun(ctx: table, currency: RLF_Currency)
---@param verifyFn fun(ctx: table): table?
local function currencyScenario(t, name, delay, setup, verifyFn)
	local currency = G_RLF.RLF:GetModule(G_RLF.FeatureModule.Currency) --[[@as RLF_Currency]]
	if not currency:IsSupported() then
		t:skip(name, "this client has no currencies")
		t:done()
		return
	end
	if not currency:IsEnabled() or not features().currency.enabled then
		t:skip(name, "Currency is not on the main frame")
		t:done()
		return
	end
	runScenario(t, name, delay, function(ctx)
		local main = features().currency
		t.undo:set(main, "enableIcon", true)
		t.undo:set(main, "currencyTotalTextEnabled", true)
		t.undo:set(main, "ignoreCurrencyIds", {})
		t.undo:set(main, "lowerThreshold", 0.7)
		t.undo:set(main, "upperThreshold", 0.9)
		t.undo:set(main, "lowestColor", { 1, 1, 1, 1 })
		t.undo:set(G_RLF.db.global.misc, "hideAllIcons", false)
		t.undo:set(styling(), "enabledSecondaryRowText", true)
		setup(ctx, currency)
	end, verifyFn)
end

local function currencyLink(id)
	return "|cff00aaff|Hcurrency:" .. id .. ":0|h[RLF Verify]|h|r" -- nocheck
end

--- Hand Currency a made-up gain through the event handler this client uses: 40 of 100 earned
--- and held. The made-up answers are in place only while the handler runs.
---@param currency RLF_Currency
---@param id integer
---@param quantity integer
local function gainCurrency(currency, id, quantity)
	local api = currency.currencyApi
	local link = currencyLink(id)
	local stubs = {
		GetCurrencyInfo = function()
			return {
				currencyID = id,
				name = "RLF Verify", -- nocheck
				description = "RLF Verify", -- nocheck
				iconFileID = 134400,
				quality = G_RLF.ItemQualEnum.Rare,
				quantity = 40,
				maxQuantity = 100,
				totalEarned = 40,
			}
		end,
		GetBasicCurrencyInfo = function()
			return { displayAmount = quantity }
		end,
		GetCurrencyLinkFromLib = function()
			return link
		end,
		GetCurrencyLinkFromGlobal = function()
			return link
		end,
	}
	local originals = {}
	for key, stub in pairs(stubs) do
		originals[key] = api[key]
		api[key] = stub
	end
	local ok, err = pcall(function()
		-- The same choice the module makes: chat messages before Battle for Azeroth.
		if not G_RLF:IsForever() and api.GetExpansionLevel() < G_RLF.Expansion.BFA then
			-- The client's own message, so its pattern is parsed too.
			local message = string.format(api.GetCurrencyGainedMultiplePattern(), link, quantity)
			currency:CHAT_MSG_CURRENCY("CHAT_MSG_CURRENCY", message)
		else
			currency:CURRENCY_DISPLAY_UPDATE("CURRENCY_DISPLAY_UPDATE", id, 40, quantity)
		end
	end)
	for key in pairs(stubs) do
		api[key] = originals[key]
	end
	assert(ok, err)
end

--- A currency gain is published and becomes a row; a second gain merges into it.
local function verifyCurrencyEvents(t)
	local key = "CURRENCY_" .. VERIFY_CURRENCY_ID
	currencyScenario(t, "Currency events", 2, function(ctx, currency)
		ctx.events = {}
		local owner = {}
		G_RLF.PublicAPI.RegisterCallback(owner, "Currency", function(_, event)
			if event.id == VERIFY_CURRENCY_ID then
				table.insert(ctx.events, event)
			end
		end)
		onUndo(t, function()
			G_RLF.PublicAPI.UnregisterCallback(owner, "Currency")
		end)
		ctx.currency = currency
		gainCurrency(currency, VERIFY_CURRENCY_ID, 5)
	end, function(ctx)
		t:check(#ctx.events, 1, "Currency events: the gain is published once")
		t:check(ctx.events[1] and ctx.events[1].quantity, 5, "Currency events: with the amount gained")
		local row = mainFrame():GetRow(key)
		t:isTrue(row, "Currency events: the row is on screen")
		if not row then
			return
		end
		t:check(row.amount, 5, "Currency events: the row holds the amount")
		t:check(shownText(row.AmountText), "x5", "Currency events: the amount is shown")
		t:isTrue(
			uncolored(row.rawPrimaryText):find("[RLF Verify]", 1, true), -- nocheck
			"Currency events: the row names the currency: " .. tostring(row.rawPrimaryText)
		)
		t:isTrue(
			uncolored(row.secondaryText):find("40 / 100", 1, true),
			"Currency events: progress toward the cap: " .. tostring(row.secondaryText)
		)
		t:isTrue(
			shownText(row.ItemCountText):find("40", 1, true),
			"Currency events: the amount held: " .. shownText(row.ItemCountText)
		)
		gainCurrency(ctx.currency, VERIFY_CURRENCY_ID, 3)
		return {
			delay = 1,
			verify = function()
				t:check(row.amount, 8, "Currency events: a second gain merges")
				t:check(shownText(row.AmountText), "x8", "Currency events: the merged amount is shown")
			end,
		}
	end)
end

--- Each frame renders a currency with its own settings and deny list: icon, amount held and cap
--- color on the main frame; none of the first two and another color on the second.
local function verifyCurrencyPerFrame(t)
	local key = "CURRENCY_" .. VERIFY_CURRENCY_ID
	local denied = VERIFY_CURRENCY_ID - 1
	currencyScenario(t, "Currency per frame", 2, function(ctx, currency)
		local secondId, second = temporaryFrame(t)
		ctx.secondId = secondId
		for id, frame in pairs(G_RLF.db.global.frames) do
			if id ~= MAIN and id ~= secondId and frame.features and frame.features.currency then
				t.undo:set(frame.features.currency, "enabled", false)
			end
		end
		local other = second.features.currency
		other.enabled = true
		other.enableIcon = false
		other.currencyTotalTextEnabled = false
		-- 40 of 100 is past both thresholds here, and under them on the main frame.
		other.lowerThreshold = 0.1
		other.upperThreshold = 0.2
		other.upperColor = { 0, 1, 0, 1 }
		other.ignoreCurrencyIds = { denied }
		gainCurrency(currency, VERIFY_CURRENCY_ID, 5)
		gainCurrency(currency, denied, 1)
	end, function(ctx)
		local secondFrame = G_RLF.LootDisplay:GetFrame(ctx.secondId)
		local main = mainFrame():GetRow(key)
		local other = secondFrame:GetRow(key)
		t:isTrue(main, "Currency per frame: the main frame has the row")
		t:isTrue(other, "Currency per frame: the second frame has the row")
		t:isTrue(mainFrame():GetRow("CURRENCY_" .. denied), "Currency per frame: the main frame shows both")
		t:check(
			secondFrame:GetRow("CURRENCY_" .. denied),
			nil,
			"Currency per frame: the second frame's deny list hides one"
		)
		if not (main and other) then
			return
		end
		t:isTrue(main.icon, "Currency per frame: an icon on the main frame")
		t:check(other.icon, nil, "Currency per frame: no icon on the second frame")
		t:isTrue(shownText(main.ItemCountText) ~= "", "Currency per frame: the amount held on the main frame")
		t:check(shownText(other.ItemCountText), "", "Currency per frame: no amount held on the second frame")
		local green = G_RLF:RGBAToHexFormat(0, 1, 0, 1)
		t:isTrue(
			(other.secondaryText or ""):find(green, 1, true),
			"Currency per frame: the second frame's cap color: " .. tostring(other.secondaryText)
		)
		t:check(
			(main.secondaryText or ""):find(green, 1, true),
			nil,
			"Currency per frame: the main frame keeps its own color"
		)
	end)
end

--- The options preview: one Currency row on each frame, with that frame's settings.
local function verifyCurrencyPreview(t)
	currencyScenario(t, "Currency preview", 1.5, function(ctx)
		local secondId, second = temporaryFrame(t)
		ctx.secondId = secondId
		second.features.currency.enabled = true
		second.features.currency.enableIcon = false
		second.features.currency.currencyTotalTextEnabled = false
		-- Only Currency on the main frame, so a short feed cannot leave its preview row queued.
		for key, feature in pairs(features()) do
			if key ~= "currency" then
				t.undo:set(feature, "enabled", false)
			end
		end
		-- Added last, so undone first: the preview must be off before the frame is destroyed.
		onUndo(t, function()
			G_RLF.LootDisplay:HideSampleRows()
		end)
		G_RLF.LootDisplay:ShowSampleRows()
	end, function(ctx)
		local main = mainFrame():GetRow("sample_currency")
		local other = G_RLF.LootDisplay:GetFrame(ctx.secondId):GetRow("sample_currency")
		t:isTrue(main, "Currency preview: the main frame has the row")
		t:isTrue(other, "Currency preview: the second frame has the row")
		if not (main and other) then
			return
		end
		t:check(main.amount, 50, "Currency preview: the main frame's row was filled once")
		t:check(other.amount, 50, "Currency preview: the second frame's row was filled once")
		t:isTrue(main.icon, "Currency preview: an icon on the main frame")
		t:check(other.icon, nil, "Currency preview: no icon on the second frame")
		t:isTrue(shownText(main.ItemCountText) ~= "", "Currency preview: the amount held on the main frame")
		t:check(shownText(other.ItemCountText), "", "Currency preview: no amount held on the second frame")
	end)
end

--- Ethereal Strands rows open the cloak tree on click. The tree itself is stood in for.
local function verifyCurrencyClick(t)
	local name = "Currency click" -- nocheck
	if not G_RLF:IsRetail() or G_RLF:IsForever() then
		t:skip(name, "Ethereal Strands is Retail only")
		t:done()
		return
	end
	currencyScenario(t, name, 2, function(ctx, currency)
		ctx.opened = 0
		t.undo:set(currency.currencyApi, "GenericTraitToggle", function()
			ctx.opened = ctx.opened + 1
		end)
		gainCurrency(currency, ETHEREAL_STRANDS_ID, 1)
	end, function(ctx)
		local row = mainFrame():GetRow("CURRENCY_" .. ETHEREAL_STRANDS_ID)
		t:isTrue(row, name .. ": the row is on screen")
		if not row then
			return
		end
		t:isTrue(row.isCustomLink and row.customBehavior, name .. ": the row has its own click")
		t:isTrue(
			(row.secondaryText or ""):find(G_RLF.L["ClickToOpenCloakTree"], 1, true),
			name .. ": the row says what a click does"
		)
		t.undo:set(row, "IsInteractionAllowed", function()
			return true
		end)
		local onClick = row.ClickableButton:GetScript("OnMouseUp")
		t:isTrue(onClick, name .. ": the row takes clicks")
		if onClick then
			onClick(row.ClickableButton, "LeftButton")
			t:check(ctx.opened, 1, name .. ": a left click opens the tree")
		end
	end)
end

-- ── Experience ───────────────────────────────────────────────────────────────

--- Run a step that needs Experience on the main frame.
---@param t LibGameTestContext
---@param name string
---@param delay number
---@param setup fun(ctx: table, xp: RLF_Experience)
---@param verifyFn fun(ctx: table): table?
local function experienceScenario(t, name, delay, setup, verifyFn)
	local xp = G_RLF.RLF:GetModule(G_RLF.FeatureModule.Experience) --[[@as RLF_Experience]]
	if not xp:IsEnabled() or not features().experience.enabled then
		t:skip(name, "Experience is not on the main frame")
		t:done()
		return
	end
	runScenario(t, name, delay, function(ctx)
		local main = features().experience
		t.undo:set(main, "enableIcon", true)
		t.undo:set(main, "showCurrentLevel", true)
		t.undo:set(main, "experienceTextColor", { 1, 0, 1, 0.8 })
		t.undo:set(G_RLF.db.global.misc, "hideAllIcons", false)
		t.undo:set(styling(), "enabledSecondaryRowText", true)
		setup(ctx, xp)
	end, verifyFn)
end

--- Hand Experience a made-up gain through its event handler: the player is made to be at
--- level 7 with 300 of 1000 XP after it. The made-up answers are in place only while the
--- handler runs, and the module takes the player's real values again afterwards.
---@param xp RLF_Experience
---@param quantity integer
local function gainExperience(xp, quantity)
	local api = xp.xpApi
	local originals = { UnitXP = api.UnitXP, UnitXPMax = api.UnitXPMax, UnitLevel = api.UnitLevel }
	api.UnitLevel = function()
		return 7
	end
	api.UnitXPMax = function()
		return 1000
	end
	-- The handler works from the gap to the module's last values, so start from there.
	api.UnitXP = function()
		return 300 - quantity
	end
	xp:PLAYER_ENTERING_WORLD("PLAYER_ENTERING_WORLD")
	api.UnitXP = function()
		return 300
	end
	local ok, err = pcall(xp.PLAYER_XP_UPDATE, xp, "PLAYER_XP_UPDATE", "player")
	for key, original in pairs(originals) do
		api[key] = original
	end
	xp:PLAYER_ENTERING_WORLD("PLAYER_ENTERING_WORLD")
	assert(ok, err)
end

--- An XP gain is published and becomes a row; a second gain merges into it.
local function verifyExperienceEvents(t)
	experienceScenario(t, "Experience events", 2, function(ctx, xp)
		ctx.events = {}
		local owner = {}
		G_RLF.PublicAPI.RegisterCallback(owner, "Experience", function(_, event)
			table.insert(ctx.events, event)
		end)
		onUndo(t, function()
			G_RLF.PublicAPI.UnregisterCallback(owner, "Experience")
		end)
		ctx.xp = xp
		gainExperience(xp, 100)
	end, function(ctx)
		t:check(#ctx.events, 1, "Experience events: the gain is published once")
		t:check(ctx.events[1] and ctx.events[1].quantity, 100, "Experience events: with the amount gained")
		t:check(ctx.events[1] and ctx.events[1].experience.level, 7, "Experience events: with the player's level")
		local row = mainFrame():GetRow("EXPERIENCE")
		t:isTrue(row, "Experience events: the row is on screen")
		if not row then
			return
		end
		t:check(row.amount, 100, "Experience events: the row holds the amount")
		t:isTrue(
			uncolored(row.rawPrimaryText):find("100 " .. G_RLF.L["XP"], 1, true),
			"Experience events: the amount gained: " .. tostring(row.rawPrimaryText)
		)
		t:isTrue(
			uncolored(row.secondaryText):find("30.00%", 1, true),
			"Experience events: progress through the level: " .. tostring(row.secondaryText)
		)
		t:isTrue(
			shownText(row.ItemCountText):find("7", 1, true),
			"Experience events: the player's level: " .. shownText(row.ItemCountText)
		)
		gainExperience(ctx.xp, 50)
		return {
			delay = 1,
			verify = function()
				t:check(row.amount, 150, "Experience events: a second gain merges")
				t:isTrue(
					uncolored(row.rawPrimaryText):find("150 " .. G_RLF.L["XP"], 1, true),
					"Experience events: the merged amount is shown: " .. tostring(row.rawPrimaryText)
				)
			end,
		}
	end)
end

--- Each frame renders XP with its own settings: icon, level and color on the main frame; none
--- of the first two and another color on the second.
local function verifyExperiencePerFrame(t)
	experienceScenario(t, "Experience per frame", 2, function(ctx, xp)
		local secondId, second = temporaryFrame(t)
		ctx.secondId = secondId
		for id, frame in pairs(G_RLF.db.global.frames) do
			if id ~= MAIN and id ~= secondId and frame.features and frame.features.experience then
				t.undo:set(frame.features.experience, "enabled", false)
			end
		end
		local other = second.features.experience
		other.enabled = true
		other.enableIcon = false
		other.showCurrentLevel = false
		other.experienceTextColor = { 0, 1, 0, 1 }
		gainExperience(xp, 100)
	end, function(ctx)
		local secondFrame = G_RLF.LootDisplay:GetFrame(ctx.secondId)
		local main = mainFrame():GetRow("EXPERIENCE")
		local other = secondFrame:GetRow("EXPERIENCE")
		t:isTrue(main, "Experience per frame: the main frame has the row")
		t:isTrue(other, "Experience per frame: the second frame has the row")
		if not (main and other) then
			return
		end
		t:isTrue(main.icon, "Experience per frame: an icon on the main frame")
		t:check(other.icon, nil, "Experience per frame: no icon on the second frame")
		t:isTrue(shownText(main.ItemCountText) ~= "", "Experience per frame: the level on the main frame")
		t:check(shownText(other.ItemCountText), "", "Experience per frame: no level on the second frame")
		local green = G_RLF:RGBAToHexFormat(0, 1, 0, 1)
		t:isTrue(
			(other.rawPrimaryText or ""):find(green, 1, true),
			"Experience per frame: the second frame's color: " .. tostring(other.rawPrimaryText)
		)
		t:check(
			(main.rawPrimaryText or ""):find(green, 1, true),
			nil,
			"Experience per frame: the main frame keeps its own color"
		)
	end)
end

--- The options preview: one Experience row on each frame, with that frame's settings.
local function verifyExperiencePreview(t)
	experienceScenario(t, "Experience preview", 1.5, function(ctx)
		local secondId, second = temporaryFrame(t)
		ctx.secondId = secondId
		second.features.experience.enabled = true
		second.features.experience.enableIcon = false
		second.features.experience.showCurrentLevel = false
		-- Only Experience on the main frame, so a short feed cannot leave its preview row queued.
		for key, feature in pairs(features()) do
			if key ~= "experience" then
				t.undo:set(feature, "enabled", false)
			end
		end
		-- Added last, so undone first: the preview must be off before the frame is destroyed.
		onUndo(t, function()
			G_RLF.LootDisplay:HideSampleRows()
		end)
		G_RLF.LootDisplay:ShowSampleRows()
	end, function(ctx)
		local main = mainFrame():GetRow("sample_xp")
		local other = G_RLF.LootDisplay:GetFrame(ctx.secondId):GetRow("sample_xp")
		t:isTrue(main, "Experience preview: the main frame has the row")
		t:isTrue(other, "Experience preview: the second frame has the row")
		if not (main and other) then
			return
		end
		t:check(main.amount, 1500, "Experience preview: the main frame's row was filled once")
		t:check(other.amount, 1500, "Experience preview: the second frame's row was filled once")
		t:isTrue(main.icon, "Experience preview: an icon on the main frame")
		t:check(other.icon, nil, "Experience preview: no icon on the second frame")
		t:isTrue(shownText(main.ItemCountText) ~= "", "Experience preview: the level on the main frame")
		t:check(shownText(other.ItemCountText), "", "Experience preview: no level on the second frame")
	end)
end

-- ── Travel Points ────────────────────────────────────────────────────────────

--- Run a step that needs Travel Points on the main frame.
---@param t LibGameTestContext
---@param name string
---@param delay number
---@param setup fun(ctx: table, tp: RLF_TravelPoints)
---@param verifyFn fun(ctx: table): table?
local function travelPointsScenario(t, name, delay, setup, verifyFn)
	local tp = G_RLF.RLF:GetModule(G_RLF.FeatureModule.TravelPoints) --[[@as RLF_TravelPoints]]
	if not tp:IsSupported() then
		t:skip(name, "this client has no Traveler's Log")
		t:done()
		return
	end
	if not tp:IsEnabled() or not features().travelPoints.enabled then
		t:skip(name, "Travel Points is not on the main frame")
		t:done()
		return
	end
	runScenario(t, name, delay, function(ctx)
		local main = features().travelPoints
		t.undo:set(main, "enableIcon", true)
		t.undo:set(main, "textColor", { 1, 0.988, 0.498, 1 })
		t.undo:set(G_RLF.db.global.misc, "hideAllIcons", false)
		t.undo:set(styling(), "enabledSecondaryRowText", true)
		setup(ctx, tp)
	end, verifyFn)
end

--- Hand Travel Points a made-up completed activity through its event handler: 20 points, with
--- 10 earned already, of a 150 point goal. The made-up answers are in place only while the
--- handler runs.
---@param tp RLF_TravelPoints
---@param points integer
local function completeActivity(tp, points)
	local api = tp.travelPointsApi
	local activityId = 999999 -- no client has this activity
	local stubs = {
		GetPerksActivityInfo = function()
			return { thresholdContributionAmount = points }
		end,
		GetPerksActivitiesInfo = function()
			return {
				activities = {
					{ ID = 1, completed = true, thresholdContributionAmount = 10 },
					{ ID = activityId, completed = false, thresholdContributionAmount = points },
				},
				thresholds = { { requiredContributionAmount = 150 } },
			}
		end,
	}
	local originals = {}
	for key, stub in pairs(stubs) do
		originals[key] = api[key]
		api[key] = stub
	end
	local ok, err = pcall(tp.PERKS_ACTIVITY_COMPLETED, tp, "PERKS_ACTIVITY_COMPLETED", activityId)
	for key in pairs(stubs) do
		api[key] = originals[key]
	end
	assert(ok, err)
end

--- Points earned are published and become a row; a second activity merges into it.
local function verifyTravelPointsEvents(t)
	travelPointsScenario(t, "Travel Points events", 2, function(ctx, tp)
		ctx.events = {}
		local owner = {}
		G_RLF.PublicAPI.RegisterCallback(owner, "TravelPoints", function(_, event)
			table.insert(ctx.events, event)
		end)
		onUndo(t, function()
			G_RLF.PublicAPI.UnregisterCallback(owner, "TravelPoints")
		end)
		ctx.tp = tp
		completeActivity(tp, 20)
	end, function(ctx)
		t:check(#ctx.events, 1, "Travel Points events: the points are published once")
		t:check(ctx.events[1] and ctx.events[1].quantity, 20, "Travel Points events: with the points earned")
		local row = mainFrame():GetRow("TRAVELPOINTS")
		t:isTrue(row, "Travel Points events: the row is on screen")
		if not row then
			return
		end
		t:check(row.amount, 20, "Travel Points events: the row holds the points")
		t:isTrue(
			uncolored(row.rawPrimaryText):find("+ 20", 1, true),
			"Travel Points events: the points earned: " .. tostring(row.rawPrimaryText)
		)
		t:isTrue(
			uncolored(row.secondaryText):find("30/150", 1, true),
			"Travel Points events: progress toward the goal: " .. tostring(row.secondaryText)
		)
		completeActivity(ctx.tp, 5)
		return {
			delay = 1,
			verify = function()
				t:check(row.amount, 25, "Travel Points events: a second activity merges")
				t:isTrue(
					uncolored(row.rawPrimaryText):find("+ 25", 1, true),
					"Travel Points events: the merged points are shown: " .. tostring(row.rawPrimaryText)
				)
			end,
		}
	end)
end

--- Each frame renders Travel Points with its own settings: icon and color on the main frame,
--- no icon and another color on the second.
local function verifyTravelPointsPerFrame(t)
	travelPointsScenario(t, "Travel Points per frame", 2, function(ctx, tp)
		local secondId, second = temporaryFrame(t)
		ctx.secondId = secondId
		for id, frame in pairs(G_RLF.db.global.frames) do
			if id ~= MAIN and id ~= secondId and frame.features and frame.features.travelPoints then
				t.undo:set(frame.features.travelPoints, "enabled", false)
			end
		end
		local other = second.features.travelPoints
		other.enabled = true
		other.enableIcon = false
		other.textColor = { 0, 1, 0, 1 }
		completeActivity(tp, 20)
	end, function(ctx)
		local secondFrame = G_RLF.LootDisplay:GetFrame(ctx.secondId)
		local main = mainFrame():GetRow("TRAVELPOINTS")
		local other = secondFrame:GetRow("TRAVELPOINTS")
		t:isTrue(main, "Travel Points per frame: the main frame has the row")
		t:isTrue(other, "Travel Points per frame: the second frame has the row")
		if not (main and other) then
			return
		end
		t:isTrue(main.icon, "Travel Points per frame: an icon on the main frame")
		t:check(other.icon, nil, "Travel Points per frame: no icon on the second frame")
		local green = G_RLF:RGBAToHexFormat(0, 1, 0, 1)
		t:isTrue(
			(other.secondaryText or ""):find(green, 1, true),
			"Travel Points per frame: the second frame's color: " .. tostring(other.secondaryText)
		)
		t:check(
			(main.secondaryText or ""):find(green, 1, true),
			nil,
			"Travel Points per frame: the main frame keeps its own color"
		)
	end)
end

--- The options preview: one Travel Points row on each frame, with that frame's settings.
local function verifyTravelPointsPreview(t)
	travelPointsScenario(t, "Travel Points preview", 1.5, function(ctx)
		local secondId, second = temporaryFrame(t)
		ctx.secondId = secondId
		second.features.travelPoints.enabled = true
		second.features.travelPoints.enableIcon = false
		-- Only Travel Points on the main frame, so a short feed cannot leave its preview row queued.
		for key, feature in pairs(features()) do
			if key ~= "travelPoints" then
				t.undo:set(feature, "enabled", false)
			end
		end
		-- Added last, so undone first: the preview must be off before the frame is destroyed.
		onUndo(t, function()
			G_RLF.LootDisplay:HideSampleRows()
		end)
		G_RLF.LootDisplay:ShowSampleRows()
	end, function(ctx)
		local main = mainFrame():GetRow("sample_travel_points")
		local other = G_RLF.LootDisplay:GetFrame(ctx.secondId):GetRow("sample_travel_points")
		t:isTrue(main, "Travel Points preview: the main frame has the row")
		t:isTrue(other, "Travel Points preview: the second frame has the row")
		if not (main and other) then
			return
		end
		t:check(main.amount, 500, "Travel Points preview: the main frame's row was filled once")
		t:check(other.amount, 500, "Travel Points preview: the second frame's row was filled once")
		t:isTrue(main.icon, "Travel Points preview: an icon on the main frame")
		t:check(other.icon, nil, "Travel Points preview: no icon on the second frame")
	end)
end

-- ── The steps ────────────────────────────────────────────────────────────────

--- Register a step. Every step starts with no rows on screen.
--- `core` always runs. `recent` marks the checks written for the release being verified: a plain
--- /rlf verify runs core plus recent, and when that release ships its checks lose `recent` and
--- stay available under their area tags and `all`.
---@param name string
---@param tags string[]
---@param run fun(t: LibGameTestContext)
---@param opts? { sync?: boolean, timeout?: number } A step lasts until `t:done()` unless `sync`
local function step(name, tags, run, opts)
	opts = opts or {}
	verify:Step({
		name = name,
		tags = tags,
		async = not opts.sync,
		timeout = opts.timeout,
		run = function(t)
			G_RLF.LootDisplay:HideLoot()
			run(t)
		end,
	})
end

--- Wait for the existing suites and probes, which do their own recording.
local function existing(name, start, wait)
	step(name, { "core" }, function(t)
		start()
		C_Timer.After(wait, function()
			t:done()
		end)
	end)
end

existing("Integration test", function() -- nocheck
	TestMode:IntegrationTest()
end, 3.5)
existing("Config test", function() -- nocheck
	TestMode:ConfigTest()
end, 5)
existing("Item probe", function() -- nocheck
	TestMode:DebugProbe()
end, 3)
step("Test rows, then the edge audit", { "core" }, function(t) -- nocheck
	TestMode:FireTestRows()
	C_Timer.After(5, function()
		TestMode:AuditRowEdges()
		C_Timer.After(1, function()
			t:done()
		end)
	end)
end, { timeout = 20 })
step("Options render", { "core" }, verifyOptionsRender) -- nocheck
step("Highlight styles and corner indicators", { "highlights" }, verifyHighlightRows) -- nocheck
step("Junk coin", { "highlights" }, verifyJunkCoin) -- nocheck
step("Quest item and quest starter highlights", { "highlights" }, verifyQuestHighlights) -- nocheck
step("Summaries", { "rows" }, verifySummaries) -- nocheck
step("Keep rows until dismissed", { "rows" }, verifyKeepRows) -- nocheck
step("Secondary text on the same line", { "text" }, verifyInlineSecondaryText) -- nocheck
step("Icon skin Square", { "icons" }, function(t) -- nocheck
	verifyIconSkin(G_RLF.IconSkin.SQUARE, t)
end)
step("Icon skin EllesmereUI", { "icons" }, function(t) -- nocheck
	verifyIconSkin(G_RLF.IconSkin.ELLESMERE, t)
end)
step("Icon skin off", { "icons" }, verifyIconSkinOff) -- nocheck
step("Party Loot minimum quality", { "party" }, verifyPartyLootFilter, { sync = true }) -- nocheck
step("Item events", { "items" }, verifyItemEvents) -- nocheck
step("Item merge", { "items" }, verifyItemMerge) -- nocheck
step("Item gear and plain prices", { "items" }, verifyItemGearAndPlainPrices) -- nocheck
step("Item quest color", { "items" }, verifyItemQuestColor) -- nocheck
step("Item upgrade", { "items" }, verifyItemUpgrade) -- nocheck
step("Item sound, shown", { "items" }, verifyItemSoundShown) -- nocheck
step("Item filtered everywhere", { "items" }, verifyItemFiltered) -- nocheck
step("Item test mode sound", { "items" }, verifyItemTestModeSilent) -- nocheck
step("Money events", { "money" }, verifyMoneyEvents) -- nocheck
step("Money per frame", { "money" }, verifyMoneyPerFrame) -- nocheck
step("Money preview", { "money" }, verifyMoneyPreview) -- nocheck
step("Money sound with two overrides", { "money" }, verifyMoneyTwoOverrides) -- nocheck
step("Preview rows stay on their own frame", { "rows" }, verifyPreviewRouting) -- nocheck
step("Item per frame", { "items" }, verifyItemPerFrame) -- nocheck
step("Item font sizes per frame", { "items" }, verifyItemFontSizes) -- nocheck
step("Item junk coin per frame", { "items" }, verifyItemJunkCoinPerFrame) -- nocheck
step("Item sound per frame", { "items" }, verifyItemSoundPerFrame) -- nocheck
step("Item preview", { "items" }, verifyItemPreview) -- nocheck
step("Item render time", { "items" }, verifyItemRenderTime) -- nocheck
step("Currency events", { "currency" }, verifyCurrencyEvents) -- nocheck
step("Currency per frame", { "currency" }, verifyCurrencyPerFrame) -- nocheck
step("Currency preview", { "currency" }, verifyCurrencyPreview) -- nocheck
step("Currency click", { "currency" }, verifyCurrencyClick) -- nocheck
step("Experience events", { "experience" }, verifyExperienceEvents) -- nocheck
step("Experience per frame", { "experience" }, verifyExperiencePerFrame) -- nocheck
step("Experience preview", { "experience" }, verifyExperiencePreview) -- nocheck
step("Travel Points events", { "travelpoints", "recent" }, verifyTravelPointsEvents) -- nocheck
step("Travel Points per frame", { "travelpoints", "recent" }, verifyTravelPointsPerFrame) -- nocheck
step("Travel Points preview", { "travelpoints", "recent" }, verifyTravelPointsPreview) -- nocheck
step("Money sound controls", { "sound" }, verifySoundControls, { sync = true }) -- nocheck

-- ── Running them ─────────────────────────────────────────────────────────────

--- Check this build on the client it is running on, with nobody playing. Ends by asking for a click
--- on Reload, which saves the results to disk, unless `noreload` is among the words.
--- With no words it runs core and recent; `all` runs every step; any other words are tags (see
--- `list`) and pick the steps beside core.
---@param args? string
function TestMode:VerifyAll(args)
	local words, has, named = {}, {}, false
	for word in (args or ""):lower():gmatch("%S+") do
		table.insert(words, word)
		has[word] = true
		named = named or (word ~= "all" and word ~= "list" and word ~= "noreload")
	end
	if has.list then
		G_RLF:Print("Verify steps (name [tags]). A plain /rlf verify runs core and recent.") -- nocheck
		verify:Run(words)
		return
	end
	if not self.integrationTestReady then
		verify.store:Note(SUITE, "Verify: the loot display is not ready yet; try again in a moment") -- nocheck
		return
	end
	-- NewVerify picks only the tags it is given; core runs beside them here.
	local asked = { unpack(words) }
	if named then
		table.insert(asked, "core")
	end
	if not verify:Run(asked) then
		return
	end
	local selection = verify.selection
	selection.words = words
	local _, _, _, interface = GetBuildInfo()
	verify.store:Note(
		SUITE,
		("Verify on %s, interface %s, Forever: %s, project %s, Vendor addon: %s"):format( -- nocheck
			tostring(G_RLF.addonVersion),
			tostring(interface),
			tostring(G_RLF:IsForever()),
			tostring(WOW_PROJECT_ID),
			tostring(G_RLF.WoWAPI.Summaries.IsVendorAvailable())
		)
	)
	G_RLF:Print( -- nocheck
		("Verify started (%d of %d steps); it takes up to a minute, then asks you to click Reload."):format( -- nocheck
			#verify.steps - #selection.notRun,
			#verify.steps
		)
	)
end

--@end-alpha@
