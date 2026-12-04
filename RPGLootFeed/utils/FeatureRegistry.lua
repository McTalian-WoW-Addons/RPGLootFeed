---@type string, table
local addonName, ns = ...

---@class G_RLF
local G_RLF = ns

--- Central registry for feature modules.
---
--- Each feature calls Register() at the bottom of its module file to
--- self-register into FeatureModule, mainFeatureOrder, Logger metadata,
--- config table references, and sample row factories — eliminating the
--- need to edit Enums.lua, config/Features/Features.lua, Logger.lua,
--- or SampleRows.lua when adding a new feature.
---
---@class RLF_FeatureRegistry
G_RLF.FeatureLogMetadata = {}
--- Maps a loot element's .type (a feature module's name) to the key of its settings
--- in db.global.frames[id].features. Filled by Register().
---@type table<string, string>
G_RLF.FeatureKeyForType = {}
G_RLF.mainFeatureOrder = G_RLF.mainFeatureOrder or {}

G_RLF.FeatureRegistry = {
	---@type table<string, RLF_FeatureRegistration>
	features = {},
}

---@class RLF_FeatureRegistration
---@field module RLF_Module The AceModule instance
---@field key string Config key used by DbAccessor:AnyFeatureConfig (e.g. "itemLoot")
---@field order number Position in mainFeatureOrder
---@field logColorARGB string ARGB hex for Logger type tag (combined with logAbbrev to form "|cARGB[ABBREV]|r")
---@field logAbbrev string Short abbreviation for Logger (e.g. "ITEM")
---@field config? table AceConfig options table
---@field sampleRows? fun(): table[] Sample row factory for options preview
---@field publicEvents? boolean False keeps the feature's type off the public event API
---@field publishesEvents? boolean The module publishes public events, so a subscriber to its
---       type enables it. Transitional: every public type does once #707 lands
---@field beta? boolean Feature still under active development: its options group is
---       labeled and carries a notice, and its default must be disabled

--- Tag appended to a beta feature's options group heading.
---@return string
function G_RLF.FeatureRegistry:BetaTag()
	return " |cFF00CCFF[" .. G_RLF.L["Beta"] .. "]|r"
end

--- Notice shown at the top of a beta feature's options group.
---@return string
function G_RLF.FeatureRegistry:BetaNotice()
	return "|cFF00CCFF" .. G_RLF.L["BetaModuleNotice"] .. "|r"
end

--- Is this feature key registered as beta?
---@param key string
---@return boolean
function G_RLF.FeatureRegistry:IsBeta(key)
	local registration = self.features[key]
	return registration ~= nil and registration.beta == true
end

--- Keys of every feature registered as beta.
---@return string[]
function G_RLF.FeatureRegistry:BetaKeys()
	local keys = {}
	for key, registration in pairs(self.features) do
		if registration.beta then
			table.insert(keys, key)
		end
	end
	table.sort(keys)
	return keys
end

--- Does someone subscribe to the events this feature publishes?
---@param key string
---@return boolean
function G_RLF.FeatureRegistry:HasPublicSubscriber(key)
	local registration = self.features[key]
	if not registration or not registration.publishesEvents then
		return false
	end
	return G_RLF.PublicAPI.HasSubscribers(registration.module.moduleName)
end

--- Register a feature module with the addon infrastructure.
--- Must be called after the module is created but before AceAddon enable.
---@param opts RLF_FeatureRegistration
function G_RLF.FeatureRegistry:Register(opts)
	if not opts or not opts.module then
		return
	end

	local name = opts.module.moduleName
	if not name then
		return
	end

	-- ── FeatureModule enum ─────────────────────────────────────────────────
	G_RLF.FeatureModule[name] = name
	G_RLF.FeatureKeyForType[name] = opts.key

	-- ── mainFeatureOrder ───────────────────────────────────────────────────
	if opts.order then
		G_RLF.mainFeatureOrder[name] = opts.order
	end

	-- ── Logger metadata ────────────────────────────────────────────────────
	if opts.logColorARGB and opts.logAbbrev then
		G_RLF.FeatureLogMetadata[name] = {
			color = "|c" .. opts.logColorARGB .. "[" .. opts.logAbbrev .. "]|r",
			abbrev = opts.logAbbrev,
		}
	end

	-- ── Config table (explicit or auto-detected from module) ──────────────
	local featureModule = opts.module
	local configFn = opts.config
	if not configFn and featureModule.BuildConfigArgs then
		configFn = function(frameId, order)
			return featureModule:BuildConfigArgs(frameId, order)
		end
	end
	-- Beta features get their label and notice here rather than in each config
	-- builder, so every future beta module inherits both for free.
	if configFn and opts.beta then
		local buildArgs = configFn
		configFn = function(frameId, order)
			local group = buildArgs(frameId, order)
			if type(group) ~= "table" then
				return group
			end
			if type(group.name) == "string" then
				group.name = group.name .. G_RLF.FeatureRegistry:BetaTag()
			end
			group.args = group.args or {}
			group.args.betaModuleNotice = {
				type = "description",
				name = G_RLF.FeatureRegistry:BetaNotice(), -- nocheck
				fontSize = "medium",
				-- Ahead of every builder's own args, which start at 0.5 at the earliest.
				order = 0.01,
			}
			return group
		end
	end
	if configFn then
		G_RLF._featureConfigs = G_RLF._featureConfigs or {}
		G_RLF._featureConfigs[opts.key] = configFn
	end

	-- ── Sample rows (explicit or auto-detected from module) ───────────────
	local sampleFn = opts.sampleRows
	if not sampleFn and featureModule.GetSampleRows then
		sampleFn = function(frame, features)
			return featureModule:GetSampleRows(frame, features)
		end
	end
	if sampleFn then
		G_RLF._featureSampleRows = G_RLF._featureSampleRows or {}
		G_RLF._featureSampleRows[name] = sampleFn
	end

	-- Store full metadata
	self.features[opts.key] = opts
end

return {}
