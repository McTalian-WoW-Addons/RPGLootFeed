---@type string, table
local addonName, ns = ...

---@class G_RLF
local G_RLF = ns

-- Loaded after Logger.lua — overrides InitializeFrame and UpdateContent.

local gui = LibStub("AceGUI-3.0") --[[@as AceGUI-3.0]]
local Logger = G_RLF.RLF:GetModule(G_RLF.SupportModule.Logger) --[[@as RLF_Logger]]

-- ── Filter state ──────────────────────────────────────────────────────────────

local WOWEVENT = G_RLF.LogEventSource.WOWEVENT

local eventSource = {
	[G_RLF.LogEventSource.ADDON] = true,
	[WOWEVENT] = true,
}
local eventLevel = {
	[G_RLF.LogLevel.debug] = true,
	[G_RLF.LogLevel.info] = true,
	[G_RLF.LogLevel.warn] = true,
	[G_RLF.LogLevel.error] = true,
}
local eventType = {}
for _, key in ipairs({
	"ItemLoot",
	"Currency",
	"Money",
	"Reputation",
	"Experience",
	"Profession",
	"PartyLoot",
	"TravelPoints",
	"Transmog",
	"LootRolls",
	"Summaries",
	"QuestObjectives",
	"Discoveries",
}) do
	local v = G_RLF.FeatureModule[key]
	if v then
		eventType[v] = true
	end
end

-- ── Paging ───────────────────────────────────────────────────────────────────

--- The window shows the newest entries first, a page at a time. An alpha build keeps every entry,
--- and release builds up to 5000, so building and setting all of it at once froze the game.
--- Show More adds a page.
local PAGE_SIZE = 500
local displayLimit = PAGE_SIZE

--- Live updates while the window is open are held back this long, so a burst of entries makes one
--- rebuild instead of one each.
local LIVE_UPDATE_SECONDS = 0.5

-- ── Filter callbacks ─────────────────────────────────────────────────────────

local function OnEventSourceChange(_, _, k, v)
	eventSource[k] = v
	displayLimit = PAGE_SIZE
	Logger:UpdateContent()
end

local function OnEventLevelChange(_, _, k, v)
	eventLevel[k] = v
	displayLimit = PAGE_SIZE
	Logger:UpdateContent()
end

local function OnEventTypeChange(_, _, k, v)
	eventType[k] = v
	displayLimit = PAGE_SIZE
	Logger:UpdateContent()
end

local function OnClearLog()
	Logger:ClearLog()
	Logger:UpdateContent()
end

local function OnShowMore()
	displayLimit = displayLimit + PAGE_SIZE
	Logger:UpdateContent()
end

-- ── Content rebuild ──────────────────────────────────────────────────────────

--- Does the filter let this entry through?
---@param logEntry LogEntry
---@return boolean
local function passesFilter(logEntry)
	return eventSource[logEntry.source]
			and eventLevel[logEntry.level]
			and (eventType[logEntry.type] or logEntry.type == "General")
			and true
		or false
end

--- Show the newest page of entries that pass the filter, newest first. Only those are formatted, so
--- a long log costs a page of work, not all of it.
function Logger:UpdateContent()
	local entries = self:getLogger() or {}
	local lines, shown, hidden = {}, 0, 0
	for i = #entries, 1, -1 do
		local logEntry = entries[i]
		if passesFilter(logEntry) then
			if shown < displayLimit then
				shown = shown + 1
				lines[shown] = self:FormatLogEntry(logEntry)
			else
				hidden = hidden + 1
			end
		end
	end
	local text = table.concat(lines)
	--- What the window shows now, kept for the copy button.
	self.lastText = text
	self.shownCount, self.hiddenCount = shown, hidden
	RunNextFrame(function()
		local frame = self.frame
		if not frame then
			return
		end
		if frame.contentBox then
			frame.contentBox:SetLabel(string.format(G_RLF.L["LogsShowing"], shown, shown + hidden))
			frame.contentBox:SetText(text)
		end
		local moreButton = frame.filterBar and frame.filterBar.moreButton
		if moreButton then
			moreButton:SetText(string.format(G_RLF.L["ShowMoreLogs"], hidden))
			moreButton:SetDisabled(hidden == 0)
		end
	end)
end

--- Rebuild soon, for an entry that arrived while the window is open. Entries that arrive within a
--- short time share one rebuild.
function Logger:QueueUpdate()
	if self.updateQueued then
		return
	end
	self.updateQueued = true
	local function run()
		self.updateQueued = false
		self:UpdateContent()
	end
	if C_Timer and C_Timer.After then
		C_Timer.After(LIVE_UPDATE_SECONDS, run)
	else
		RunNextFrame(run)
	end
end

--- Back to the newest page, as when the window opens or the filter changes.
function Logger:ResetDisplayLimit()
	displayLimit = PAGE_SIZE
end

--- Make the filter dropdowns show the filter state, for after a preset changed it.
local function syncFilterWidgets()
	local fB = Logger.frame and Logger.frame.filterBar
	if not fB then
		return
	end
	local function sync(widget, state)
		if widget then
			for k, v in pairs(state) do
				---@diagnostic disable-next-line: param-type-mismatch
				widget:SetItemValue(k, v)
			end
		end
	end
	sync(fB.logSources, eventSource)
	sync(fB.logLevels, eventLevel)
	sync(fB.logTypes, eventType)
end

--- Show the log with a preset filter: every source and every level on, and only the given feeds'
--- entries (plus the general ones). Unlike Show, it never closes a window that is open.
---@param feeds? table<string, boolean> Feed types (FeatureModule values) to show; nil shows all
function Logger:ShowFiltered(feeds)
	for key in pairs(eventSource) do
		eventSource[key] = true
	end
	for key in pairs(eventLevel) do
		eventLevel[key] = true
	end
	for key in pairs(eventType) do
		eventType[key] = (feeds == nil or feeds[key]) and true or false
	end
	displayLimit = PAGE_SIZE
	syncFilterWidgets()
	self:UpdateContent()
	RunNextFrame(function()
		if self.frame then
			self.frame:Show()
		end
	end)
