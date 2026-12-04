---@type string, table
local addonName, ns = ...

---@class G_RLF
local G_RLF = ns

G_RLF.addonVersion = "@project-version@"

--- Alpha-only switches for finding which part of the addon a problem depends on (/rlf bisect).
--- They are read from the raw saved variables so files can ask while they load. Release builds
--- never have a switch on.
---@param name string launcher | overrides
---@return boolean
function G_RLF.IsBisected(name)
	local result = false
	--@alpha@
	local sv = _G.RPGLootFeedDB
	result = (sv and sv.global and sv.global.bisect and sv.global.bisect[name]) and true or false
	--@end-alpha@
	return result
end

--- Alpha-only support log line for the launcher, compartment and options-input diagnostics.
--- Release builds do nothing here.
---@param message string
function G_RLF:LogSupport(message) end
--@alpha@
function G_RLF:LogSupport(message)
	G_RLF:LogDebug(message)
end
--@end-alpha@

--- Click handler for the Addon Compartment entry, which the TOC declares (AddonCompartmentFunc).
--- Blizzard builds that entry itself and runs this only when it is clicked, through its own
--- securecallfunction, so opening the compartment reads nothing that addon code made. Registering
--- the entry through LibDBIcon instead hands Blizzard a table made by addon code to read every time
--- the compartment opens. A TOC entry has no hover tooltip, as one would run addon code from
--- Blizzard's gamepad navigation.
---@param addonName string
---@param buttonName string LeftButton or RightButton
function RPGLootFeed_OnAddonCompartmentClick(addonName, buttonName)
	G_RLF:LogSupport("[UI] compartment click: " .. tostring(buttonName))
	G_RLF:LogSecureGlobals("compartment click")
	G_RLF:OpenOptions(buttonName)
end

--- Alpha-only support log line: whether the two globals AceConfigDialog is known to taint are still
--- Blizzard's. AceConfigDialog replaces CloseSpecialWindows the first time any options window opens,
--- and the game calls it from ShowUIPanel and the game menu, so afterwards those paths run tainted.
--- Taking this at login, on each click and around Open shows who changed what, and when. Release
--- builds do nothing here.
---@param context string Where the snapshot was taken
function G_RLF:LogSecureGlobals(context) end
--@alpha@
--- Snapshots taken before the log can store anything (the database does not exist yet), kept until
--- the first one that can.
local pendingSecureSnapshots = {}
function G_RLF:LogSecureGlobals(context)
	local input = G_RLF.WoWAPI and G_RLF.WoWAPI.Input
	if not input then
		return
	end
	local ok, message = pcall(function()
		return string.format(
			"[TAINT] %s: CloseSpecialWindows=%s %s UISpecialFrames=%s (%d entries)",
			context,
			input.DescribeGlobalSecurity("CloseSpecialWindows"),
			input.DescribeGlobalValue("CloseSpecialWindows"),
			input.DescribeGlobalSecurity("UISpecialFrames"),
			input.CountSpecialFrames()
		)
	end)
	if not ok then
		return
	end
	if not (G_RLF.db and G_RLF.db.global) then
		table.insert(pendingSecureSnapshots, message)
		return
	end
	pcall(function()
		for _, early in ipairs(pendingSecureSnapshots) do
			G_RLF:LogDebug(early)
		end
		pendingSecureSnapshots = {}
		G_RLF:LogDebug(message)
	end)
end
--@end-alpha@

---@class RPGLootFeed: AceAddon, AceConsole-3.0, AceEvent-3.0, AceHook-3.0, AceTimer-3.0
---@field public GetModule fun(self: RPGLootFeed, name: string): RLF_Module
---@field public NewModule fun(self: RPGLootFeed, name: string, ...: string): RLF_Module
local RLF = LibStub("AceAddon-3.0"):NewAddon(addonName, "AceConsole-3.0", "AceEvent-3.0", "AceHook-3.0", "AceTimer-3.0")
RLF:SetDefaultModuleState(true)
RLF:SetDefaultModulePrototype({
	fn = function(s, func, ...)
		return G_RLF.fn(s, func, ...)
	end,
})

---@class RLF_Module: AceModule
---@field protected fn fun(self: RLF_Module, func: function, ...?: any): any

