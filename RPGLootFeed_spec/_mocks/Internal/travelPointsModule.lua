--- An TravelPoints module and its renderer on a minimal namespace. Returns the namespace, the
--- module and what it did.
---@diagnostic disable: need-check-nil
local busted = require("busted")
local spy = busted.spy
local useModuleSettings = require("RPGLootFeed_spec._mocks.Internal.moduleSettings")

---@return table ns
---@return RLF_TravelPoints TravelPoints
---@return { published: table[], renderers: table<string, RLF_Renderer> }
return function()
	local seen = { published = {}, renderers = {} }
	local ns
	ns = {
		FeatureModule = { TravelPoints = "TravelPoints" },
		ItemQualEnum = { Common = 1 },
		DefaultIcons = { TRAVELPOINTS = 132278 },
		LogDebug = spy.new(function() end),
		LogInfo = spy.new(function() end),
		LogWarn = spy.new(function() end),
		IsRetail = function()
			return true
		end,
		IsForever = function()
			return false
		end,
		-- Distinct per color, so tests can tell which one was used.
		RGBAToHexFormat = function(_, r, g, b)
			return string.format("<%s%s%s>", r, g, b)
		end,
		SendMessage = function() end,
		L = { ["Travel Points"] = "Travel Points" },
		db = {
			global = {
				animations = { exit = { fadeOutDelay = 3 } },
				travelPoints = {
					enabled = true,
					enableIcon = true,
					textColor = { 1, 0, 1, 1 },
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

	-- One frame, whose TravelPoints settings are the table above.
	ns.db.global.frames = { [1] = { features = { travelPoints = ns.db.global.travelPoints } } }
	ns.DbAccessor.AnyFeatureConfig = function()
		return ns.db.global.travelPoints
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
	ns.DI:Register("WoWAPI.TravelPoints", {
		GetMonthlyActivitiesPointsLabel = function()
			return "Traveler's Log"
		end,
		GetPerksActivityInfo = function()
			return { thresholdContributionAmount = 20 }
		end,
		-- 10 earned already, then this activity's 20: 30 of 150.
		GetPerksActivitiesInfo = function()
			return {
				activities = {
					{ ID = 1, completed = true, thresholdContributionAmount = 10 },
					{ ID = 2, completed = false, thresholdContributionAmount = 20 },
				},
				thresholds = { { requiredContributionAmount = 100 }, { requiredContributionAmount = 150 } },
			}
		end,
	})
	ns.DI:Register("IsRetail", function()
		return ns.IsRetail()
	end)
	ns.DI:Register("IsForever", function()
		return ns.IsForever()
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
			-- Where the module hands events to the stream.
			module.publicStream = {
				Publish = function(_, event)
					table.insert(seen.published, event)
				end,
			}
			return module
		end,
	}

	useModuleSettings(ns, "TravelPoints", "travelPoints")
	local TravelPoints = assert(loadfile("RPGLootFeed/Features/TravelPoints/TravelPoints.lua"))("TestAddon", ns)

	-- FeatureBase puts each module on the namespace.
	ns.TravelPoints = TravelPoints
	ns.PublicAPI = {
		HasSubscribers = function()
			return false
		end,
		RegisterRenderer = function(eventType, renderer)
			seen.renderers[eventType] = renderer
			return true
		end,
	}
	assert(loadfile("RPGLootFeed/Features/TravelPoints/TravelPointsRenderer.lua"))("TestAddon", ns)
	assert(loadfile("RPGLootFeed/Features/TravelPoints/Register.lua"))("TestAddon", ns)

	return ns, TravelPoints, seen
end
