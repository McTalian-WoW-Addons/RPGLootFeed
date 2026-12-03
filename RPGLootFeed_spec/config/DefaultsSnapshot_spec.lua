--- Module settings registration (#710) must not move or change a saved setting.
--- The database defaults, assembled from Core and every registered module, have
--- to equal the snapshot taken before registration existed: same paths and same
--- defaults mean AceDB reads existing SavedVariables as before. Edit
--- fixtures/defaults_snapshot.lua only when a default is meant to change.
local nsMocks = require("RPGLootFeed_spec._mocks.Internal.addonNamespace")
local assert = require("luassert")
local busted = require("busted")
local describe = busted.describe
local it = busted.it

local function read(path)
	local handle = assert(io.open(path, "r"))
	local content = handle:read("*a")
	handle:close()
	return content
end

--- Every *Settings.lua the feature include chain loads, in load order.
local function settingsFiles()
	local files = {}
	for include in read("RPGLootFeed/Features/features.xml"):gmatch('<Include file="([^"]+)"') do
		local dir = include:match("^(.*)/")
		for script in read("RPGLootFeed/Features/" .. include):gmatch('<Script file="([^"]-Settings%.lua)"') do
			files[#files + 1] = "RPGLootFeed/Features/" .. dir .. "/" .. script
		end
	end
	return files
end

describe("database defaults", function()
	it("equal the snapshot once every module has registered", function()
		local ns = nsMocks:unitLoadedAfter(nsMocks.LoadSections.Utils)
		for _, file in ipairs({
			"config/ConfigOptions.lua",
			"config/Features/Features.lua",
			"config/ModuleSettings.lua",
			"Features/OpenContainers/OpenContainersConfig.lua",
		}) do
			assert(loadfile("RPGLootFeed/" .. file))("TestAddon", ns)
		end
		local files = settingsFiles()
		assert.is_true(#files > 0)
		for _, file in ipairs(files) do
			assert(loadfile(file))("TestAddon", ns)
		end

		local snapshot = assert(loadfile("RPGLootFeed_spec/config/fixtures/defaults_snapshot.lua"))()
		assert.same(snapshot, ns.defaults)
	end)
end)
