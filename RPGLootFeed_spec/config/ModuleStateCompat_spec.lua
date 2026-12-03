--- Reputation's caches and Open Containers' lists and item names are player data,
--- which the defaults snapshot cannot speak for. These specs start from saved
--- tables as an existing player has them and check that the modules, going
--- through their handles, read and update those very tables (#710).
local nsMocks = require("RPGLootFeed_spec._mocks.Internal.addonNamespace")
local assert = require("luassert")
local busted = require("busted")
local after_each = busted.after_each
local before_each = busted.before_each
local describe = busted.describe
local it = busted.it

describe("saved module data", function()
	local ns, saved

	local function load(path)
		return assert(loadfile("RPGLootFeed/" .. path))("TestAddon", ns)
	end

	before_each(function()
		ns = nsMocks:unitLoadedAfter(nsMocks.LoadSections.Utils)
		load("config/ConfigOptions.lua")
		load("config/Features/Features.lua")
		load("config/DbAccessors.lua")
		load("config/ModuleSettings.lua")
		load("Features/Reputation/ReputationSettings.lua")
		load("Features/OpenContainers/OpenContainersSettings.lua")

		-- The shape of RPGLootFeedDB for a player who has used both modules.
		saved = {
			global = {
				warbandFactions = {
					count = 1,
					cachedFactionDetailsById = {
						[2590] = {
							repType = 0x2002,
							rank = 7,
							standing = 1200,
							rankStandingMin = 0,
							rankStandingMax = 2500,
						},
					},
				},
				openContainers = {
					enabled = true,
					minFreeSlots = 2,
					allowList = { [7973] = true },
					blockList = { [5523] = true },
					seeded = true,
					itemNames = { [7973] = "Big-mouth Clam" },
					itemNamesLocale = "enUS",
				},
			},
			char = {
				repFactions = {
					count = 1,
					cachedFactionDetailsById = {
						[72] = {
							repType = 0x0001,
							rank = "Friendly",
							standing = 200,
							rankStandingMin = 0,
							rankStandingMax = 6000,
						},
					},
				},
			},
			locale = {
				factionMap = { Stormwind = 72 },
				accountWideFactionMap = { ["Council of Dornogal"] = 2590 },
			},
		}
		ns.db = { global = saved.global, char = saved.char, locale = saved.locale, defaults = ns.defaults }
	end)

	describe("handle", function()
		it("returns the saved tables themselves", function()
			local reputation = ns.ModuleSettings:Get("reputation")

			assert.equal(saved.global.warbandFactions, reputation:State("global", "warbandFactions"))
			assert.equal(saved.char.repFactions, reputation:State("char", "repFactions"))
			assert.equal(saved.locale.factionMap, reputation:State("locale", "factionMap"))
			assert.equal(saved.locale.accountWideFactionMap, reputation:State("locale", "accountWideFactionMap"))
			assert.equal(saved.global.openContainers, ns.ModuleSettings:Get("openContainers"):Global())
		end)
	end)

	describe("reputation caches", function()
		local RepUtils

		local originalReputationApi

		before_each(function()
			-- RepUtils asks the client which cache a faction belongs to.
			originalReputationApi = _G.C_Reputation
			_G.C_Reputation = {
				IsAccountWideReputation = function(factionId)
					return factionId == 2590
				end,
			}
			load("utils/ReputationHelpers.lua")
			RepUtils = ns.RepUtils
		end)

		after_each(function()
			_G.C_Reputation = originalReputationApi
		end)

		local scopes = {
			{ name = "character", id = 72, repType = "BaseFaction", rank = "Friendly", standing = 200 },
			{ name = "warband", id = 2590, repType = "Warband", rank = 7, standing = 1200 },
		}
		for _, scope in ipairs(scopes) do
			describe(scope.name, function()
				local cache, entry, repType

				before_each(function()
					cache = scope.name == "warband" and saved.global.warbandFactions or saved.char.repFactions
					entry = cache.cachedFactionDetailsById[scope.id]
					repType = RepUtils.RepType[scope.repType]
				end)

				it("reads the saved entry and count", function()
					assert.equal(entry, RepUtils.GetCachedFactionDetails(scope.id, repType))
					assert.equal(1, RepUtils.GetCount(repType))
				end)

				it("updates the saved entry in place", function()
					local fd = { rank = scope.rank, rankStandingMin = 0, rankStandingMax = 6000 }

					local delta = RepUtils.GetDeltaAndUpdateCache(scope.id, scope.standing + 75, fd, repType)

					assert.equal(75, delta)
					assert.equal(entry, cache.cachedFactionDetailsById[scope.id])
					assert.equal(scope.standing + 75, entry.standing)
					assert.equal(1, cache.count)
				end)

				it("adds a new faction to the saved cache and count", function()
					local details = { repType = repType, rank = 1, standing = 10 }

					RepUtils.InsertNewCacheEntry(999, details, repType)

					assert.equal(details, cache.cachedFactionDetailsById[999])
					assert.equal(2, cache.count)
					assert.equal(2, RepUtils.GetCount(repType))
				end)
			end)
		end
	end)

	describe("faction name maps", function()
		local Legacy

		before_each(function()
			load("utils/ReputationHelpers.lua")
			Legacy = load("Features/Reputation/LegacyChatParsingImpl.lua")
		end)

		it("looks names up in the saved maps", function()
			assert.equal(72, Legacy.GetLocaleFactionMapData("Stormwind", false))
			assert.equal(2590, Legacy.GetLocaleFactionMapData("Council of Dornogal", true))
		end)

		it("adds discovered factions to the saved maps", function()
			local map = saved.locale.factionMap
			Legacy._legacyAdapter = {
				HasRetailFactionDataAPI = function()
					return false
				end,
				GetFactionInfoByIndex = function()
					return nil
				end,
				ConvertFactionInfoByIndex = function(i)
					if i == 2 then
						return { name = "Ironforge", factionID = 47 }
					end
				end,
			}
			ns.IsRetail = function()
				return false
			end

			Legacy.buildFactionLocaleMap("Ironforge")

			assert.equal(map, saved.locale.factionMap)
			assert.same({ Stormwind = 72, Ironforge = 47 }, map)
		end)
	end)

	describe("open containers", function()
		it("keeps the saved lists, settings and item names", function()
			local data = ns.ModuleSettings:Get("openContainers"):Global()

			data.itemNames[5523] = "Small Barnacled Clam"
			data.allowList[5524] = true

			assert.equal("Small Barnacled Clam", saved.global.openContainers.itemNames[5523])
			assert.is_true(saved.global.openContainers.allowList[5524])
			assert.equal("Big-mouth Clam", saved.global.openContainers.itemNames[7973])
			assert.equal(2, data.minFreeSlots)
		end)
	end)
end)
