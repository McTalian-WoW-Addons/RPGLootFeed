--- A Currency module and its renderer on a minimal namespace. Returns the namespace, the
--- module and what it did.
---@diagnostic disable: need-check-nil
local assert = require("luassert")
local busted = require("busted")
local spy = busted.spy
local useModuleSettings = require("RPGLootFeed_spec._mocks.Internal.moduleSettings")

-- Defaults represent a Retail client; tests override individual methods as needed.
local function makeDefaultAdapter()
	return {
		GetExpansionLevel = function()
			return 10 -- above BFA (8) → CURRENCY_DISPLAY_UPDATE path
		end,
		IssecretValue = function()
			return false
		end,
		HasGetCurrencyLinkAPI = function()
			return true
		end,
		GetCurrencyInfo = function(id)
			return {
				currencyID = id or 123,
				description = "An awesome currency",
				iconFileID = 123456,
				quantity = 5,
				quality = 2,
				maxQuantity = 0,
				totalEarned = 0,
			}
		end,
		GetBasicCurrencyInfo = function(_, amount)
			return { displayAmount = amount or 1 }
		end,
		GetCurrencyLinkFromLib = function(id)
			return "|c12345678|Hcurrency:" .. (id or 123) .. "|h[Test Currency]|h|r"
		end,
		GetCurrencyLinkFromGlobal = function(id)
			return "|c12345678|Hcurrency:" .. (id or 123) .. "|h[Test Currency]|h|r"
		end,
		GetAccountWideHonorCurrencyID = function()
			return 1901
		end,
		GetLifetimeHonorText = function()
			return "Lifetime Honor"
		end,
		GetPerksProgramCurrencyID = function()
			return 3008
		end,
		GetUnitHonorLevel = function()
			return 5
		end,
		GetUnitHonorMax = function()
			return 500
		end,
		GetUnitHonor = function()
			return 100
		end,
		GetCurrencyGainedMultiplePattern = function()
			return "You receive currency: %s x%d."
		end,
		GetCurrencyGainedMultipleBonusPattern = function()
			return "You receive currency: %s x%d. (Bonus Objective)"
		end,
		GenericTraitToggle = function() end,
	}
end

---@return table ns
---@return RLF_Currency Currency
---@return { published: table[], renderers: table<string, RLF_Renderer> }
return function()
	local seen = { published = {}, renderers = {} }
	local ns
	ns = {
		FeatureModule = { Currency = "Currency" },
		Expansion = { TBC = 2, WOTLK = 3, BFA = 8 },
		ItemQualEnum = { Rare = 3 },
		DefaultIcons = { MONEY = 132279 },
		LogDebug = spy.new(function() end),
		LogInfo = spy.new(function() end),
		LogWarn = spy.new(function() end),
		IsRetail = function()
			return false
		end,
		IsForever = function()
			return false
		end,
		-- Distinct per color, so tests can tell which one was used.
		RGBAToHexFormat = function(_, r, g, b)
			return string.format("<%s%s%s>", r, g, b)
		end,
		ExtractCurrencyID = function(_, msg)
			local id = msg:match("|Hcurrency:(%d+):")
			return id and tonumber(id) or nil
		end,
		SendMessage = function() end,
		-- Runtime lookup; tests override per-test as needed.
		hiddenCurrencies = {},
		L = { ClickToOpenCloakTree = "Open Cloak Tree", Currency = "Currency" },
		db = {
			global = {
				animations = { exit = { fadeOutDelay = 3 } },
				currency = {
					enabled = true,
					enableIcon = true,
					currencyTotalTextEnabled = true,
					currencyTotalTextColor = { 0.5, 0.5, 0.5, 1 },
					currencyTotalTextWrapChar = 2,
					lowerThreshold = 0.25,
					upperThreshold = 0.75,
					lowestColor = { 1, 0, 0, 1 },
					midColor = { 1, 1, 0, 1 },
					upperColor = { 0, 1, 0, 1 },
					ignoreCurrencyIds = {},
				},
				misc = { hideAllIcons = false, showOneQuantity = false },
			},
		},
		DbAccessor = {
			IsFeatureNeededByAnyFrame = function()
				return true
			end,
			Animations = function()
				return ns.db.global.animations
			end,
		},
		Frames = { MAIN = 1 },
	}

	-- One frame, whose Currency settings are the table above.
	ns.db.global.frames = { [1] = { features = { currency = ns.db.global.currency } } }
	ns.DbAccessor.AnyFeatureConfig = function()
		return ns.db.global.currency
	end
	ns.DbAccessor.Feature = function(_, frameId, featureKey)
		local frame = ns.db.global.frames[frameId]
		return frame and frame.features[featureKey]
	end

	ns.DI = {
		registry = {},
		Register = function(self, name, instance)
			self.registry[name] = instance
		end,
		Resolve = function(self, name)
			return self.registry[name]
		end,
	}
	assert(loadfile("RPGLootFeed/Features/_Internals/LootElementBase.lua"))("TestAddon", ns)
	assert(loadfile("RPGLootFeed/utils/FeatureRegistry.lua"))("TestAddon", ns)
	ns.DI:Register("WoWAPI.Currency", makeDefaultAdapter())
	ns.DI:Register("IsRetail", function()
		return false
	end)
	ns.DI:Register("IsForever", function()
		return false
	end)

	ns.FeatureBase = {
		new = function(_, name, deps)
			local module = {
				moduleName = name,
				Enable = function() end,
				Disable = function() end,
				IsEnabled = function()
					return true
				end,
				RegisterEvent = function() end,
				UnregisterEvent = function() end,
			}
			for fieldName, depName in pairs(deps.di or {}) do
				module[fieldName] = ns.DI:Resolve(depName)
			end
			for _, method in ipairs({ "LogDebug", "LogInfo", "LogWarn", "LogError" }) do
				module[method] = function(_, ...)
					local log = ns[method]
					if log then
						log(...)
					end
				end
			end
			return module
		end,
	}

	useModuleSettings(ns, "Currency", "currency")
	local Currency = assert(loadfile("RPGLootFeed/Features/Currency/Currency.lua"))("TestAddon", ns)

	-- FeatureBase puts each module on the namespace.
	ns.Currency = Currency
	ns.PublicAPI = {
		HasSubscribers = function()
			return false
		end,
		RegisterRenderer = function(eventType, renderer)
			seen.renderers[eventType] = renderer
			return true
		end,
	}
	assert(loadfile("RPGLootFeed/Features/Currency/CurrencyRenderer.lua"))("TestAddon", ns)
	assert(loadfile("RPGLootFeed/Features/Currency/Register.lua"))("TestAddon", ns)

	return ns, Currency, seen
end
