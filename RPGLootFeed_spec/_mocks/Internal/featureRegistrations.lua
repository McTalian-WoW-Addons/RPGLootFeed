--- Every feature's real Register.lua run through the real FeatureRegistry, with a
--- stand-in for each module. Specs get the same key maps the client builds.
---@return table ns A namespace holding FeatureRegistry and FeatureKeyForType
return function()
	local ns = setmetatable({ FeatureModule = {}, mainFeatureOrder = {} }, {
		__index = function(t, name)
			local module = { moduleName = name }
			rawset(t, name, module)
			return module
		end,
	})
	assert(loadfile("RPGLootFeed/utils/FeatureRegistry.lua"))("TestAddon", ns)

	local function read(path)
		local handle = assert(io.open(path, "r"))
		local content = handle:read("*a")
		handle:close()
		return content
	end
	for include in read("RPGLootFeed/Features/features.xml"):gmatch('<Include file="([^"]+)"') do
		local dir = include:match("^(.*)/")
		if read("RPGLootFeed/Features/" .. include):find('"Register.lua"', 1, true) then
			assert(loadfile("RPGLootFeed/Features/" .. dir .. "/Register.lua"))("TestAddon", ns)
		end
	end
	return ns
end