local function DbMigrations()
	local latestMigrationVersion = #G_RLF.migrations
	if G_RLF.db.global.migrationVersion == nil or G_RLF.db.global.migrationVersion == 0 then
		G_RLF:LogDebug(
			"Seeding migrationVersion to " .. latestMigrationVersion .. " on fresh install and skipping migrations."
		)
		G_RLF.db.global.migrationVersion = latestMigrationVersion
		return
	end

	for version, migration in ipairs(G_RLF.migrations) do
		local ok, err = pcall(function()
			migration:run()
		end)
		if not ok then
			local colorMessage = "|cffff4444"
				.. string.format(G_RLF.L["MigrationError"], version)
				.. "|r "
				.. tostring(err)
			RLF:Print(colorMessage)
			RLF:Print(G_RLF.L["Issues"])
		end
	end
end

G_RLF.localeName = addonName .. "Locale"
G_RLF.lsm = LibStub("LibSharedMedia-3.0")
G_RLF.Masque = LibStub and LibStub("Masque", true)
G_RLF.ElvUI = nil
G_RLF.ElvSkins = nil
if ElvUI then
	G_RLF.ElvUI = ElvUI
	---@type ElvUIApp, ElvUILocale, ElvUIPrivateDb, ElvUIProfileDb, ElvUIGlobalDb
	local E, _, _, _, _ = unpack(ElvUI)
	local S = E:GetModule("Skins") --[[@as ElvUISkinsModule]]
	if S then
		G_RLF.ElvSkins = S
	end
end
---@type EllesmereUIApp?
G_RLF.EllesmereUI = EllesmereUI
---@type EllesmereUISkinFacade?
G_RLF.EUISkin = nil
if EllesmereUI and EllesmereUI.RegisterSkin then
	-- Registration is free: EllesmereUI queues it and only dispatches at
	-- PLAYER_LOGIN, and never at all if the user turned third-party skinning
	-- off in its options.  So the facade may stay nil -- call sites guard on
	-- G_RLF.EUISkin rather than on G_RLF.EllesmereUI.
	EllesmereUI.RegisterSkin(addonName, function(S)
		G_RLF.EUISkin = S
	end)
end
G_RLF.iconGroup = G_RLF.Masque and G_RLF.Masque:Group(addonName)
local dbName = addonName .. "DB"
G_RLF.acd = LibStub("AceConfigDialog-3.0") --[[@as AceConfigDialog-3.0]]
G_RLF.DBIcon = LibStub("LibDBIcon-1.0")
G_RLF.PerfPixel = LibStub("LibPixelPerfect-1.0")

