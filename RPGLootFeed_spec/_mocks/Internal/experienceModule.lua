--- An Experience module and its renderer on a minimal namespace. Returns the namespace, the
--- module and what it did.
---@diagnostic disable: need-check-nil
local busted = require("busted")
local spy = busted.spy
local useModuleSettings = require("RPGLootFeed_spec._mocks.Internal.moduleSettings")

---@return table ns
---@return RLF_Experience Experience
---@return { published: table[], renderers: table<string, RLF_Renderer> }
return function()
	local seen = { published = {}, renderers = {} }
	local ns
	ns = {
		FeatureModule = { Experience = "Experience" },
		ItemQualEnum = { Epic = 4 },
		DefaultIcons = { XP = 894556 },
		LogDebug = spy.new(function() end),
		LogInfo = spy.new(function() end),
		LogWarn = spy.new(function() end),
		-- Distinct per color, so tests can tell which one was used.
		RGBAToHexFormat = function(_, r, g, b)
			return string.format("<%s%s%s>", r, g, b)
		end,
		SendMessage = function() end,
		L = { XP = "XP", Experience = "Experience" },
		db = {
			global = {
				animations = { exit = { fadeOutDelay = 3 } },
				experience = {
					enabled = true,
					enableIcon = true,
					experienceTextColor = { 1, 0, 1, 0.8 },
					showCurrentLevel = true,
					currentLevelColor = { 0.5, 0.5, 0.5, 1 },
					currentLevelTextWrapChar = 2,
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

	-- One frame, whose Experience settings are the table above.
	ns.db.global.frames = { [1] = { features = { experience = ns.db.global.experience } } }
	ns.DbAccessor.AnyFeatureConfig = function()
		return ns.db.global.experience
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
	-- Player at level 2 with 10 of 50 XP.
	ns.DI:Register("WoWAPI.Experience", {
		UnitXP = function()
			return 10
		end,
		UnitXPMax = function()
			return 50
		end,
		UnitLevel = function()
			return 2
		end,
	})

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

	useModuleSettings(ns, "Experience", "experience")
	local Experience = assert(loadfile("RPGLootFeed/Features/Experience/Experience.lua"))("TestAddon", ns)

	-- FeatureBase puts each module on the namespace.
	ns.Experience = Experience
	ns.PublicAPI = {
		HasSubscribers = function()
			return false
		end,
		RegisterRenderer = function(eventType, renderer)
			seen.renderers[eventType] = renderer
			return true
		end,
	}
	assert(loadfile("RPGLootFeed/Features/Experience/ExperienceRenderer.lua"))("TestAddon", ns)
	assert(loadfile("RPGLootFeed/Features/Experience/Register.lua"))("TestAddon", ns)

	return ns, Experience, seen
end
