---@type string, table
local addonName, ns = ...

---@class G_RLF
local G_RLF = ns

---@class LootRollFramesOverride: RLF_Module, AceEvent-3.0, AceHook-3.0
local LootRollFramesOverride = G_RLF.RLF:NewModule(G_RLF.BlizzModule.LootRollFrames, "AceEvent-3.0", "AceHook-3.0")

LootRollFramesOverride._lootRollsAdapter = G_RLF.WoWAPI.LootRolls

--- Blizzard's roll frames are opened by its own START_LOOT_ROLL dispatcher,
--- which addons can't unregister, and removed through GroupLootContainer's
--- layout, which calls into the managed bottom frame container. Calling that
--- from addon code risks spreading taint to protected frames laid out with it,
--- so a roll frame RLF is showing is only made invisible and click-through;
--- Blizzard still removes it on CANCEL_LOOT_ROLL through its own code path.

function LootRollFramesOverride:OnInitialize()
	if G_RLF.IsBisected("overrides") then
		return
	end
	-- Mainline opens every roll (including queued ones) through
	-- GroupLootContainer_OpenNewFrame; Classic flavors through
	-- GroupLootFrame_OpenNewFrame.
	if GroupLootContainer_OpenNewFrame then
		self:SecureHook("GroupLootContainer_OpenNewFrame", "OnBlizzardFrameOpened")
	elseif GroupLootFrame_OpenNewFrame then
		self:SecureHook("GroupLootFrame_OpenNewFrame", "OnBlizzardFrameOpened")
	end
end

--- Roll ids Blizzard has opened a frame for: true inside the grace window, false
--- once it has ended. Ended ids are kept so a roll gets only one grace window.
---@type table<number, boolean>
local pendingRolls = {}
local PENDING_GRACE_SECONDS = 0.5

--- Is any frame set up to show this player clickable roll buttons? Used before a
--- roll's row exists, with the same per-frame settings the row will follow.
---@return boolean
local function anyFrameOffersRollButtons()
	local accessor = G_RLF.DbAccessor
	for frameId in pairs(G_RLF.db.global.frames) do
		local config = accessor:Feature(frameId, "lootRolls")
		if
			config
			and config.enabled
			and config.showRollButtons ~= false
			and accessor:InteractionAllowed(frameId, "rollButtons")
		then
			return true
		end
	end
	return false
end

--- Should Blizzard's frame for this roll be concealed? Only while the option is
--- on and a feed row for the roll has clickable buttons, or one is still expected
--- (the grace window), so a roll the feed filtered out or failed to show keeps
--- Blizzard's window.
---@param rollID number?
---@return boolean
function LootRollFramesOverride:ShouldConceal(rollID)
	if not rollID or not G_RLF.db.global.blizzOverrides.hideBlizzLootRollFrames then
		return false
	end
	local lootRolls = G_RLF.LootRolls
	if not lootRolls or not lootRolls:IsEnabled() then
		return false
	end
	local rows = lootRolls:FindRollRows(rollID)
	-- Blizzard opens its frame the moment the roll starts, a frame or more before
	-- RLF's row exists. Hold the frame hidden for that short window so it does not
	-- flash on screen.
	if #rows == 0 then
		return pendingRolls[rollID] == true and anyFrameOffersRollButtons()
	end
	-- Only conceal when a row that shows this roll lets the player click its buttons.
	for _, entry in ipairs(rows) do
		local row = entry.row
		-- A results-only row has no buttons to click, so Blizzard's window stays.
		local hasButtons = row.ShowsRollButtons == nil or row:ShowsRollButtons()
		if hasButtons and row:IsInteractionAllowed("rollButtons") then
			return true
		end
	end
	return false
end

--- What RLF has done to Blizzard's roll frames, kept in tables of our own, keyed weakly by frame.
--- Writing fields onto a Blizzard frame puts an addon-owned value into Blizzard's table, and Blizzard
--- code that later reads the frame would run tainted.
---@type table<Frame, Frame[]> The frames whose mouse we turned off, per concealed roll frame
local concealedMouse = setmetatable({}, { __mode = "k" })
---@type table<Frame, number> The roll id the player already rolled on, per roll frame
local rolledIds = setmetatable({}, { __mode = "k" })