local TestMode
function RLF:OnInitialize()
	-- The earliest point RLF's own code runs with the adapters loaded.
	G_RLF:LogSecureGlobals("OnInitialize start")
	---@class RLF_DB : AceDBObject-3.0
	---@field global RLF_DBGlobal
	---@field locale RLF_DBLocale
	---@field profile RLF_DBProfile
	G_RLF.db = LibStub("AceDB-3.0"):New(dbName, G_RLF.defaults, true)
	if G_RLF.db.global.guid == nil then
		-- This is not an identifier associated with your character, but a way
		-- to identify a unique installation of the addon. It cannot be used to
		-- identify a specific character or account.
		G_RLF.db.global.guid = G_RLF:GenerateGUID()
	end
	G_RLF.noQualColor = {}
	G_RLF.noQualColor.r, G_RLF.noQualColor.g, G_RLF.noQualColor.b =
		G_RLF.WoWAPI.ItemLoot.GetItemQualityColor(G_RLF.ItemQualEnum.Poor)
	DbMigrations()
	G_RLF.FramesConfig:OnInitialize()
	LibStub("AceConfig-3.0"):RegisterOptionsTable(addonName, G_RLF.options)
	G_RLF.acd:SetDefaultSize(addonName, 900, 600)
	local rlfLDB = LibStub("LibDataBroker-1.1"):NewDataObject(addonName, {
		type = "launcher",
		icon = "Interface\\AddOns\\RPGLootFeed\\Icons\\logo.blp",
		OnClick = function(og_frame, button)
			G_RLF:LogSupport("[UI] launcher click: " .. tostring(button))
			G_RLF:LogSecureGlobals("launcher click")
			G_RLF:OpenOptions(button, og_frame)
		end,
		OnTooltipShow = function(tooltip)
			tooltip:AddLine(
				G_RLF:RGBAToHexFormat(1, 0.5, 0, 1)
					.. addonName
					.. "|r "
					.. G_RLF:RGBAToHexFormat(0.2, 0.5, 0.4, 1)
					.. G_RLF.addonVersion
					.. "|r"
			)
			tooltip:AddLine(" ")
			local unseenNotifications = G_RLF.Notifications:GetNumUnseenNotifications()
			if unseenNotifications > 0 then
				local notifStr = string.format(G_RLF.L["You have Notifications"], unseenNotifications)
				tooltip:AddLine(notifStr, 1, 1, 1, 1)
				tooltip:AddLine(" ")
			end
			tooltip:AddLine(G_RLF.L["LauncherLeftClick"], 1, 1, 1, 1)
			if G_RLF.DbAccessor:AnyLootHistoryEnabled() or unseenNotifications > 0 then
				tooltip:AddLine(G_RLF.L["LauncherRightClick"], 1, 1, 1, 1)
			end
		end,
	})

	local lsm = G_RLF.lsm
	lsm:Register(lsm.MediaType.FONT, "BAR SADY Regular", "Interface\\AddOns\\RPGLootFeed\\Fonts\\BAR_SADY_Variable.ttf")
	lsm:Register(
		lsm.MediaType.SOUND,
		"LittleRobotSoundFactory - Pickup_Gold_04",
		"Interface\\AddOns\\RPGLootFeed\\Sounds\\Pickup_Gold_04.ogg"
	)
	-- Details also provides this, but in case someone doesn't have it installed
	-- RLF will register it as well.
	lsm:Register("border", "1 Pixel", [[Interface\Buttons\WHITE8X8]])

	-- Blizzard exposes Slug rendering declaratively (the slug attribute on
	-- <Font> in UI.xsd), and the SetFont flag token is documented but appears
	-- nowhere in the UI source -- TBFFlags is an opaque intrinsic type.  So ask
	-- the client instead of trusting a version table: SetFont reports success,
	-- and a rejected flag string returns false.
	G_RLF.supportsSlug = G_RLF:ProbeSlugSupport()
	--@alpha@
	do
		local off = {}
		for _, key in ipairs({ "launcher", "overrides" }) do
			if G_RLF.IsBisected(key) then
				table.insert(off, key)
			end
		end
		if #off > 0 then
			G_RLF:LogDebug("[BISECT] switched off: " .. table.concat(off, ", "))
		end
	end
	--@end-alpha@
	if not G_RLF.IsBisected("launcher") then
		-- The Addon Compartment entry comes from the TOC (see RPGLootFeed_OnAddonCompartmentClick), so
		-- LibDBIcon's version is turned off, including a saved showInCompartment from older versions.
		local minimapDb = G_RLF.db.global.minimap
		if minimapDb then
			minimapDb.showInCompartment = false
		end
		G_RLF.DBIcon:Register(addonName, rlfLDB, minimapDb)
	end
	-- Post-hook so the options frame already exists in acd.OpenFrames when we look.
	self:SecureHook(G_RLF.acd, "Open", "OnOptionsOpen")
	self:RegisterEvent("PLAYER_ENTERING_WORLD")
	self:RegisterEvent("UI_INFO_MESSAGE", "LogInfoMessage")
	self:RegisterChatCommand("rlf", "SlashCommand")
	self:RegisterChatCommand("RLF", "SlashCommand")
	self:RegisterChatCommand("rpglootfeed", "SlashCommand")
	self:RegisterChatCommand("rpgLootFeed", "SlashCommand")

	if EditModeManagerFrame then
		EventRegistry:RegisterCallback("EditMode.Enter", function()
			G_RLF.LootDisplay:SetBoundingBoxVisibility(true)
		end)
		EventRegistry:RegisterCallback("EditMode.Exit", function()
			G_RLF.LootDisplay:SetBoundingBoxVisibility(false)
		end)
	end

	TestMode = self:GetModule(G_RLF.SupportModule.TestMode) --[[@as RLF_TestMode]]
	G_RLF:LogSecureGlobals("OnInitialize end")
end

