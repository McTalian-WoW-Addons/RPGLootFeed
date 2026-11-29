---@type string, table
local addonName, ns = ...

---@class G_RLF
local G_RLF = ns

---@class RLF_LootRollRowMixin
---@field rollID number|nil
---@field _rolled boolean
---@field _rollButtons table[]
---@field _rollDropInfo table|nil
---@field _rollResultsSignature string|nil
---@field _rollTimerFrame Frame|nil
---@field _resolved boolean|nil
RLF_LootRollRowMixin = {}

local BUTTON_GAP = 4
local PADDING_RIGHT = 8
-- Above the row's text layout frames and ClickableButton (which sit 1-2 levels over the
-- row), below the 10-level gap between neighbouring rows.
local ROLL_BUTTON_LEVEL_OFFSET = 5
local DEFAULT_RESULTS_DISPLAY_SECONDS = 60

--- Atlas name suffix table matching Blizzard's loot roll button textures.
local ROLL_BUTTON_ATLAS = {
	[LOOT_ROLL_TYPE_NEED] = { base = "lootroll-toast-icon-need" },
	[LOOT_ROLL_TYPE_GREED] = { base = "lootroll-toast-icon-greed" },
	[LOOT_ROLL_TYPE_PASS] = { base = "lootroll-toast-icon-pass" },
	[4] = { base = "lootroll-toast-icon-transmog" }, -- Transmog
}

--- Button textures for clients without the roll button atlases (Classic Era). Same art
--- Blizzard's own roll frame uses there. Transmog and Disenchant have no such texture.
local ROLL_BUTTON_TEXTURE = {
	[LOOT_ROLL_TYPE_NEED] = "Interface\\Buttons\\UI-GroupLoot-Dice-",
	[LOOT_ROLL_TYPE_GREED] = "Interface\\Buttons\\UI-GroupLoot-Coin-",
	[LOOT_ROLL_TYPE_PASS] = "Interface\\Buttons\\UI-GroupLoot-Pass-",
}
local ROLL_BUTTON_TEXTURE_STATE = { up = "Up", down = "Down", highlight = "Highlight" }

--- What to draw on a roll button: the atlas when this client has it, else the classic
--- texture, else nil (the caller draws a text-and-backdrop button). Never returns an
--- atlas the client lacks, which would draw nothing.
---@param id number
---@return { apply: fun(tex: Texture, state: "up"|"down"|"highlight") }|nil
function RLF_LootRollRowMixin:_ResolveButtonArt(id)
	local atlasInfo = ROLL_BUTTON_ATLAS[id]
	if atlasInfo and G_RLF.WoWAPI.LootRolls.HasAtlas(atlasInfo.base .. "-up") then
		return {
			apply = function(tex, state)
				tex:SetAtlas(atlasInfo.base .. "-" .. state, TextureKitConstants.IgnoreAtlasSize)
			end,
		}
	end
	local base = ROLL_BUTTON_TEXTURE[id]
	if base then
		return {
			apply = function(tex, state)
				tex:SetTexture(base .. ROLL_BUTTON_TEXTURE_STATE[state])
			end,
		}
	end
	return nil
end

--- Resolves a player class's color through the LootRolls WoWAPI adapter
--- rather than indexing the global RAID_CLASS_COLORS table directly, mirroring
--- PartyLoot's expansion-gated GetClassColor/GetRaidClassColor split.
---@param className string|nil
---@return table|nil
local function _GetClassColor(className)
	if not className then
		return nil
	end
	if G_RLF.WoWAPI.LootRolls.GetExpansionLevel() >= G_RLF.Expansion.BFA then
		return G_RLF.WoWAPI.LootRolls.GetClassColor(className)
	end
	return G_RLF.WoWAPI.LootRolls.GetRaidClassColor(className)
end

---@return table?
function RLF_LootRollRowMixin:_GetLootRollsConfig()
	local frameConfig = G_RLF.db.global.frames[self.frameType]
	return frameConfig and frameConfig.features and frameConfig.features.lootRolls
end

--- A Loot Rolls option for this row's frame, or `default` when it is unset.
---@param key string
---@param default any
---@return any
function RLF_LootRollRowMixin:_Opt(key, default)
	local cfg = self:_GetLootRollsConfig()
	local value = cfg and cfg[key]
	if value == nil then
		return default
	end
	return value
end