---@param frame Frame
---@param disabled Frame[]
local function disableMouse(frame, disabled)
	if frame:IsMouseEnabled() then
		frame:EnableMouse(false)
		table.insert(disabled, frame)
	end
	for _, child in ipairs({ frame:GetChildren() }) do
		disableMouse(child, disabled)
	end
end

---@param frame Frame
function LootRollFramesOverride:Conceal(frame)
	if concealedMouse[frame] then
		return
	end
	local disabled = {}
	concealedMouse[frame] = disabled
	disableMouse(frame, disabled)
	frame:SetAlpha(0)
end

---@param frame Frame
function LootRollFramesOverride:Reveal(frame)
	local disabled = concealedMouse[frame]
	if not disabled then
		return
	end
	for _, f in ipairs(disabled) do
		f:EnableMouse(true)
	end
	concealedMouse[frame] = nil
	frame:SetAlpha(1)
end

--- Remember that the player already rolled on this roll, so its Blizzard frame is
--- finished business whatever Blizzard does with it. Called when the player rolls
--- through RLF's buttons or anywhere else (see LootRolls:OnPlayerRolled).
---@param rollID number
function LootRollFramesOverride:MarkRolled(rollID)
	for i = 1, NUM_GROUP_LOOT_FRAMES or 4 do
		local frame = self._lootRollsAdapter.GetGroupLootFrame(i)
		if frame and frame.rollID == rollID then
			rolledIds[frame] = rollID
		end
	end
end

--- The roll id the player already rolled on for a Blizzard roll frame, or nil.
---@param frame Frame
---@return number?
function LootRollFramesOverride:GetRolledId(frame)
	return rolledIds[frame]
end

--- Is this Blizzard roll frame hidden by us right now?
---@param frame Frame
---@return boolean
function LootRollFramesOverride:IsConcealed(frame)
	return concealedMouse[frame] ~= nil
end

--- Is this shown frame a leftover whose roll is over? Blizzard removes a roll
--- frame on CANCEL_LOOT_ROLL, but a frame it has not removed yet (or never will,
--- e.g. after the player rolled through RLF's buttons) must not be revealed: its
--- buttons do nothing, so revealing it only puts a dead window on screen.
---@param frame Frame
---@return boolean
function LootRollFramesOverride:IsStale(frame)
	local rollID = frame.rollID
	if not rollID or not frame:IsShown() then
		return false
	end
	if rolledIds[frame] == rollID then
		return true
	end
	local lootRolls = G_RLF.LootRolls
	-- IsRollOpen is nil when unknown; only a definite "no" makes the frame stale.
	return lootRolls ~= nil and lootRolls.IsRollOpen ~= nil and lootRolls:IsRollOpen(rollID) == false
end

--- Blizzard opened a roll frame. Hide it right away if RLF is expected to show the
--- roll, then re-check once RLF's row has had time to appear: a roll the feed
--- filtered out or failed to show gets Blizzard's window back.
---@param ... any
function LootRollFramesOverride:OnBlizzardFrameOpened(...)
	for i = 1, NUM_GROUP_LOOT_FRAMES or 4 do
		local frame = self._lootRollsAdapter.GetGroupLootFrame(i)
		local rollID = frame and frame:IsShown() and frame.rollID
		if rollID and pendingRolls[rollID] == nil then
			pendingRolls[rollID] = true
			self._lootRollsAdapter.After(PENDING_GRACE_SECONDS, function()
				pendingRolls[rollID] = false
				self:Refresh()
			end)
		end
	end
	self:Refresh()
end

--- Re-evaluate every Blizzard roll frame. Called after Blizzard opens one,
--- after RLF creates or releases a roll row, and when the option changes, so
--- it is correct whichever side of START_LOOT_ROLL runs first.
function LootRollFramesOverride:Refresh()
	for i = 1, NUM_GROUP_LOOT_FRAMES or 4 do
		local frame = self._lootRollsAdapter.GetGroupLootFrame(i)
		if frame then
			if frame:IsShown() and self:ShouldConceal(frame.rollID) then
				self:Conceal(frame)
			elseif concealedMouse[frame] and self:IsStale(frame) then
				-- Leave it concealed (invisible and click-through); Blizzard still
				-- removes it through its own code path.
			else
				self:Reveal(frame)
			end
		end
	end
end

return LootRollFramesOverride