function RLF:SlashCommand(msg, editBox)
	G_RLF:fn(function()
		--@alpha@
		local start, stop = msg:find("test ")
		--@end-alpha@
		if msg == "test" then
			TestMode:ToggleTestMode()
		--@alpha@
		-- Quick testing of item links
		elseif start then
			local itemLink = msg:sub(stop + 1)
			local itemModule = G_RLF.RLF:GetModule(G_RLF.FeatureModule.ItemLoot) --[[@as RLF_ItemLoot]]
			itemModule:CHAT_MSG_LOOT(
				"CHAT_MSG_LOOT",
				itemLink,
				"",
				"",
				"",
				UnitName("player"),
				"",
				"",
				"",
				"",
				"",
				"",
				GetPlayerGuid()
			)
		elseif msg == "verify" or msg:find("^verify ") then
			-- Checks this build on this client with nobody playing, then reloads to save the results.
			-- /rlf verify [all | list | noreload | <tag> ...]
			TestMode:VerifyAll(msg:sub(7))
		elseif msg == "bisect" or msg:match("^bisect ") then
			-- Switch parts of the addon off for the next load, to find what a problem depends on.
			local name = msg:match("^bisect (%S+)")
			local bisect = G_RLF.db.global.bisect or {}
			G_RLF.db.global.bisect = bisect
			local known = { launcher = true, overrides = true }
			if name == "off" then
				G_RLF.db.global.bisect = nil
				local offMsg = "Bisect: all switches off. /reload to apply." -- nocheck
				G_RLF:Print(offMsg)
			elseif name and known[name] then
				bisect[name] = not bisect[name] or nil
				local switchFmt = "Bisect: %s is now %s. /reload to apply." -- nocheck
				G_RLF:Print(string.format(switchFmt, name, bisect[name] and "OFF" or "on")) -- nocheck
			else
				local off = {}
				for key in pairs(bisect) do
					table.insert(off, key)
				end
				table.sort(off)
				local listFmt = "Bisect: launcher overrides off. Off now: %s" -- nocheck
				G_RLF:Print(string.format(listFmt, #off > 0 and table.concat(off, ", ") or "none")) -- nocheck
			end
		elseif msg == "results" then
			TestMode:ToggleResultsWindow()
		elseif msg == "i" then
			TestMode:IntegrationTest()
		elseif msg == "c" then
			TestMode:ConfigTest()
		elseif msg == "debug" then
			TestMode:ToggleDebugButton()
		elseif msg == "prof" then
			TestMode:ProfessionTest()
		elseif msg == "notif" then
			G_RLF.Notifications:AddNotification("TEST_NOTIF", "Test Notification")
		--@end-alpha@
		elseif msg == "clear" then
			G_RLF.LootDisplay:HideLoot()
		elseif msg == "log" then
			---@type RLF_Logger
			local loggerModule = self:GetModule(G_RLF.SupportModule.Logger) --[[@as RLF_Logger]]
			loggerModule:Show()
		elseif msg == "log clear" then
			---@type RLF_Logger
			local loggerModule = self:GetModule(G_RLF.SupportModule.Logger) --[[@as RLF_Logger]]
			loggerModule:ClearLog()
		elseif msg == "history" and G_RLF.DbAccessor:AnyLootHistoryEnabled() then
			---@type RLF_LootDisplayFrame
			G_RLF.HistoryService:ToggleHistoryFrame()
		else
			G_RLF:LogSecureGlobals("before Open (slash command)")
			G_RLF.acd:Open(addonName)
		end
	end)
end

local currentVersion = "@project-version@"
function RLF:PLAYER_ENTERING_WORLD(event, isLogin, isReload)
	if isLogin or isReload then
		G_RLF:LogSecureGlobals("login")
	end
	if self.optionsFrame == nil then
		self.optionsFrame = G_RLF.acd:AddToBlizOptions(addonName, addonName)
		G_RLF:LogSecureGlobals("after AddToBlizOptions")
	end

	G_RLF.RLF_MainLootFrame:UpdateTabVisibility()

	local isNewVersion = currentVersion ~= G_RLF.db.global.lastVersionLoaded
	if isLogin and isReload == false and isNewVersion then
		G_RLF.db.global.lastVersionLoaded = currentVersion
		G_RLF.Notifications:AddNotification(
			G_RLF.NotificationKeys.WELCOME,
			G_RLF:RGBAToHexFormat(1, 0.5, 0, 1) .. G_RLF.L["Welcome"] .. "|r",
			G_RLF:RGBAToHexFormat(0.2, 0.5, 0.4, 1) .. currentVersion .. "|r"
		)
		local notifModule = G_RLF.RLF:GetModule(G_RLF.SupportModule.Notifications) --[[@as RLF_Notifications]]
		if notifModule then
			notifModule:ViewAllNotifications()
		end
	end
	if G_RLF.db.global.blizzOverrides.enableAutoLoot then
		C_CVar.SetCVar("autoLootDefault", "1")
	end
	G_RLF.AuctionIntegrations:Init()
	-- The game's coin sound is muted only while looting now (see SoundService). Earlier versions
	-- muted it for the whole session, and a muted file stays muted across /reload, so start clean.
	G_RLF.SoundService:ReleaseMoneyLootMute()
end

local isOpen = false

--- Close the edit/test overlay as soon as the options frame hides, however it
--- was closed (X button, Escape, or code).  Hooks the raw frame's OnHide, which
--- every close path goes through, and installs it right away so a quick close
--- cannot leave the container capturing the mouse.
---@param name string
function RLF:WatchOptionsFrame(name)
	local widget = G_RLF.acd.OpenFrames and G_RLF.acd.OpenFrames[name]
	local rawFrame = widget and widget.frame
	if not rawFrame then
		-- Already closed (or never opened): nothing will ever fire OnHide.
		self:OnOptionsClose()
		return
	end
	if not rawFrame.IsShown(rawFrame) then
		self:OnOptionsClose()
		return
	end
	-- AceGUI recycles frames, so only hook each raw frame once; the handler is a
	-- no-op unless our overlay is open.
	if not rawFrame._rlfOptionsWatched then
		rawFrame._rlfOptionsWatched = true
		rawFrame:HookScript("OnHide", function()
			RLF:OnOptionsClose()
		end)
	end
end

--- A support log line for gamepad problems: what the client says about the gamepad as the
--- options open, whether the Blizzard options entry exists, and which frames the cursor is over
--- a moment later. It never gets in the way of opening the options.
function RLF:LogOptionsInputState()
	--@alpha@
	local input = G_RLF.WoWAPI and G_RLF.WoWAPI.Input
	if not input then
		return
	end
	pcall(function()
		G_RLF:LogSupport(
			"[INPUT] options opened "
				.. input.DescribeGamePad()
				.. " blizzOptions="
				.. tostring(self.optionsFrame ~= nil)
		)
		input.After(1, function()
			pcall(function()
				G_RLF:LogSupport("[INPUT] one second after open, cursor over: " .. input.DescribeMouseFoci())
			end)
		end)
	end)
	--@end-alpha@
end

--- A support log line for the Quest Objectives and Discoveries feeds, in every build: the
--- top-of-screen text they replace is UI_INFO_MESSAGE, and they only know some of its message
--- types. A player missing a row can send the log, which shows the message to add. Nothing here
--- touches Blizzard's frame.
---@param _ string
---@param messageType any
---@param message any
function RLF:LogInfoMessage(_, messageType, message)
	local api = G_RLF.WoWAPI and G_RLF.WoWAPI.UIErrors
	local name = api and api.GetMessageName(messageType)
	G_RLF:LogDebug(
		string.format("[INFO_MSG] type=%s name=%s message=%s", tostring(messageType), tostring(name), tostring(message))
	)
end

function RLF:OnOptionsOpen(...)
	local _, name, container, path = ...
	-- A post-hook, so this is the state just after Open ran. It also runs for the Blizzard settings
	-- page, which opens through the same function.
	G_RLF:LogSecureGlobals(
		string.format("after Open %s%s", tostring(name), container and " (Blizzard settings page)" or "")
	)
	G_RLF:fn(function()
		if container then
			return
		end
		if name == addonName and not isOpen then
			isOpen = true
			self:LogOptionsInputState()
			G_RLF.LootDisplay:SetBoundingBoxVisibility(true)
			-- Show sample rows in existing frames
			G_RLF.LootDisplay:ShowSampleRows()
			self:WatchOptionsFrame(name)
		end
	end)
end

function RLF:OnOptionsClose(...)
	G_RLF:fn(function()
		if not isOpen then
			return
		end
		isOpen = false
		G_RLF:LogSupport("[INPUT] options closed")
		G_RLF.LootDisplay:SetBoundingBoxVisibility(false)
		-- Hide sample rows when options close
		G_RLF.LootDisplay:HideSampleRows()
	end)
end

G_RLF.RLF = RLF

return RLF