--- Does this row show the Need/Greed/Pass action buttons? Off means a results-only
--- row (issue #641); Blizzard's own roll window is then left alone.
---@return boolean
function RLF_LootRollRowMixin:ShowsRollButtons()
	return self:_Opt("showRollButtons", true) ~= false
end

local DEFAULT_WIN_COLOR = { 0, 1, 0, 1 }
--- 176/255, which formats as |cffb0b0b0.
local DEFAULT_MUTED_COLOR = { 0.6903, 0.6903, 0.6903, 1 }

--- The chat color escape for a Loot Rolls color option, e.g. "|cff00ff00".
---@param key string
---@param default number[]
---@return string
local function _ColorCode(self, key, default)
	local c = self:_Opt(key, default)
	return ("|c%02x%02x%02x%02x"):format(
		math.floor((c[4] or 1) * 255),
		math.floor(c[1] * 255),
		math.floor(c[2] * 255),
		math.floor(c[3] * 255)
	)
end

---@return number
function RLF_LootRollRowMixin:_GetButtonSize()
	local cfg = self:_GetLootRollsConfig()
	return cfg and cfg.buttonSize or 18
end

---@return number
function RLF_LootRollRowMixin:_GetResultsDisplaySeconds()
	local cfg = self:_GetLootRollsConfig()
	return cfg and cfg.resultsDisplaySeconds or DEFAULT_RESULTS_DISPLAY_SECONDS
end

--- Let the Blizzard roll frame override re-check whether this roll's window
--- should be concealed now that a feed row appeared or went away.
local function refreshBlizzardRollFrames()
	local override = G_RLF.RLF:GetModule(G_RLF.BlizzModule.LootRollFrames, true)
	if override then
		override:Refresh()
	end
end

---@param label string
---@param id number
---@param enabled boolean
---@param reason number|nil
---@return Button
function RLF_LootRollRowMixin:_CreateRollButton(label, id, enabled, reason)
	local btnSize = self:_GetButtonSize()
	local btn = CreateFrame("Button", nil, self)
	btn:SetSize(btnSize, btnSize)
	btn:SetMotionScriptsWhileDisabled(true)

	local art = self:_ResolveButtonArt(id)

	local nt = btn:CreateTexture(nil, "BACKGROUND")
	if art then
		art.apply(nt, "up")
	end
	nt:SetAllPoints()
	btn:SetNormalTexture(nt)

	local pt = btn:CreateTexture(nil, "BACKGROUND")
	if art then
		art.apply(pt, "down")
	end
	pt:SetAllPoints()
	btn:SetPushedTexture(pt)

	local ht = btn:CreateTexture(nil, "HIGHLIGHT")
	if art then
		art.apply(ht, "highlight")
	end
	ht:SetAllPoints()
	ht:SetBlendMode("ADD")
	btn:SetHighlightTexture(ht)

	if not art then
		btn:SetBackdrop({
			bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
			insets = { left = 1, right = 1, top = 1, bottom = 1 },
		})
		btn:SetBackdropColor(0.2, 0.2, 0.2, 0.9)
		local txt = btn:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
		txt:SetText(label)
		txt:SetPoint("CENTER")
		txt:SetTextColor(1, 1, 1)
	end

	btn:SetScript("OnEnter", function()
		if not self:IsInteractionAllowed("rollButtons") then
			return
		end
		GameTooltip:SetOwner(btn, "ANCHOR_RIGHT")
		GameTooltip_SetTitle(GameTooltip, label)
		if reason then
			local reasonText = _G["LOOT_ROLL_INELIGIBLE_REASON" .. reason]
			if reasonText then
				GameTooltip:AddLine(reasonText, RED_FONT_COLOR.r, RED_FONT_COLOR.g, RED_FONT_COLOR.b, true)
			end
		end
		GameTooltip:Show()
	end)
	btn:SetScript("OnLeave", function()
		if not self:IsInteractionAllowed("rollButtons") then
			return
		end
		GameTooltip:Hide()
	end)

	btn:SetScript("OnClick", function()
		if not self:IsInteractionAllowed("rollButtons") then
			return
		end
		RollOnLoot(self.rollID, id)
		self:OnRollCast(label, id)
	end)

	if not enabled then
		btn:Disable()
		btn:SetAlpha(0.45)
	end

	return btn
end

--- Keep the roll buttons above the row's own children.  The row's text layout
--- frames and ClickableButton are children of the row too, so left at the default
--- level the buttons share their level and the text can draw over (and swallow
--- clicks meant for) them.  Rows are re-leveled constantly (see
--- LootDisplayRowMixin:UpdatePosition), so this is re-applied on every level change.
function RLF_LootRollRowMixin:_RaiseRollButtons()
	if not self._rollButtons then
		return
	end
	local level = self:GetFrameLevel() + ROLL_BUTTON_LEVEL_OFFSET
	for _, btn in ipairs(self._rollButtons) do
		btn:SetFrameLevel(level)
	end
end

--- Re-raise the roll buttons whenever this row's frame level changes.  Installed
--- once per row object; pooled rows keep the wrapper, and _RaiseRollButtons is a
--- no-op once the buttons are gone.
function RLF_LootRollRowMixin:_TrackRowFrameLevel()
	if self._trackingFrameLevel then
		return
	end
	self._trackingFrameLevel = true
	local setFrameLevel = self.SetFrameLevel
	self.SetFrameLevel = function(row, level)
		setFrameLevel(row, level)
		row:_RaiseRollButtons()
	end
end

function RLF_LootRollRowMixin:_LayoutRollButtons()
	if not self._rollButtons or #self._rollButtons == 0 then
		return
	end

	self:_RaiseRollButtons()

	local btnSize = self:_GetButtonSize()
	local gap = self:_Opt("buttonGap", BUTTON_GAP)
	local padding = self:_Opt("buttonPadding", PADDING_RIGHT)
	local count = #self._rollButtons
	for i = count, 1, -1 do
		local btn = self._rollButtons[i]
		btn:ClearAllPoints()
		btn:SetPoint("RIGHT", self, "RIGHT", -(count - i) * (btnSize + gap) - padding, 0)
		btn:Show()
	end
end

--- Start the timer bar counting down the roll's remaining time.
--- START_LOOT_ROLL's rollTime and GetLootRollTimeLeft are both milliseconds
--- (Blizzard's GroupLootFrame feeds them straight into a StatusBar together);
--- the timer bar takes seconds.
---@param rollDurationMs number Total roll duration in ms (from element.rollDuration)
function RLF_LootRollRowMixin:_SetupRollTimerBar(rollDurationMs)
	if not self.TimerBar then
		return
	end

	local remainingMs = (self.rollID and G_RLF.WoWAPI.LootRolls.GetLootRollTimeLeft(self.rollID)) or rollDurationMs
	if not remainingMs or remainingMs <= 0 then
		return
	end

	self:StartTimerBar(remainingMs / 1000)
	self._rollTimerBarActive = true
end

function RLF_LootRollRowMixin:OnCancelRoll()
	-- Timer bar is managed by per-stage setup; no action needed here.
end

--- Transition to resolved results row. Enables normal row behaviors:
--- auto-hide (per-frame results display time), hover pause, right-click dismiss.
function RLF_LootRollRowMixin:OnRollResolved()
	if self._resolved then
		return
	end
	self._resolved = true

	-- Clear roll-row flag so normal hover/exit/right-click behaviors work
	self._isLootRollRow = false

	self.showForSeconds = self:_GetResultsDisplaySeconds()
	self.hasElementFadeOverride = true
	self:StyleExitAnimation()
	self:ResetFadeOut()

	G_RLF:LogDebug(("OnRollResolved rollID=%s"):format(tostring(self.rollID or "?")), addonName, "LootRolls")
end

--- Helper: set ItemCountText and reflow primary line layout.
--- Without LayoutPrimaryLine, ItemCountText overlaps PrimaryText.
---@param text string
local function _ShowRollText(self, text)
	-- Any text write invalidates SetRollResults' unchanged-results shortcut.
	self._rollResultsSignature = nil
	self.ItemCountText:SetText(text)
	self.ItemCountText:Show()
	self:LayoutPrimaryLine()
end

--- Roll-type icons by loot history state (0/1 Need, 2 Transmog, 3 Greed, 5 Pass,
--- 6 Disenchant). The button textures exist on every flavor; the Transmog atlas on
--- Retail and WoW Forever, the only places Transmog rolls exist.
---@class RLF_RollIconSpec
local ROLL_ICON_SPECS = {
	[0] = { texture = "Interface\\Buttons\\UI-GroupLoot-Dice-Up" },
	[1] = { texture = "Interface\\Buttons\\UI-GroupLoot-Dice-Up" },
	[2] = { atlas = "lootroll-toast-icon-transmog-up" },
	[3] = { texture = "Interface\\Buttons\\UI-GroupLoot-Coin-Up" },
	[5] = { texture = "Interface\\Buttons\\UI-GroupLoot-Pass-Up" },
	[6] = { texture = "Interface\\Buttons\\UI-GroupLoot-DE-Up" },
}

--- Inline icon markup for a roll's loot history state, or "" when it has none.
---@param state number
---@param size number
---@return string
local function _RollIconMarkup(state, size)
	local spec = ROLL_ICON_SPECS[state]
	if not spec then
		return ""
	end
	if spec.atlas then
		return ("|A:%s:%d:%d|a"):format(spec.atlas, size, size)
	end
	return ("|T%s:%d:%d|t"):format(spec.texture, size, size)
end

---@class RLF_RollTooltipIcons
local ROLL_TOOLTIP_ICONS = {}
for state in pairs(ROLL_ICON_SPECS) do
	ROLL_TOOLTIP_ICONS[state] = _RollIconMarkup(state, 16)
end

--- LOOT_ITEM_ROLL_WON reports a roll type (1 Need, 2 Greed, 3 Disenchant, 4 Transmog);
--- icons are keyed by loot history state.
local ROLL_TYPE_TO_STATE = { [1] = 1, [2] = 3, [3] = 6, [4] = 2 }

--- Size of the inline roll icon on a compact result: a little taller than the row's font.
---@return number
local function _CompactIconSize(self)
	local stylingDb = G_RLF.DbAccessor:Styling(self.frameType)
	return (stylingDb.fontSize or 10) + 4
end

--- Is the secondary text line enabled for this row's frame?
---@return boolean
local function _SecondaryEnabled(self)
	local stylingDb = G_RLF.DbAccessor:Styling(self.frameType)
	return stylingDb.enabledSecondaryRowText and true or false
end

--- Show text on the secondary line (with the roll-details tooltip) and reflow the row.
---@param text string
local function _ShowRollSecondary(self, text)
	local stylingDb = G_RLF.DbAccessor:Styling(self.frameType)
	local sizingDb = G_RLF.DbAccessor:Sizing(self.frameType)
	self.secondaryText = text
	self.SecondaryText:SetText(text)
	self.SecondaryText:Show()
	local spacing = (stylingDb.rowTextSpacing or 0) == 0 and (sizingDb.iconSize / 4) or stylingDb.rowTextSpacing
	self:_LayoutRowLines(
		stylingDb.textAlignment,
		stylingDb.textAlignment ~= G_RLF.TextAlignment.RIGHT,
		sizingDb.padding,
		spacing
	)
	self.SecondaryLineLayout:Show()
	self:LayoutSecondaryLine()
	self:_SetupRollTooltip()
end

--- Hide the secondary line and re-center the primary line.
local function _HideRollSecondary(self)
	local stylingDb = G_RLF.DbAccessor:Styling(self.frameType)
	local sizingDb = G_RLF.DbAccessor:Sizing(self.frameType)
	self.secondaryText = nil
	self.SecondaryText:Hide()
	self.SecondaryLineLayout:Hide()
	local spacing = (stylingDb.rowTextSpacing or 0) == 0 and (sizingDb.iconSize / 4) or stylingDb.rowTextSpacing
	self:_LayoutRowLines(
		stylingDb.textAlignment,
		stylingDb.textAlignment ~= G_RLF.TextAlignment.RIGHT,
		sizingDb.padding,
		spacing
	)
end

--- Handle MAIN_SPEC_NEED_ROLL — show local player's need roll result.
---@param roll number
---@param isWinning boolean
function RLF_LootRollRowMixin:OnMainSpecNeedRoll(roll, isWinning)
	if self._rolled then
		local color = isWinning and _ColorCode(self, "winColor", DEFAULT_WIN_COLOR)
			or _ColorCode(self, "mutedColor", DEFAULT_MUTED_COLOR)
		if self:_Opt("showRollNumbers", true) then
			_ShowRollText(self, ("%s%s (%d)|r"):format(color, NEED, roll))
		else
			_ShowRollText(self, ("%s%s|r"):format(color, NEED))
		end
	end
end

--- Handle LOOT_ITEM_ROLL_WON — update row to show win state.
---@param rollType number
---@param roll number
---@param isUpgraded? boolean
function RLF_LootRollRowMixin:OnRollWon(rollType, roll, isUpgraded)
	local rollTypeNames = {
		[1] = NEED,
		[2] = GREED,
		[3] = ROLL_DISENCHANT,
		[4] = TRANSMOGRIFICATION,
	}
	local typeName = rollTypeNames[rollType] or ""
	local upgradeText = isUpgraded and G_RLF.L["RollUpgraded"] or ""
	local wonText
	if self:_Opt("compactWinners", false) then
		local icon = _RollIconMarkup(ROLL_TYPE_TO_STATE[rollType], _CompactIconSize(self))
		icon = icon ~= "" and (" " .. icon) or ""
		local number = self:_Opt("showRollNumbers", true) and (" " .. roll) or ""
		wonText = ("%s%s%s%s"):format(YOU, icon, number, upgradeText)
	elseif self:_Opt("showRollNumbers", true) then
		wonText = G_RLF.L["RollTypeWon"]:format(typeName, roll, upgradeText)
	else
		wonText = G_RLF.L["RollTypeWonNoRoll"]:format(typeName, upgradeText)
	end
	local text = ("%s%s|r"):format(_ColorCode(self, "winColor", DEFAULT_WIN_COLOR), wonText)
	if _SecondaryEnabled(self) then
		-- Results belong on the secondary line when there is one; the primary line's
		-- right side keeps the player's own choice.
		self._rollResultsSignature = nil
		_ShowRollSecondary(self, text)
	else
		_ShowRollText(self, text)
	end
end

---@param dropInfo table
---@param lines table
function RLF_LootRollRowMixin:_BuildRollTooltipLines(dropInfo, lines)
	local groups = {
		waiting = {},
		need = {},
		greed = {},
		disenchant = {},
		transmog = {},
		pass = {},
	}
	local order = { "waiting", "need", "greed", "disenchant", "transmog", "pass" }
	local sectionLabels = {
		-- LOOT_HISTORY_WAITING_ON only exists on Retail; Classic Era, TBC
		-- Anniversary, and MoP Classic don't ship it, so fall back to a
		-- plain label there.
		waiting = LOOT_HISTORY_WAITING_ON or "Waiting on",
		need = NEED,
		greed = GREED,
		disenchant = ROLL_DISENCHANT,
		transmog = TRANSMOGRIFICATION,
		pass = PASS,
	}
	local sectionColors = {
		waiting = { 1, 1, 0.5 },
		need = { 1, 1, 1 },
		greed = { 1, 1, 1 },
		disenchant = { 1, 1, 1 },
		transmog = { 1, 1, 1 },
		pass = { 0.7, 0.7, 0.7 },
	}

	for _, ri in ipairs(dropInfo.rollInfos) do
		local classColor = _GetClassColor(ri.playerClass)
		local r, g, b = 1, 1, 1
		if classColor then
			r, g, b = classColor.r, classColor.g, classColor.b
		end
		-- ri.isSelf uses class color, <YOU> appended in display

		local playerData = {
			name = ri.playerName,
			classColor = classColor,
			r = r,
			g = g,
			b = b,
			roll = ri.roll,
			isWinner = ri.isWinner,
			isSelf = ri.isSelf,
			state = ri.state,
		}

		-- state follows retail's Enum.EncounterLootDropRollState (0=NeedMainSpec,
		-- 1=NeedOffSpec, 2=Transmog, 3=Greed, 4=NoRoll/waiting, 5=Pass), which
		-- has no Disenchant value since Retail doesn't have that roll option.
		-- 6=Disenchant is an addon-internal extension for Classic, which does.
		if ri.state == 4 then
			table.insert(groups.waiting, playerData)
		elseif ri.state == 0 or ri.state == 1 then
			playerData.spec = ri.state == 0 and "MainSpec" or "OffSpec"
			table.insert(groups.need, playerData)
		elseif ri.state == 3 then
			table.insert(groups.greed, playerData)
		elseif ri.state == 2 then
			table.insert(groups.transmog, playerData)
		elseif ri.state == 5 then
			table.insert(groups.pass, playerData)
		elseif ri.state == 6 then
			table.insert(groups.disenchant, playerData)
		end
	end

	local function sortByRoll(a, b)
		if a.roll and b.roll then
			return a.roll > b.roll
		end
		if a.roll then
			return true
		end
		if b.roll then
			return false
		end
		return a.name < b.name
	end
	table.sort(groups.need, sortByRoll)
	table.sort(groups.greed, sortByRoll)
	table.sort(groups.disenchant, sortByRoll)
	table.sort(groups.transmog, sortByRoll)

	-- Which sections list every player. The full list is the old behavior; condensed
	-- (the default, issue #646) lists only the tier that matters, so a big raid's
	-- tooltip stays short:
	--   Need > Greed / Transmog / Disenchant > Pass
	-- The top tier that has anyone in it is listed in full, lower tiers show just their
	-- count, and the player's own choice is always shown under its group. Until the
	-- roll resolves the game only knows Need rolls, so with no Need yet the Greed tier
	-- is held to a count until it does. Waiting and Pass are never listed in full.
	local fullSections = {}
	if self:_Opt("condenseRollTooltip", true) then
		local resolved = dropInfo.winner ~= nil or #groups.waiting == 0
		if #groups.need > 0 then
			fullSections.need = true
		elseif resolved then
			fullSections.greed = true
			fullSections.disenchant = true
			fullSections.transmog = true
		end
	else
		for _, section in ipairs(order) do
			fullSections[section] = true
		end
	end

	for _, section in ipairs(order) do
		local players = groups[section]
		if #players > 0 then
			local hdr = sectionLabels[section]
			local hc = sectionColors[section]
			table.insert(lines, { format("%s (%d)", hdr, #players), hc[1], hc[2], hc[3] })
			for _, p in ipairs(players) do
				if fullSections[section] or p.isSelf then
					local iconTex = ROLL_TOOLTIP_ICONS[p.state] or ""
					local winnerMark = p.isWinner and " |cff00ff00<-- Winner|r" or ""
					local selfMark = p.isSelf and " <YOU>" or ""
					if p.roll then
						local specStr = p.spec and format(", %s", p.spec) or ""
						table.insert(lines, {
							format("  %s%s (%d%s)%s%s", iconTex, p.name, p.roll, specStr, winnerMark, selfMark),
							p.r,
							p.g,
							p.b,
						})
					else
						table.insert(lines, { format("  %s%s%s", iconTex, p.name, selfMark), p.r, p.g, p.b })
					end
				end
			end
		end
	end
end

function RLF_LootRollRowMixin:_ShowRollTooltip()
	local dropInfo = self._rollDropInfo
	if not dropInfo or not dropInfo.rollInfos then
		return
	end

	local lines = {}
	self:_BuildRollTooltipLines(dropInfo, lines)
	if #lines == 0 then
		return
	end

	GameTooltip:SetOwner(self.SecondaryText, "ANCHOR_RIGHT")
	GameTooltip:AddLine(LOOT_ROLLS, 1, 1, 1)
	GameTooltip:AddLine(" ")
	for _, line in ipairs(lines) do
		GameTooltip:AddLine(line[1], line[2], line[3], line[4])
	end
	GameTooltip:Show()
end

function RLF_LootRollRowMixin:_HideRollTooltip()
	GameTooltip:Hide()
end

function RLF_LootRollRowMixin:_AppendRollTooltipToItem()
	local dropInfo = self._rollDropInfo
	if not dropInfo or not dropInfo.rollInfos then
		return
	end

	local lines = {}
	self:_BuildRollTooltipLines(dropInfo, lines)
	if #lines == 0 then
		return
	end

	GameTooltip:AddLine(" ")
	GameTooltip:AddLine(LOOT_ROLLS, 1, 1, 1)
	GameTooltip:AddLine(" ")
	for _, line in ipairs(lines) do
		GameTooltip:AddLine(line[1], line[2], line[3], line[4])
	end
	GameTooltip:Show()
end

function RLF_LootRollRowMixin:_SetupRollTooltip()
	if not self:_Opt("showRollTooltip", true) then
		return
	end
	self.SecondaryText:SetScript("OnEnter", function()
		if not self:IsInteractionAllowed("tooltips") then
			return
		end
		self:_ShowRollTooltip()
	end)
	self.SecondaryText:SetScript("OnLeave", function()
		if not self:IsInteractionAllowed("tooltips") then
			return
		end
		self:_HideRollTooltip()
	end)
end

--- Update the row's display with per-player roll results from loot history.
--- Shows winner, all passed, or current leader in ItemCountText on the primary line.
---@param dropInfo table EncounterLootDropInfo from C_LootHistory
function RLF_LootRollRowMixin:SetRollResults(dropInfo)
	if not dropInfo or not dropInfo.rollInfos then
		return
	end

	self._rollDropInfo = dropInfo

	local waitingCount = 0
	local allPassed = true
	local stateSummary = {}
	for _, ri in ipairs(dropInfo.rollInfos) do
		if ri.state == 4 then
			waitingCount = waitingCount + 1
		end
		if ri.state ~= 5 then
			allPassed = false
		end
		stateSummary[ri.state] = (stateSummary[ri.state] or 0) + 1
	end
	local summaryStr = ""
	for s, c in pairs(stateSummary) do
		summaryStr = summaryStr .. s .. "=" .. c .. " "
	end
	G_RLF:LogDebug(
		("SetRollResults rollID=%s waiting=%d allPassed=%s winner=%s rolled=%s states=%s"):format(
			tostring(self.rollID or "?"),
			waitingCount,
			tostring(allPassed),
			tostring(dropInfo.winner ~= nil),
			tostring(self._rolled),
			summaryStr
		),
		addonName,
		self.moduleName
	)

	-- Winner, all passed, or the current leader (see the Loot Rolls options for what shows).
	local showNumbers = self:_Opt("showRollNumbers", true)
	local useClassColors = self:_Opt("useClassColors", true)
	local winColor = _ColorCode(self, "winColor", DEFAULT_WIN_COLOR)
	local mutedColor = _ColorCode(self, "mutedColor", DEFAULT_MUTED_COLOR)

	local function playerName(info)
		local classColor = useClassColors and _GetClassColor(info.playerClass)
		return classColor and classColor:WrapTextInColorCode(info.playerName) or info.playerName
	end

	local rollText
	if dropInfo.winner then
		local rollTypeStr = ""
		if dropInfo.winner.state == 0 or dropInfo.winner.state == 1 then
			rollTypeStr = NEED
		elseif dropInfo.winner.state == 2 then
			rollTypeStr = TRANSMOGRIFICATION
		elseif dropInfo.winner.state == 3 then
			rollTypeStr = GREED
		elseif dropInfo.winner.state == 6 then
			rollTypeStr = ROLL_DISENCHANT
		end

		if self:_Opt("compactWinners", false) then
			-- "Name [icon] 55" -- the icon says which roll won, so no "won" and no type name.
			local icon = _RollIconMarkup(dropInfo.winner.state, _CompactIconSize(self))
			icon = icon ~= "" and (" " .. icon) or ""
			local number = showNumbers and (" " .. dropInfo.winner.roll) or ""
			if dropInfo.winner.isSelf then
				rollText = ("%s%s%s%s|r"):format(winColor, YOU, icon, number)
			else
				rollText = ("%s%s%s"):format(playerName(dropInfo.winner), icon, number)
			end
		elseif dropInfo.winner.isSelf then
			local youWon = showNumbers and G_RLF.L["RollYouWon"]:format(rollTypeStr, dropInfo.winner.roll)
				or G_RLF.L["RollYouWonNoRoll"]:format(rollTypeStr)
			rollText = ("%s%s|r"):format(winColor, youWon)
		elseif showNumbers then
			rollText = G_RLF.L["RollPlayerWon"]:format(playerName(dropInfo.winner), rollTypeStr, dropInfo.winner.roll)
		else
			rollText = G_RLF.L["RollPlayerWonNoRoll"]:format(playerName(dropInfo.winner), rollTypeStr)
		end
	elseif allPassed then
		rollText = ("%s%s|r"):format(mutedColor, LOOT_HISTORY_ALL_PASSED)
	elseif self._rolled and dropInfo.currentLeader and self:_Opt("showLeader", true) then
		if showNumbers then
			rollText =
				G_RLF.L["RollPlayerLeads"]:format(playerName(dropInfo.currentLeader), dropInfo.currentLeader.roll)
		else
			rollText = G_RLF.L["RollPlayerLeadsNoRoll"]:format(playerName(dropInfo.currentLeader))
		end
	end

	local resolved = dropInfo.winner or allPassed or (waitingCount == 0 and self._rolled)

	-- With a secondary line, results go there (after "Waiting on N", if anyone is
	-- still waiting) and the primary line's right side keeps the player's own choice.
	-- Without one, everything stays on the primary line's right side.
	local secondaryEnabled = _SecondaryEnabled(self)

	-- The 1s history poll re-sends identical results. Re-laying out the row
	-- every tick moves the hover target under the cursor and drops the item
	-- tooltip, so only touch the UI when what it shows has changed.
	local signature = ("%d|%s|%s"):format(waitingCount, rollText or "", secondaryEnabled and "S" or "P")
	if signature == self._rollResultsSignature then
		if resolved then
			self:OnRollResolved()
		end
		return
	end

	local secondaryParts = {}
	if secondaryEnabled then
		if waitingCount > 0 and self:_Opt("showWaitingCount", true) then
			table.insert(secondaryParts, G_RLF.L["RollWaitingOn"]:format(waitingCount))
		end
		if rollText then
			table.insert(secondaryParts, rollText)
		end
	end
	if #secondaryParts > 0 then
		_ShowRollSecondary(self, table.concat(secondaryParts, " - "))
	else
		_HideRollSecondary(self)
	end

	if rollText and not secondaryEnabled then
		_ShowRollText(self, rollText)
	end
	self._rollResultsSignature = signature

	-- Transition: resolved (winner/allPassed) vs unresolved (waiting)
	if resolved then
		-- Fully resolved results row
		self:OnRollResolved()
	end
end

--- Called after the player clicks a roll button.
--- Shows roll selection in ItemCountText with proper primary line reflow.
---@param label string
---@param id number
function RLF_LootRollRowMixin:OnRollCast(label, id)
	self._rolled = true

	for _, btn in ipairs(self._rollButtons or {}) do
		btn:Hide()
	end

	if id == LOOT_ROLL_TYPE_PASS then
		_ShowRollText(self, ("%s%s|r"):format(_ColorCode(self, "mutedColor", DEFAULT_MUTED_COLOR), PASS))
	else
		_ShowRollText(self, label)
	end
end

--- The player rolled on this roll outside RLF's own buttons (Blizzard's roll
--- frame, a macro, a gamepad). Same effect as clicking one of our buttons, so the
--- action buttons do not stay up after the choice is made.
---@param rollType number
function RLF_LootRollRowMixin:OnPlayerRolled(rollType)
	if self._rolled or self._resolved then
		return
	end
	local labels = {
		[LOOT_ROLL_TYPE_PASS] = PASS,
		[LOOT_ROLL_TYPE_NEED] = NEED,
		[LOOT_ROLL_TYPE_GREED] = GREED,
		[LOOT_ROLL_TYPE_DISENCHANT] = ROLL_DISENCHANT,
		[4] = TRANSMOGRIFICATION,
	}
	self:OnRollCast(labels[rollType] or "", rollType)
end

---@param element RLF_BaseLootElement
function RLF_LootRollRowMixin:PostBootstrapFromElement(element)
	if element.type ~= G_RLF.FeatureModule.LootRolls then
		return
	end

	self.rollID = element.rollID
	self.moduleRef = element.moduleRef
	self._rolled = false
	self._isLootRollRow = true

	local canNeed, canGreed, canTransmog
	local reasonNeed, reasonGreed
	local canDisenchant, reasonDisenchant
	if element.canNeed ~= nil then
		canNeed = element.canNeed
		canGreed = element.canGreed
		canTransmog = element.canTransmog
		reasonNeed = element.reasonNeed
		reasonGreed = element.reasonGreed
		canDisenchant = nil
		reasonDisenchant = nil
	elseif element.rollID then
		local _, _, _, _, _, cn, cg, cd, rn, rg, rd, _, ct = GetLootRollItemInfo(element.rollID)
		canNeed, canGreed, canTransmog = cn, cg, ct
		reasonNeed, reasonGreed = rn, rg
		canDisenchant, reasonDisenchant = cd, rd
	else
		return
	end

	self._rollButtons = {}

	local hasRealRoll = self.rollID ~= nil

	-- Results-only rows (showRollButtons off) skip the action buttons entirely.
	if self:ShowsRollButtons() then
		local needBtn = self:_CreateRollButton(
			NEED,
			LOOT_ROLL_TYPE_NEED,
			hasRealRoll and canNeed or false,
			hasRealRoll and reasonNeed or nil
		)
		table.insert(self._rollButtons, needBtn)

		if canTransmog then
			local transmogBtn = self:_CreateRollButton(TRANSMOGRIFICATION, 4, hasRealRoll and true or false, nil)
			table.insert(self._rollButtons, transmogBtn)
		else
			local greedBtn = self:_CreateRollButton(
				GREED,
				LOOT_ROLL_TYPE_GREED,
				hasRealRoll and canGreed or false,
				hasRealRoll and reasonGreed or nil
			)
			table.insert(self._rollButtons, greedBtn)
		end

		if not G_RLF:IsRetail() and canDisenchant then
			local deBtn = self:_CreateRollButton(
				ROLL_DISENCHANT,
				LOOT_ROLL_TYPE_DISENCHANT,
				hasRealRoll and canDisenchant or false,
				hasRealRoll and reasonDisenchant or nil
			)
			table.insert(self._rollButtons, deBtn)
		end

		local passBtn = self:_CreateRollButton(PASS, LOOT_ROLL_TYPE_PASS, hasRealRoll, nil)
		table.insert(self._rollButtons, passBtn)
	end

	self:_TrackRowFrameLevel()
	self:_LayoutRollButtons()

	-- Never auto-fade; dismissed by CANCEL_LOOT_ROLL/LOOT_ROLLS_COMPLETE
	local infinity = math.pow(2, 19)
	self.showForSeconds = infinity
	self.hasElementFadeOverride = true
	self:StyleExitAnimation()
	self.showForSeconds = infinity

	-- Timer bar counts down the roll's remaining time until resolution.
	if self:_Opt("showTimerBar", true) then
		self:_SetupRollTimerBar(element.rollDuration)
	end

	-- Hook the ClickableButton tooltip to append roll info after the item tooltip
	if self.ClickableButton then
		local origOnEnter = self.ClickableButton:GetScript("OnEnter")
		local origOnLeave = self.ClickableButton:GetScript("OnLeave")
		self.ClickableButton:SetScript("OnEnter", function()
			if origOnEnter then
				origOnEnter()
			end
			if self._rollDropInfo and self:_Opt("showRollTooltip", true) then
				self:_AppendRollTooltipToItem()
			end
		end)
		if origOnLeave then
			self.ClickableButton:SetScript("OnLeave", origOnLeave)
		end
	end

	-- Deferred: the frame registers this row under its key after bootstrap.
	RunNextFrame(refreshBlizzardRollFrames)
end

function RLF_LootRollRowMixin:CleanupLootRoll()
	-- Notify module to drop tracking now that row is being released
	if self.rollID ~= nil and self.moduleRef then
		self.moduleRef:_UntrackRoll(self.rollID)
		-- Deferred: the frame unregisters this row's key after Reset().
		RunNextFrame(refreshBlizzardRollFrames)
	end

	self.rollID = nil
	self._rolled = false
	self._resolved = nil
	-- Only OnRollResolved cleared this, so a roll row released before it resolved (cancelled,
	-- dismissed, or a test row that expired) left its pooled frame marked as a roll row, and
	-- the next ordinary row to use it lost its tooltip, right-click dismissal, fade and
	-- single-line secondary text.
	self._isLootRollRow = false
	self._rollTimerBarActive = nil

	if self._rollButtons then
		for _, btn in ipairs(self._rollButtons) do
			btn:Hide()
			btn:SetScript("OnClick", nil)
			btn:SetScript("OnEnter", nil)
			btn:SetScript("OnLeave", nil)
		end
		self._rollButtons = nil
	end

	self.ItemCountText:SetText(nil)
	self.ItemCountText:Hide()

	self._rollDropInfo = nil
	self._rollResultsSignature = nil
	self.SecondaryText:SetScript("OnEnter", nil)
	self.SecondaryText:SetScript("OnLeave", nil)

	if self._rollTimerFrame then
		self._rollTimerFrame:SetScript("OnUpdate", nil)
		self._rollTimerFrame = nil
	end

	self:ResetTimerBar()
end

G_RLF.RLF_LootRollRowMixin = RLF_LootRollRowMixin
