local nsMocks = require("RPGLootFeed_spec._mocks.Internal.addonNamespace")
local assert = require("luassert")
local busted = require("busted")
local before_each = busted.before_each
local describe = busted.describe
local it = busted.it
local stub = busted.stub

describe("ModuleSettings", function()
	local ns, ModuleSettings

	local function spec()
		return {
			key = "widgets",
			mainFrameEnabled = true,
			frameDefaults = { enableIcon = true, color = { 1, 0, 0, 1 } },
			global = { key = "widgetOptions", defaults = { limit = 3 } },
			state = {
				global = { widgetCache = { count = 0 } },
				char = { widgetSeen = {} },
				locale = { widgetNames = {} },
			},
		}
	end

	--- A live db shaped like AceDB's, built from the registered defaults.
	local function useDefaultsAsDb()
		ns.db = {
			defaults = ns.defaults,
			global = ns.defaults.global,
			char = ns.defaults.char,
			locale = ns.defaults.locale,
		}
	end

	before_each(function()
		ns = nsMocks:unitLoadedAfter(nsMocks.LoadSections.Utils)
		assert(loadfile("RPGLootFeed/config/ConfigOptions.lua"))("TestAddon", ns)
		assert(loadfile("RPGLootFeed/config/Features/Features.lua"))("TestAddon", ns)
		assert(loadfile("RPGLootFeed/config/DbAccessors.lua"))("TestAddon", ns)
		ModuleSettings = assert(loadfile("RPGLootFeed/config/ModuleSettings.lua"))("TestAddon", ns)
	end)

	describe("Register", function()
		it("adds the module's frame settings with Core's keys", function()
			ModuleSettings:Register(spec())

			local main = ns.defaults.global.frames[ns.Frames.MAIN].features.widgets
			local new = ns.defaults.global.frames["**"].features.widgets
			assert.is_true(main.enabled)
			assert.is_false(new.enabled)
			assert.is_false(main.backgroundOverride.enabled)
			assert.is_true(new.enableIcon)
			assert.is_nil(new.keepUntilDismissed)
			assert.are_not.equal(main.color, new.color)
		end)

		it("adds keepUntilDismissed only when asked", function()
			local s = spec()
			s.keepUntilDismissed = true
			ModuleSettings:Register(s)

			assert.is_false(ns.defaults.global.frames["**"].features.widgets.keepUntilDismissed)
		end)

		it("leaves the Main frame disabled unless asked", function()
			local s = spec()
			s.mainFrameEnabled = nil
			ModuleSettings:Register(s)

			assert.is_false(ns.defaults.global.frames[ns.Frames.MAIN].features.widgets.enabled)
		end)

		it("adds no Main frame entry when the Main frame inherits", function()
			local s = spec()
			s.mainFrameEnabled = nil
			s.mainFrameInherits = true
			ModuleSettings:Register(s)

			assert.is_nil(ns.defaults.global.frames[ns.Frames.MAIN].features.widgets)
			assert.is_false(ns.defaults.global.frames["**"].features.widgets.enabled)
		end)

		it("adds account settings and state at the declared keys", function()
			ModuleSettings:Register(spec())

			assert.same({ limit = 3 }, ns.defaults.global.widgetOptions)
			assert.same({ count = 0 }, ns.defaults.global.widgetCache)
			assert.same({}, ns.defaults.char.widgetSeen)
			assert.same({}, ns.defaults.locale.widgetNames)
		end)

		it("rejects a second registration of a key", function()
			ModuleSettings:Register(spec())
			assert.has_error(function()
				ModuleSettings:Register(spec())
			end)
		end)

		local rejected = {
			["a Core frame key"] = function(s)
				s.frameDefaults.enabled = true
			end,
			["a feature key that already has frame defaults"] = function(s)
				s.key = "taken"
				ns.defaults.global.frames["**"].features.taken = {}
			end,
			["a global key Core owns"] = function(s)
				s.global.key = "misc"
			end,
			["state at a taken key"] = function(s)
				s.state.char = { repFactions = {} }
				ns.defaults.char.repFactions = {}
			end,
			["state at its own settings key"] = function(s)
				s.state.global = { widgetOptions = {} }
			end,
			["an unknown state scope"] = function(s)
				s.state.realm = { widgets = {} }
			end,
		}
		for name, break_ in pairs(rejected) do
			it("rejects " .. name .. " without registering anything", function()
				local s = spec()
				break_(s)

				assert.has_error(function()
					ModuleSettings:Register(s)
				end)
				assert.is_nil(ns.defaults.global.frames["**"].features.widgets)
				assert.is_nil(ns.defaults.global.widgetCache)
				assert.has_error(function()
					ModuleSettings:Get(s.key)
				end)
			end)
		end
	end)

	describe("handle", function()
		local handle

		before_each(function()
			ModuleSettings:Register(spec())
			handle = ModuleSettings:Get("widgets")
			useDefaultsAsDb()
		end)

		it("reads and writes the frame's live settings", function()
			handle:Frame(1).enableIcon = false
			assert.is_false(ns.db.global.frames[1].features.widgets.enableIcon)
		end)

		it("returns the first enabled frame's settings as the active ones", function()
			ns.db.global.frames[3] = { features = { widgets = { enabled = true, id = 3 } } }
			ns.db.global.frames[1].features.widgets.enabled = false

			assert.equal(3, handle:Active().id)
			assert.is_true(handle:IsNeeded())
		end)

		it("lists frame IDs in order, without the wildcard", function()
			ns.db.global.frames[4] = { features = {} }
			ns.db.global.frames[2] = { features = {} }

			assert.same({ 1, 2, 4 }, handle:FrameIds())
		end)

		it("saves the enable flag and updates the module state", function()
			local update = stub(ns.DbAccessor, "UpdateFeatureModuleState")

			handle:SetEnabled(1, false)

			assert.is_false(handle:Frame(1).enabled)
			assert.stub(update).was.called_with(ns.DbAccessor, "widgets")
		end)

		it("ignores SetEnabled for a frame that does not exist", function()
			local update = stub(ns.DbAccessor, "UpdateFeatureModuleState")

			handle:SetEnabled(9, true)

			assert.stub(update).was_not.called()
		end)

		it("hands out copies of the frame defaults", function()
			handle:FrameDefaults().color[1] = 0
			assert.equal(1, handle:FrameDefaults().color[1])
		end)

		it("reads account settings and state from their declared keys", function()
			assert.equal(ns.db.global.widgetOptions, handle:Global())
			assert.equal(ns.db.global.widgetCache, handle:State("global", "widgetCache"))
			assert.equal(ns.db.char.widgetSeen, handle:State("char", "widgetSeen"))
			assert.equal(ns.db.locale.widgetNames, handle:State("locale", "widgetNames"))
		end)

		it("says whether Core has opened the database", function()
			assert.is_true(handle:IsReady())
			ns.db = nil
			assert.is_false(handle:IsReady())
		end)

		it("adds the module's page to the options, once", function()
			ns.options = { args = {} }
			local group = { type = "group" }

			handle:AddOptions(group)

			assert.equal(group, ns.options.args.widgets)
			assert.has_error(function()
				handle:AddOptions(group)
			end)
		end)

		it("refuses state the module did not register", function()
			assert.has_error(function()
				handle:State("global", "warbandFactions")
			end)
		end)

		it("hides icons when the feature or the account turns them off", function()
			assert.is_true(handle:ShowsIcon({ enableIcon = true }))
			assert.is_false(handle:ShowsIcon({}))
			ns.db.global.misc.hideAllIcons = true
			assert.is_false(handle:ShowsIcon({ enableIcon = true }))
		end)

		it("reads only the listed Core options", function()
			assert.is_false(handle:CoreOption("showOneQuantity"))
			assert.has_error(function()
				handle:CoreOption("somethingElse")
			end)
		end)

		it("asks Core whether a frame has all interaction off", function()
			local disabled = stub(ns.DbAccessor, "AllInteractionDisabled").returns(true)

			assert.is_true(handle:AllInteractionDisabled(2))
			assert.stub(disabled).was.called_with(ns.DbAccessor, 2)
		end)

		it("hands out a copy of a frame's own styling", function()
			ns.db.global.frames[2] = { styling = { fontSize = 14 } }

			handle:FrameStyling(2).fontSize = 99

			assert.equal(14, handle:FrameStyling(2).fontSize)
		end)

		it("hands out a copy of the Main frame's styling", function()
			local styling = handle:MainStyling()
			styling.fontSize = 99
			assert.equal(10, ns.db.global.frames[1].styling.fontSize)
		end)
	end)

	it("refuses account settings for a module without any", function()
		local handle = ModuleSettings:Register({ key = "plain", frameDefaults = {} })
		assert.has_error(function()
			handle:Global()
		end)
	end)

	describe("Peek", function()
		before_each(function()
			ModuleSettings:Register(spec())
			useDefaultsAsDb()
		end)

		it("returns a copy of another module's frame settings", function()
			local seen = ModuleSettings:Peek("widgets", 1)
			seen.color[1] = 0

			assert.equal(1, ns.db.global.frames[1].features.widgets.color[1])
		end)

		it("returns nil for a missing feature", function()
			assert.is_nil(ModuleSettings:Peek("nothing", 1))
		end)

		it("returns nil for a missing frame without creating it", function()
			setmetatable(ns.db.global.frames, {
				__index = function(t, k)
					local frame = { features = { widgets = {} } }
					rawset(t, k, frame)
					return frame
				end,
			})

			assert.is_nil(ModuleSettings:Peek("widgets", 7))
			assert.is_nil(rawget(ns.db.global.frames, 7))
		end)
	end)
end)
