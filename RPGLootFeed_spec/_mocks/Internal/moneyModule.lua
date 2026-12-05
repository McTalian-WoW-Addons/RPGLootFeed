--- A Money module on a minimal namespace, for the module and renderer specs. Returns the
--- namespace, the module and what it did.
---@diagnostic disable: need-check-nil
local assert = require("luassert")
local useModuleSettings = require("RPGLootFeed_spec._mocks.Internal.moduleSettings")

---@return table ns
---@return RLF_Money Money
---@return { published: table[], muteCalls: string[], renderers: table<string, RLF_Renderer>, subscribed: boolean }
return function()
	local seen = { published = {}, muteCalls = {}, renderers = {}, subscribed = false }
	local muteCalls = seen.muteCalls
	local ns, Money, sendMessageSpy, logWarnSpy
	sendMessageSpy = function() end
	logWarnSpy = function() end

	-- Build a minimal ns from scratch – no nsMocks framework needed.
	-- Only the fields actually referenced by Money.lua, LootElementBase.lua,
	-- and TextTemplateEngine.lua are included; everything else is intentionally absent.
	ns = {
		DefaultIcons = { MONEY = 132279, MONEY_SILVER = 132280, MONEY_COPPER = 132281 },
		ItemQualEnum = { Poor = 0 },
		FeatureModule = { Money = "Money" },
		WoWAPI = { Money = {} },
		-- Closure wrappers call these as G_RLF:Method(...).
		LogDebug = function() end,
		LogWarn = logWarnSpy,
		-- RGBAToHexFormat referenced in TextTemplateEngine for colored elements.
		RGBAToHexFormat = function()
			return "|cFFFFFFFF"
		end,
		-- L used by TextTemplateEngine AbbreviateNumber.
		L = {
			ThousandAbbrev = "K",
			MillionAbbrev = "M",
			BillionAbbrev = "B",
		},
		SendMessage = sendMessageSpy,
		-- Runtime lookups by LootElementBase:fromPayload() and lifecycle methods.
		db = {
			global = {
				animations = { exit = { fadeOutDelay = 3 } },
				money = {
					enabled = true,
					accountantMode = false,
					showMoneyTotal = true,
					abbreviateTotal = false,
					enableIcon = true,
					overrideMoneyLootSound = false,
					moneyLootSound = "",
					onlyIncome = false,
				},
				misc = { hideAllIcons = false, showOneQuantity = false },
			},
		},
		DbAccessor = {
			IsFeatureNeededByAnyFrame = function()
				return true
			end,
			AnyFeatureConfig = function(_, featureKey)
				if featureKey == "money" then
					return ns.db.global.money
				end
				return nil
			end,
			Animations = function(_, frameId)
				return ns.db.global.animations
			end,
		},
		Frames = { MAIN = 1 },
		FeatureModule = { Money = "Money" },
	}

	-- One frame, whose Money settings are the table above.
	ns.db.global.frames = { [1] = { features = { money = ns.db.global.money } } }
	ns.DbAccessor.Feature = function(_, frameId, featureKey)
		local frame = ns.db.global.frames[frameId]
		return frame and frame.features[featureKey]
	end

	-- Load real LootElementBase so elements are fully constructed.
	assert(loadfile("RPGLootFeed/Features/_Internals/LootElementBase.lua"))("TestAddon", ns)
	assert(loadfile("RPGLootFeed/utils/FeatureRegistry.lua"))("TestAddon", ns)
	assert.is_not_nil(ns.LootElementBase)

	-- Load TextTemplateEngine before Money.lua so the DI entry exists.
	assert(loadfile("RPGLootFeed/Features/_Internals/TextTemplateEngine.lua"))("TestAddon", ns)
	assert.is_not_nil(ns.TextTemplateEngine)

	-- Setup minimal DI container so FeatureBase mock resolves deps.
	ns.DI = {
		registry = {},
		Register = function(self, k, v)
			self.registry[k] = v
		end,
		Resolve = function(self, k)
			return self.registry[k]
		end,
	}
	ns.DI:Register("LootElementBase", ns.LootElementBase)
	ns.DI:Register("DefaultIcons", ns.DefaultIcons)
	ns.DI:Register("ItemQualEnum", ns.ItemQualEnum)
	ns.DI:Register("TextTemplateEngine", ns.TextTemplateEngine)
	ns.DI:Register("WoWAPI.Money", {
		IsValidEvent = function()
			return true
		end,
		GetCoinTextureString = function(amount)
			local gold = math.floor(amount / 10000)
			local silver = math.floor((amount % 10000) / 100)
			local copper = amount % 100
			return string.format("%dg %ds %dc", gold, silver, copper)
		end,
		GetMoney = function()
			return 1500000 -- 150 gold default
		end,
	})
	ns.DI:Register("SoundService", {
		PlaySound = function()
			return true
		end,
		BeginMoneyLootMute = function() end,
		EndMoneyLootMute = function() end,
		ReleaseMoneyLootMute = function() end,
	})

	-- Mock FeatureBase – returns a minimal stub module so Money tests
	-- are completely independent of AceAddon plumbing.  The stub resolves
	-- DI dependencies and injects logging methods.
	ns.FeatureBase = {
		new = function(_, name, depsOrMixin, ...)
			local deps = {}
			local mixins = {}
			if type(depsOrMixin) == "table" then
				deps = depsOrMixin
				mixins = { ... }
			else
				mixins = { depsOrMixin, ... }
			end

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

			-- Resolve DI dependencies from ns.DI
			for fieldName, depName in pairs(deps.di or {}) do
				module[fieldName] = ns.DI and ns.DI:Resolve(depName)
			end

			-- Inject logging that delegates to ns logging spies
			if deps.logging then
				module.LogDebug = function(self, msg, src, typ, ...)
					(ns.LogDebug or function() end)(msg, src or "TestAddon", typ or self.moduleName, ...)
				end
				module.LogInfo = function(self, msg, src, typ, ...)
					(ns.LogInfo or function() end)(msg, src or "TestAddon", typ or self.moduleName, ...)
				end
				module.LogWarn = function(self, msg, src, typ, ...)
					(ns.LogWarn or function() end)(msg, src or "TestAddon", typ or self.moduleName, ...)
				end
				module.LogError = function(self, msg, src, typ, ...)
					(ns.LogError or function() end)(msg, src or "TestAddon", typ or self.moduleName, ...)
				end
			end

			return module
		end,
	}

	useModuleSettings(ns, "Money", "money")
	-- Load Money – the FeatureBase mock above resolves DI deps and injects logging.
	Money = assert(loadfile("RPGLootFeed/Features/Money/Money.lua"))("TestAddon", ns)

	-- Override DI-resolved mocks for full test isolation per test run.
	Money.moneyApi = {
		IsValidEvent = function()
			return true
		end,
		GetCoinTextureString = function(amount)
			local gold = math.floor(amount / 10000)
			local silver = math.floor((amount % 10000) / 100)
			local copper = amount % 100
			return string.format("%dg %ds %dc", gold, silver, copper)
		end,
		GetMoney = function()
			return 1500000 -- 150 gold default
		end,
		GetGoldAmountSymbol = function()
			return "g"
		end,
		GetSilverAmountSymbol = function()
			return "s"
		end,
		GetCopperAmountSymbol = function()
			return "c"
		end,
	}
	Money.soundService = {
		PlaySound = function()
			return true
		end,
		BeginMoneyLootMute = function()
			table.insert(muteCalls, "begin")
		end,
		EndMoneyLootMute = function()
			table.insert(muteCalls, "end")
		end,
		ReleaseMoneyLootMute = function()
			table.insert(muteCalls, "release")
		end,
	}

	-- FeatureBase puts each module on the namespace.
	ns.Money = Money
	ns.PublicAPI = {
		HasSubscribers = function()
			return seen.subscribed
		end,
		RegisterRenderer = function(eventType, renderer)
			seen.renderers[eventType] = renderer
			return true
		end,
	}
	Money.publicStream = {
		Publish = function(_, event)
			table.insert(seen.published, event)
			return true
		end,
	}
	assert(loadfile("RPGLootFeed/Features/Money/MoneyRenderer.lua"))("TestAddon", ns)
	assert(loadfile("RPGLootFeed/Features/Money/Register.lua"))("TestAddon", ns)

	return ns, Money, seen
end
