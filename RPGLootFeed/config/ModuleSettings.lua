---@type string, table
local addonName, ns = ...

---@class G_RLF
local G_RLF = ns

--- Where modules get their settings and persistent state. A module registers what
--- it owns and gets a handle back; Core owns the SavedVariables layout, the frames
--- and the per-frame keys listed in CORE_FRAME_KEYS. Modules do not read or write
--- G_RLF.db themselves.
---
--- Internal and first-party only: not part of the public API (#716 decides how
--- split module addons reach it).
---
--- Register() only extends G_RLF.defaults, so it must run before AceDB:New in
--- Core's OnInitialize. Handles resolve G_RLF.db on every call and cache nothing,
--- so a module addon that loads later only needs Register() to re-apply the
--- defaults to the live db (#716).
---@class RLF_ModuleSettings
local ModuleSettings = {
	--- Registered handles by key.
	---@type table<string, RLF_ModuleSettingsHandle>
	handles = {},
}

--- Per-frame keys Core adds to every feature; modules may not declare them.
local CORE_FRAME_KEYS = { "enabled", "backgroundOverride", "keepUntilDismissed" }

local STATE_SCOPES = { global = true, char = true, locale = true }

--- Account-wide Core options modules may read.
local CORE_OPTIONS = { hideAllIcons = true, showOneQuantity = true, showBagBankCounts = true }

local function copy(value)
	if type(value) ~= "table" then
		return value
	end
	local out = {}
	for k, v in pairs(value) do
		out[k] = copy(v)
	end
	return out
end

--- The per-frame defaults of one feature: the module's keys plus Core's.
---@param spec RLF_ModuleSettingsSpec
---@param enabled boolean
local function frameFeatureDefaults(spec, enabled)
	local defaults = copy(spec.frameDefaults)
	defaults.enabled = enabled
	defaults.backgroundOverride = {
		enabled = false,
		gradientStart = { 0.1, 0.1, 0.1, 0.8 },
		gradientEnd = { 0.1, 0.1, 0.1, 0 },
		textureColor = { 0, 0, 0, 1 },
	}
	if spec.keepUntilDismissed then
		--- Keep this feature's rows in the feed until the player right-clicks them away.
		defaults.keepUntilDismissed = false
	end
	return defaults
end

--- Raise if the spec claims something already taken or owned by Core. Runs before
--- anything is written, so a rejected spec leaves no partial registration.
---@param spec RLF_ModuleSettingsSpec
local function validate(self, spec)
	assert(type(spec) == "table" and type(spec.key) == "string", "ModuleSettings: spec.key is required")
	local function fail(message)
		error("ModuleSettings: " .. spec.key .. ": " .. message, 3)
	end
	if self.handles[spec.key] then
		fail("already registered")
	end
	local global = G_RLF.defaults.global
	if spec.frameDefaults then
		for _, coreKey in ipairs(CORE_FRAME_KEYS) do
			if spec.frameDefaults[coreKey] ~= nil then
				fail("frameDefaults." .. coreKey .. " belongs to Core")
			end
		end
		for frameKey, frame in pairs(global.frames) do
			if frame.features and frame.features[spec.key] then
				fail("frames[" .. tostring(frameKey) .. "].features already has this key")
			end
		end
	end
	if spec.global and global[spec.global.key] ~= nil then
		fail("global." .. spec.global.key .. " is taken")
	end
	for scope, entries in pairs(spec.state or {}) do
		if not STATE_SCOPES[scope] then
			fail("unknown state scope " .. tostring(scope))
		end
		for name in pairs(entries) do
			local claimed = scope == "global" and spec.global and spec.global.key == name
			if claimed or (G_RLF.defaults[scope] and G_RLF.defaults[scope][name] ~= nil) then
				fail(scope .. "." .. name .. " is taken")
			end
		end
	end
end

--- A module's view of its own settings and state.
---@class RLF_ModuleSettingsHandle
---@field key string
---@field spec RLF_ModuleSettingsSpec
local Handle = {}
Handle.__index = Handle

--- This module's settings on one frame. The live table: writes are saved.
---@param frameId integer
---@return table?
function Handle:Frame(frameId)
	return G_RLF.DbAccessor:Feature(frameId, self.key)
end

--- This module's settings in the frame config a renderer is given. Empty when
--- there is none. Read-only for renderers.
---@param frameConfig? RLF_FrameConfig
---@return table
function Handle:In(frameConfig)
	local features = frameConfig and frameConfig.features
	return features and features[self.key] or {}
end

--- Settings for code that builds frame-agnostic payloads: the first frame with
--- the feature enabled, else the Main frame.
---@return table?
function Handle:Active()
	return G_RLF.DbAccessor:AnyFeatureConfig(self.key)
end

---@return integer[] ids Every frame ID, ascending
function Handle:FrameIds()
	local ids = {}
	for id in pairs(G_RLF.db.global.frames) do
		if type(id) == "number" then
			ids[#ids + 1] = id
		end
	end
	table.sort(ids)
	return ids
end

--- Does any frame have the feature enabled?
---@return boolean
function Handle:IsShownByAnyFrame()
	return G_RLF.DbAccessor:IsFeatureNeededByAnyFrame(self.key)
end

--- Should the module run: does a frame show the feature, or does someone subscribe
--- to its public events?
---@return boolean
function Handle:IsNeeded()
	return self:IsShownByAnyFrame() or G_RLF.FeatureRegistry:HasPublicSubscriber(self.key)
end

--- Turn the feature on or off for a frame and enable or disable the module to match.
---@param frameId integer
---@param enabled boolean
function Handle:SetEnabled(frameId, enabled)
	local config = self:Frame(frameId)
	if not config then
		return
	end
	config.enabled = enabled
	G_RLF.DbAccessor:UpdateFeatureModuleState(self.key)
end

--- A copy of the defaults a new frame gets for this feature.
---@return table
function Handle:FrameDefaults()
	return copy(G_RLF.db.defaults.global.frames["**"].features[self.key])
end

--- This module's account-wide settings. The live table: writes are saved.
---@return table
function Handle:Global()
	local declared = self.spec.global
	if not declared then
		error("ModuleSettings: " .. self.key .. " registered no global settings", 2)
	end
	return G_RLF.db.global[declared.key]
end

--- Has Core opened the database? False until Core's OnInitialize.
---@return boolean
function Handle:IsReady()
	return G_RLF.db ~= nil
end

--- Add this module's own page to the root of the options, for settings that are
--- not per frame. Per-frame options go through FeatureRegistry.
---@param group table AceConfig group
function Handle:AddOptions(group)
	if G_RLF.options.args[self.key] then
		error("ModuleSettings: options." .. self.key .. " is taken", 2)
	end
	G_RLF.options.args[self.key] = group
end

--- A persistent cache or data table this module registered. Always the live
--- table, never a copy: modules update it in place.
---@param scope "global"|"char"|"locale"
---@param name string
---@return table
function Handle:State(scope, name)
	local entries = self.spec.state and self.spec.state[scope]
	if not entries or entries[name] == nil then
		error("ModuleSettings: " .. self.key .. " registered no state " .. tostring(scope) .. "." .. tostring(name), 2)
	end
	return G_RLF.db[scope][name]
end

--- Should a row built from these feature settings carry an icon?
---@param config table
---@return boolean
function Handle:ShowsIcon(config)
	return not not (config.enableIcon and not self:CoreOption("hideAllIcons"))
end

--- Read one of the account-wide Core options listed in CORE_OPTIONS.
---@param name "hideAllIcons"|"showOneQuantity"|"showBagBankCounts"
---@return boolean
function Handle:CoreOption(name)
	if not CORE_OPTIONS[name] then
		error("ModuleSettings: " .. tostring(name) .. " is not a Core option modules may read", 2)
	end
	return G_RLF.db.global.misc[name]
end

--- Has the frame turned off all row interaction? Features that need it warn in
--- their options.
---@param frameId integer
---@return boolean
function Handle:AllInteractionDisabled(frameId)
	return G_RLF.DbAccessor:AllInteractionDisabled(frameId)
end

--- The styling in the frame config a renderer is given. Empty when there is
--- none. Read-only for renderers.
---@param frameConfig? RLF_FrameConfig
---@return table
function Handle:StylingIn(frameConfig)
	return frameConfig and frameConfig.styling or {}
end

--- A copy of a frame's styling, for options that preview something at the
--- frame's own sizes.
---@param frameId integer
---@return RLF_ConfigStyling
function Handle:FrameStyling(frameId)
	return copy(G_RLF.DbAccessor:Styling(frameId))
end

--- A copy of the Main frame's styling, for payloads that still size or color
--- themselves. Transitional: #707 removes it with the last such payload.
---@return RLF_ConfigStyling
function Handle:MainStyling()
	return self:FrameStyling(G_RLF.Frames.MAIN)
end

--- Declare what a module owns and add its defaults to the database defaults.
--- The keys are the paths in SavedVariables, so renaming one orphans saved data.
---@class RLF_ModuleSettingsSpec
---@field key string Feature key: frames[id].features[key]
---@field frameDefaults? table Per-frame settings the module owns; omit for a module with none
---@field mainFrameEnabled? boolean Enabled on the Main frame by default; new frames never are
---@field mainFrameInherits? boolean Declare no Main frame entry, so it takes the new-frame defaults
---@field keepUntilDismissed? boolean The feature offers Core's keep-until-dismissed toggle
---@field global? { key: string, defaults: table } Account-wide settings at db.global[key]
---@field state? table<"global"|"char"|"locale", table<string, table>> Caches and data at db[scope][name]

---@param spec RLF_ModuleSettingsSpec
---@return RLF_ModuleSettingsHandle
function ModuleSettings:Register(spec)
	validate(self, spec)

	local global = G_RLF.defaults.global
	if spec.frameDefaults then
		if not spec.mainFrameInherits then
			local mainFeatures = global.frames[G_RLF.Frames.MAIN].features
			mainFeatures[spec.key] = frameFeatureDefaults(spec, spec.mainFrameEnabled == true)
		end
		global.frames["**"].features[spec.key] = frameFeatureDefaults(spec, false)
	end
	if spec.global then
		global[spec.global.key] = copy(spec.global.defaults)
	end
	for scope, entries in pairs(spec.state or {}) do
		G_RLF.defaults[scope] = G_RLF.defaults[scope] or {}
		for name, defaults in pairs(entries) do
			G_RLF.defaults[scope][name] = copy(defaults)
		end
	end

	local handle = setmetatable({ key = spec.key, spec = spec }, Handle)
	self.handles[spec.key] = handle
	return handle
end

---@param key string
---@return RLF_ModuleSettingsHandle
function ModuleSettings:Get(key)
	local handle = self.handles[key]
	if not handle then
		error("ModuleSettings: nothing registered for " .. tostring(key), 2)
	end
	return handle
end

--- Read another module's settings on a frame: a copy, or nil when the feature or
--- the frame does not exist. Transitional: Summaries reads Item Loot's junk coin
--- setting this way until it becomes an event consumer (#708).
---@param key string
---@param frameId integer
---@return table?
function ModuleSettings:Peek(key, frameId)
	-- rawget: indexing a missing frame would create it from the "**" defaults.
	local frame = rawget(G_RLF.db.global.frames, frameId)
	local config = frame and frame.features and frame.features[key]
	return config and copy(config) or nil
end

G_RLF.ModuleSettings = ModuleSettings

return ModuleSettings
