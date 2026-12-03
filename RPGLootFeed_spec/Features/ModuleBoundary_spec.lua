--- Feature modules reach saved settings only through ModuleSettings (#710), so
--- each can become its own addon (#716). Core's own files under _Internals are
--- not modules.
local featureRegistrations = require("RPGLootFeed_spec._mocks.Internal.featureRegistrations")
local assert = require("luassert")
local busted = require("busted")
local describe = busted.describe
local it = busted.it

local FORBIDDEN = { "G_RLF%.db%f[^%w_]", "ns%.db%f[^%w_]", "DbAccessor" }

local function read(path)
	local handle = assert(io.open(path, "r"))
	local content = handle:read("*a")
	handle:close()
	return content
end

--- Every script of every feature module, from the include chain, plus the
--- Reputation helpers that still live in utils/.
local function moduleScripts()
	local scripts = { "RPGLootFeed/utils/ReputationHelpers.lua" }
	for include in read("RPGLootFeed/Features/features.xml"):gmatch('<Include file="([^"]+)"') do
		local dir = include:match("^(.*)/")
		if dir ~= "_Internals" then
			for script in read("RPGLootFeed/Features/" .. include):gmatch('<Script file="([^"]+)"') do
				scripts[#scripts + 1] = "RPGLootFeed/Features/" .. dir .. "/" .. script
			end
		end
	end
	return scripts
end

describe("feature module boundary", function()
	it("finds the module scripts", function()
		assert.is_true(#moduleScripts() > 40)
	end)

	it("keeps G_RLF.db and DbAccessor out of every module", function()
		local offences = {}
		for _, path in ipairs(moduleScripts()) do
			local number = 0
			for line in (read(path) .. "\n"):gmatch("([^\n]*)\n") do
				number = number + 1
				local code = line:gsub("%-%-.*$", "") .. " "
				for _, pattern in ipairs(FORBIDDEN) do
					if code:find(pattern) then
						offences[#offences + 1] = path .. ":" .. number .. ": " .. line
						break
					end
				end
			end
		end
		assert.same({}, offences)
	end)

	it("derives every feature's settings key and module name from its registration", function()
		local ns = featureRegistrations()
		local expected = {
			ItemLoot = "itemLoot",
			PartyLoot = "partyLoot",
			Currency = "currency",
			Money = "money",
			Experience = "experience",
			Reputation = "reputation",
			Professions = "profession",
			TravelPoints = "travelPoints",
			Transmog = "transmog",
			LootRolls = "lootRolls",
			Summaries = "summaries",
			QuestObjectives = "questObjectives",
			Discoveries = "discoveries",
		}

		assert.same(expected, ns.FeatureKeyForType)
		for moduleName, key in pairs(expected) do
			assert.equal(moduleName, ns.FeatureRegistry.features[key].module.moduleName)
		end
	end)
end)