end

--- Open a copy window with the log as the window shows it now, without color codes.
function Logger:CopyLog()
	self:UpdateContent()
	G_RLF.CopyBox:Show(G_RLF.L["Copy Log"], G_RLF.CopyBox.Plain(self.lastText or ""), G_RLF.L["CopyLogInstructions"])
end

-- ── Frame construction ───────────────────────────────────────────────────────

local createFilterBarComponents
local createLoggerFrames

function createFilterBarComponents()
	local fB = Logger.frame.filterBar
	if not fB then
		return
	end

	if not fB.logSources then
		fB.logSources = gui:Create("Dropdown")
		fB:AddChild(fB.logSources)
		RunNextFrame(function()
			fB.logSources:SetLabel("Log Sources")
			fB.logSources:SetMultiselect(true)
			fB.logSources:SetList({
				[addonName] = addonName,
				[WOWEVENT] = WOWEVENT,
			}, { addonName, WOWEVENT })
			fB.logSources:SetCallback("OnValueChanged", OnEventSourceChange)
			for k, v in pairs(eventSource) do
				---@diagnostic disable-next-line: param-type-mismatch
				fB.logSources:SetItemValue(k, v)
			end
		end)
	end

	if not fB.logLevels then
		fB.logLevels = gui:Create("Dropdown")
		fB:AddChild(fB.logLevels)
		RunNextFrame(function()
			fB.logLevels:SetLabel("Log Levels")
			fB.logLevels:SetMultiselect(true)
			fB.logLevels:SetList({
				[G_RLF.LogLevel.debug] = G_RLF.LogLevel.debug,
				[G_RLF.LogLevel.info] = G_RLF.LogLevel.info,
				[G_RLF.LogLevel.warn] = G_RLF.LogLevel.warn,
				[G_RLF.LogLevel.error] = G_RLF.LogLevel.error,
			})
			fB.logLevels:SetCallback("OnValueChanged", OnEventLevelChange)
			for k, v in pairs(eventLevel) do
				---@diagnostic disable-next-line: param-type-mismatch
				fB.logLevels:SetItemValue(k, v)
			end
		end)
	end

	if not fB.logTypes then
		fB.logTypes = gui:Create("Dropdown")
		fB:AddChild(fB.logTypes)
		RunNextFrame(function()
			fB.logTypes:SetLabel("Log Types")
			fB.logTypes:SetMultiselect(true)
			local list = {}
			for key in pairs(eventType) do
				list[key] = key
			end
			fB.logTypes:SetList(list)
			fB.logTypes:SetCallback("OnValueChanged", OnEventTypeChange)
			for k, v in pairs(eventType) do
				---@diagnostic disable-next-line: param-type-mismatch
				fB.logTypes:SetItemValue(k, v)
			end
		end)
	end

	if not fB.clearButton then
		fB.clearButton = gui:Create("Button")
		fB:AddChild(fB.clearButton)
		RunNextFrame(function()
			fB.clearButton:SetText("Clear Current Log")
			fB.clearButton:SetCallback("OnClick", OnClearLog)
		end)
	end

	if not fB.moreButton then
		fB.moreButton = gui:Create("Button")
		fB:AddChild(fB.moreButton)
		RunNextFrame(function()
			fB.moreButton:SetText(string.format(G_RLF.L["ShowMoreLogs"], Logger.hiddenCount or 0))
			fB.moreButton:SetDisabled((Logger.hiddenCount or 0) == 0)
			fB.moreButton:SetCallback("OnClick", OnShowMore)
		end)
	end

	if not fB.copyButton then
		fB.copyButton = gui:Create("Button")
		fB:AddChild(fB.copyButton)
		RunNextFrame(function()
			fB.copyButton:SetText(G_RLF.L["Copy Log"])
			fB.copyButton:SetCallback("OnClick", function()
				Logger:CopyLog()
			end)
		end)
	end

	RunNextFrame(function()
		Logger.frame:DoLayout()
	end)
end

function createLoggerFrames()
	if not Logger.frame then
		Logger.frame = gui:Create("Frame")
		Logger.frame:Hide()
		Logger.frame:SetLayout("Flow")
		Logger.frame:SetTitle("Loot Log")
		Logger.frame:EnableResize(false)
	end

	RunNextFrame(function()
		local f = Logger.frame
		if not f.filterBar then
			f.filterBar = gui:Create("SimpleGroup")
			f:AddChild(f.filterBar)
			f.filterBar:SetFullWidth(true)
			f.filterBar:SetLayout("Flow")
		end
		RunNextFrame(function()
			createFilterBarComponents()
		end)

		if not f.contentBox then
			f.contentBox = gui:Create("MultiLineEditBox")
			f:AddChild(f.contentBox)
			f.contentBox:SetLabel("Logs")
			f.contentBox:DisableButton(true)
			f.contentBox:SetFullWidth(true)
			f.contentBox:SetNumLines(23)
		end
	end)
end

--@alpha@
createLoggerFrames = G_RLF:ProfileFunction(createLoggerFrames, "createLoggerFrames")
createFilterBarComponents = G_RLF:ProfileFunction(createFilterBarComponents, "createFilterBarComponents")
--@end-alpha@

--- Override the core stub — builds the AceGUI frame on first call.
function Logger:InitializeFrame()
	if not self.frame then
		RunNextFrame(function()
			createLoggerFrames()
		end)
	end
end

return {}
