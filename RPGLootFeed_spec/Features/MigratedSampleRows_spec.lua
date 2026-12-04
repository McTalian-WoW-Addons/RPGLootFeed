--- The options preview rows of every module that reads its settings through
--- ModuleSettings: each builds, its closures run, and the frame's icon setting
--- applies.
local nsMocks = require("RPGLootFeed_spec._mocks.Internal.addonNamespace")
local useModuleSettings = require("RPGLootFeed_spec._mocks.Internal.moduleSettings")
local assert = require("luassert")
local busted = require("busted")
local after_each = busted.after_each
local before_each = busted.before_each
local describe = busted.describe
local it = busted.it

local MODULES = {
	{ dir = "Currency", key = "currency" },
	{ dir = "Experience", key = "experience" },
	{ dir = "ItemLoot", key = "itemLoot" },
	{ dir = "LootRolls", key = "lootRolls" },
	{ dir = "Money", key = "money" },
	{ dir = "PartyLoot", key = "partyLoot" },
	{ dir = "Professions", key = "profession" },
	{ dir = "Reputation", key = "reputation" },
	{ dir = "Transmog", key = "transmog" },
	{ dir = "TravelPoints", key = "travelPoints" },
}

describe("sample rows", function()
	local ns, features, payload
	local originalItemApi

	after_each(function()
		_G.C_Item = originalItemApi
	end)

	before_each(function()
		-- The item samples ask the client for an icon directly.
		originalItemApi = _G.C_Item
		_G.C_Item = {
			GetItemIconByID = function()
				return 134400
			end,
		}
		ns = nsMocks:unitLoadedAfter(nsMocks.LoadSections.ConfigFeaturePartyLoot)
		assert(loadfile("RPGLootFeed/config/DbAccessors.lua"))("TestAddon", ns)
		ns.RGBAToHexFormat = function()
			return "|cFFFFFFFF"
		end
		ns.DefaultIcons = setmetatable({}, {
			__index = function()
				return 134400
			end,
		})
		ns.TextTemplateEngine = {
			ProcessRowElements = function()
				return ""
			end,
			AbbreviateNumber = function(_, n)
				return tostring(n)
			end,
		}
		ns.LootElementBase = {
			fromPayload = function(_, p)
				payload = p
				return { Show = function() end }
			end,
		}
		features = ns.defaults.global.frames[ns.Frames.MAIN].features
		ns.db = {
			global = { frames = ns.defaults.global.frames, misc = { hideAllIcons = false, showOneQuantity = false } },
		}
		payload = nil
	end)

	for _, entry in ipairs(MODULES) do
		describe(entry.dir, function()
			local module

			before_each(function()
				module = {
					moduleName = entry.dir,
					IsEnabled = function()
						return true
					end,
					GenerateTextElements = function()
						return {}
					end,
				}
				module._settings = useModuleSettings(ns, entry.dir, entry.key)
				ns[entry.dir] = module
				if entry.dir == "Money" then
					ns.MoneyRenderer = {
						FormatText = function()
							return ""
						end,
						FormatAmountText = function()
							return ""
						end,
					}
				end
				ns.RepUtils = {
					ResolveRepIcon = function()
						return 134400
					end,
				}
				local path = "RPGLootFeed/Features/" .. entry.dir .. "/" .. entry.dir .. "Sample.lua"
				assert(loadfile(path))("TestAddon", ns)
			end)

			before_each(function()
				-- Loot Rolls declares no Main frame entry; a live frame inherits "**".
				features[entry.key] = features[entry.key] or ns.defaults.global.frames["**"].features[entry.key]
				features[entry.key].enabled = true
			end)

			it("builds a row whose display functions run", function()
				module:GetSampleRows(ns.Frames.MAIN, features)

				assert.is_true(payload.isSampleRow)
				assert.equal(134400, payload.icon)
				for _, field in ipairs({
					"textFn",
					"secondaryTextFn",
					"amountTextFn",
					"itemCountFn",
					"coinDataFn",
					"secondaryCoinDataFn",
				}) do
					if payload[field] then
						assert.has_no.errors(function()
							payload[field](0)
						end)
					end
				end
			end)

			it("drops the icon when the frame turns it off", function()
				features[entry.key].enableIcon = false

				module:GetSampleRows(ns.Frames.MAIN, features)

				assert.is_nil(payload.icon)
			end)
		end)
	end
end)
