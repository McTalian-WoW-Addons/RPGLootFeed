--- Give a spec namespace the real ModuleSettings service and one module's real
--- registration. The handle reads through ns.DbAccessor and ns.db, so a spec
--- controls settings by mocking those.
---@param ns table
---@param moduleDir string Folder under RPGLootFeed/Features, e.g. "Money"
---@param key string Feature key, e.g. "money"
---@return RLF_ModuleSettingsHandle
return function(ns, moduleDir, key)
	ns.Frames = ns.Frames or { MAIN = 1 }
	-- Item Loot's registration builds some defaults from utils/Enums.lua helpers.
	ns.HighlightCorner = ns.HighlightCorner or { BOTTOMRIGHT = "BOTTOMRIGHT" }
	for _, name in ipairs({
		"DefaultItemTypeSettings",
		"DefaultItemHighlightColors",
		"DefaultItemHighlightStyles",
		"DefaultItemHighlightCorners",
		"DefaultItemHighlightIcons",
	}) do
		ns[name] = ns[name] or function()
			return {}
		end
	end
	ns.defaults = ns.defaults
		or { global = { frames = { [ns.Frames.MAIN] = { features = {} }, ["**"] = { features = {} } } } }
	if not ns.ModuleSettings then
		assert(loadfile("RPGLootFeed/config/ModuleSettings.lua"))("TestAddon", ns)
	end
	assert(loadfile("RPGLootFeed/Features/" .. moduleDir .. "/" .. moduleDir .. "Settings.lua"))("TestAddon", ns)
	return ns.ModuleSettings:Get(key)
end
