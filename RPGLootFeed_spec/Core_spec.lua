local nsMocks = require("RPGLootFeed_spec._mocks.Internal.addonNamespace")
local assert = require("luassert")
local match = require("luassert.match")
local busted = require("busted")
local before_each = busted.before_each
local after_each = busted.after_each
local describe = busted.describe
local it = busted.it
local setup = busted.setup
local spy = busted.spy
local stub = busted.stub

describe("Core module", function()
	local ns, RLF
	local _ = match._
	local libStubReturn

	setup(function()
		libStubReturn = require("RPGLootFeed_spec._mocks.Libs.LibStub")
	end)

	describe("load order", function()
		it("loads the file correctly", function()
			---@type test_G_RLF
			ns = nsMocks:unitLoadedAfter(nsMocks.LoadSections.None)
			RLF = assert(loadfile("RPGLootFeed/Core.lua"))("TestAddon", ns)
			assert.is_not_nil(RLF)
		end)
	end)

	describe("functionality", function()
		before_each(function()
			---@type test_G_RLF
			ns = nsMocks:unitLoadedAfter(nsMocks.LoadSections.All)
			-- In-game the adapters load before OnInitialize runs.
			ns.WoWAPI = ns.WoWAPI or {}
			ns.WoWAPI.ItemLoot = ns.WoWAPI.ItemLoot or {}
			ns.WoWAPI.ItemLoot.GetItemQualityColor = function()
				return 1, 0.5, 0
			end
			ns.SoundService = {
				SetMoneyLootGameSoundsMuted = function() end,
				ReleaseMoneyLootMute = function() end,
			}
			RLF = assert(loadfile("RPGLootFeed/Core.lua"))("TestAddon", ns)
		end)

		describe("LogInfoMessage (support log of info messages)", function()
			it("logs the type and text of an info message", function()
				local logged = {}
				ns.LogDebug = function(_, message)
					table.insert(logged, message)
				end
				ns.WoWAPI.UIErrors = {
					GetMessageName = function()
						return "ERR_QUEST_ADD_ITEM_SII"
					end,
				}
				RLF:LogInfoMessage("UI_INFO_MESSAGE", 306, "Boar Meat: 3/8")
				assert.same({ "[INFO_MSG] type=306 name=ERR_QUEST_ADD_ITEM_SII message=Boar Meat: 3/8" }, logged)
			end)

			it("copes with a missing type or text", function()
				ns.LogDebug = function() end
				assert.has_no.errors(function()
					RLF:LogInfoMessage("UI_INFO_MESSAGE")
				end)
			end)
		end)

		describe("LogSecureGlobals (alpha taint snapshot)", function()
			local logged

			before_each(function()
				logged = {}
				ns.LogDebug = function(_, message)
					table.insert(logged, message)
				end
				ns.db = { global = {} }
				ns.WoWAPI = ns.WoWAPI or {}
				ns.WoWAPI.Input = {
					DescribeGlobalSecurity = function(name)
						return name == "CloseSpecialWindows" and "TAINTED by QuestFocus" or "secure"
					end,
					DescribeGlobalValue = function()
						return "function: 0xabc"
					end,
					CountSpecialFrames = function()
						return 12
					end,
				}
			end)

			it("logs where the snapshot was taken, the state of both globals and the function's address", function()
				ns:LogSecureGlobals("login")
				assert.same({
					"[TAINT] login: CloseSpecialWindows=TAINTED by QuestFocus function: 0xabc UISpecialFrames=secure (12 entries)",
				}, logged)
			end)

			it("keeps early snapshots until the log can store them, then logs them in order", function()
				ns.db = nil
				ns:LogSecureGlobals("OnInitialize start")
				ns:LogSecureGlobals("OnInitialize end")
				assert.same({}, logged)
				ns.db = { global = {} }
				ns:LogSecureGlobals("login")
				assert.equal(3, #logged)
				assert.is_truthy(logged[1]:find("OnInitialize start", 1, true))
				assert.is_truthy(logged[2]:find("OnInitialize end", 1, true))
				assert.is_truthy(logged[3]:find("login", 1, true))
			end)

			it("logs each early snapshot only once", function()
				ns.db = nil
				ns:LogSecureGlobals("early")
				ns.db = { global = {} }
				ns:LogSecureGlobals("one")
				ns:LogSecureGlobals("two")
				assert.equal(3, #logged)
			end)

			it("never throws, even if the adapter fails", function()
				ns.WoWAPI.Input.DescribeGlobalSecurity = function()
					error("boom")
				end
				assert.has_no.errors(function()
					ns:LogSecureGlobals("login")
				end)
				assert.same({}, logged)
			end)

			it("does nothing before the input adapter exists", function()
				ns.WoWAPI.Input = nil
				assert.has_no.errors(function()
					ns:LogSecureGlobals("login")
				end)
			end)

			it("is taken at login and on reload, but not on a plain zone change", function()
				local contexts = {}
				ns.LogSecureGlobals = function(_, context)
					table.insert(contexts, context)
				end
				RLF.optionsFrame = {}
				ns.RLF_MainLootFrame = { UpdateTabVisibility = function() end }
				ns.db.global.lastVersionLoaded = "@project-version@"
				pcall(RLF.PLAYER_ENTERING_WORLD, RLF, "PLAYER_ENTERING_WORLD", false, false)
				assert.same({}, contexts)
				pcall(RLF.PLAYER_ENTERING_WORLD, RLF, "PLAYER_ENTERING_WORLD", true, false)
				assert.same({ "login" }, contexts)
				pcall(RLF.PLAYER_ENTERING_WORLD, RLF, "PLAYER_ENTERING_WORLD", false, true)
				assert.same({ "login", "login" }, contexts)
			end)
		end)

		describe("the Addon Compartment entry", function()
			local function tocLines()
				local lines = {}
				for line in io.lines("RPGLootFeed/RPGLootFeed.toc") do
					table.insert(lines, line)
				end
				return lines
			end

			it("is declared in the TOC, so Blizzard builds it", function()
				local found
				for _, line in ipairs(tocLines()) do
					found = found or line:match("^## AddonCompartmentFunc:%s*(%S+)")
				end
				assert.equal("RPGLootFeed_OnAddonCompartmentClick", found)
			end)

			it("declares no hover callbacks, which would run addon code from the menu's gamepad navigation", function()
				for _, line in ipairs(tocLines()) do
					assert.is_nil(line:match("^## AddonCompartmentFuncOn"), line)
				end
			end)

			it("has the global function the TOC names", function()
				assert.equal("function", type(_G.RPGLootFeed_OnAddonCompartmentClick))
			end)

			it("opens the options on a left click and the launcher menu on a right click", function()
				ns.LogDebug = function() end
				local clicked = {}
				ns.OpenOptions = function(_, button, owner)
					table.insert(clicked, { button, owner })
				end
				_G.RPGLootFeed_OnAddonCompartmentClick("TestAddon", "LeftButton")
				_G.RPGLootFeed_OnAddonCompartmentClick("TestAddon", "RightButton")
				-- Only the button name is passed; the menu then opens beside the compartment's button.
				assert.same({ { "LeftButton" }, { "RightButton" } }, clicked)
			end)

			it("is registered through LibDBIcon no longer, even for a saved showInCompartment", function()
				local aceDb = LibStub("AceDB-3.0")
				local realNew = aceDb.New
				aceDb.New = function()
					return { global = { minimap = { showInCompartment = true } } }
				end
				local registered = {}
				ns.DBIcon = {
					Register = function(_, _, _, db)
						registered.db = db
					end,
					AddButtonToCompartment = function()
						registered.compartment = true
					end,
					GetMinimapButton = function() end,
				}
				RLF:OnInitialize()
				aceDb.New = realNew
				assert.is_not_nil(registered.db)
				assert.is_false(registered.db.showInCompartment)
				assert.is_nil(registered.compartment)
			end)
		end)

		describe("IsBisected", function()
			local realDb

			before_each(function()
				realDb = _G.RPGLootFeedDB
			end)

			after_each(function()
				_G.RPGLootFeedDB = realDb
			end)

			it("is off when there are no saved variables yet", function()
				_G.RPGLootFeedDB = nil
				assert.is_false(ns.IsBisected("overrides"))
			end)

			it("is off when nothing was switched off", function()
				_G.RPGLootFeedDB = { global = {} }
				assert.is_false(ns.IsBisected("overrides"))
			end)

			it("is on only for the switch that was set", function()
				_G.RPGLootFeedDB = { global = { bisect = { overrides = true } } }
				assert.is_true(ns.IsBisected("overrides"))
				assert.is_false(ns.IsBisected("launcher"))
			end)
		end)

		describe("addon initialization", function()
			it("should initialize correctly", function()
				spy.on(RLF, "OnInitialize")
				RLF:OnInitialize()
				assert.spy(RLF.OnInitialize).was.called(1)
			end)

			describe("DbMigrations (new install)", function()
				it("seeds migrationVersion to latestMigrationVersion on fresh install", function()
					ns.migrations = {
						{ run = function() end }, -- 1
						{ run = function() end }, -- 2
						{ run = function() end }, -- 3
						{ run = function() end }, -- 4
						{ run = function() end }, -- 5
						{ run = function() end }, -- 6
						{ run = function() end }, -- 7
					}

					RLF:OnInitialize()

					assert.are.equal(7, ns.db.global.migrationVersion)
				end)

				it("calls no migration run functions", function()
					local run1 = spy.new(function() end)
					local run2 = spy.new(function() end)
					ns.migrations = {
						{ run = run1 },
						{ run = run2 },
					}

					RLF:OnInitialize()

					-- Core always calls every migration:run(); each migration decides
					-- internally (via ShouldRunMigration) whether to do anything.
					assert.spy(run1).was.not_called()
					assert.spy(run2).was.not_called()
				end)

				it("does not skip migrations when migrationVersion > 0", function()
					local run1 = spy.new(function() end)
					ns.migrations = { { run = run1 } }
					-- Override AceDB mock to return a db with an existing version
					local aceDb = LibStub("AceDB-3.0")
					local origNew = aceDb.New
					stub(aceDb, "New", function()
						return { global = { migrationVersion = 1 } }
					end)

					RLF:OnInitialize()

					assert.spy(run1).was.called()
					aceDb.New = origNew
				end)
			end)
		end)

		describe("OnSlashCommand", function()
			it("should handle test mode command correctly", function()
				local TestMode = {
					ToggleTestMode = function() end,
				}
				local spyToggleTestMode = spy.on(TestMode, "ToggleTestMode")
				RLF.GetModule = function(_, moduleName)
					if moduleName == "TestMode" then
						return TestMode
					end
				end

				RLF:OnInitialize()
				RLF:SlashCommand("test")
				assert.spy(spyToggleTestMode).was.called(1)
			end)

			it("should handle unknown command correctly", function()
				local acd = libStubReturn["AceConfigDialog-3.0"]
				spy.on(acd, "Open")
				RLF:OnInitialize()
				RLF:SlashCommand("unknown")
				assert.spy(acd.Open).was.called_with(_, "TestAddon")
			end)
		end)

		describe("PLAYER_ENTERING_WORLD", function()
			it("should handle PLAYER_ENTERING_WORLD event correctly", function()
				ns.db.global.blizzOverrides.enableAutoLoot = true
				ns.RLF_MainLootFrame = {
					UpdateTabVisibility = spy.new(function() end),
				}
				nsMocks.RGBAToHexFormat.returns("|cFFFFFFFF")
				local fakeNotifModule = {
					ViewAllNotifications = spy.new(function() end),
				}
				local stubGetModule = stub(RLF, "GetModule", function(_, moduleName)
					if moduleName == "Notifications" then
						return fakeNotifModule
					end
				end)
				spy.on(RLF, "PLAYER_ENTERING_WORLD")
				RLF:PLAYER_ENTERING_WORLD("PLAYER_ENTERING_WORLD", true, false)
				assert.spy(RLF.PLAYER_ENTERING_WORLD).was.called(1)
				assert.spy(fakeNotifModule.ViewAllNotifications).was.called(1)
				assert.spy(ns.RLF_MainLootFrame.UpdateTabVisibility).was.called(1)
			end)
		end)

		describe("OnOptionsOpen/OnOptionsClose", function()
			local function mockOptionsFrame(shown)
				local rawFrame = {
					_shown = shown ~= false,
					IsShown = function(self)
						return self._shown
					end,
					HookScript = spy.new(function(self, event, fn)
						self.onHide = fn
					end),
				}
				ns.acd = { OpenFrames = { TestAddon = { frame = rawFrame } } }
				return rawFrame
			end

			it("shows the bounding box when the options are opened", function()
				local rawFrame = mockOptionsFrame()
				local spySetBoundingBoxViz = spy.on(ns.LootDisplay, "SetBoundingBoxVisibility")
				RLF:OnOptionsOpen(nil, "TestAddon", nil, nil)
				assert.spy(spySetBoundingBoxViz).was.called_with(_, true)
				assert.spy(rawFrame.HookScript).was.called(1)
			end)

			it("logs the gamepad state as the options open, and what the cursor is over after a second", function()
				mockOptionsFrame()
				local timers = {}
				ns.WoWAPI = ns.WoWAPI or {}
				ns.WoWAPI.Input = {
					DescribeGamePad = function()
						return "gamepadEnabled=true"
					end,
					DescribeMouseFoci = function()
						return "RLF_Box"
					end,
					After = function(_, fn)
						table.insert(timers, fn)
					end,
				}
				ns.LogDebug:clear()
				RLF:OnOptionsOpen(nil, "TestAddon", nil, nil)
				assert.spy(ns.LogDebug).was.called_with(_, match.is_string())
				table.remove(timers)()
				assert.spy(ns.LogDebug).was.called_with(_, "[INPUT] one second after open, cursor over: RLF_Box")
			end)

			it("still opens when the input logging fails", function()
				mockOptionsFrame()
				ns.WoWAPI = ns.WoWAPI or {}
				ns.WoWAPI.Input = {
					DescribeGamePad = function()
						error("boom")
					end,
				}
				local spySetBoundingBoxViz = spy.on(ns.LootDisplay, "SetBoundingBoxVisibility")
				assert.has_no.errors(function()
					RLF:OnOptionsOpen(nil, "TestAddon", nil, nil)
				end)
				assert.spy(spySetBoundingBoxViz).was.called_with(_, true)
			end)

			it(
				"takes a taint snapshot after Open, naming whose options opened and whether it was the Blizzard settings page",
				function()
					mockOptionsFrame()
					local contexts = {}
					ns.LogSecureGlobals = function(_, context)
						table.insert(contexts, context)
					end
					RLF:OnOptionsOpen(nil, "TestAddon", nil, nil)
					RLF:OnOptionsOpen(nil, "TestAddon", {}, nil)
					assert.same({ "after Open TestAddon", "after Open TestAddon (Blizzard settings page)" }, contexts)
				end
			)

			it("does nothing if the options are already open", function()
				mockOptionsFrame()
				local spySetBoundingBoxViz = spy.on(ns.LootDisplay, "SetBoundingBoxVisibility")
				RLF:OnOptionsOpen(nil, "TestAddon", nil, nil)
				RLF:OnOptionsOpen(nil, "TestAddon", nil, nil)
				assert.spy(spySetBoundingBoxViz).was.called(1)
			end)

			it("hides the bounding box as soon as the options frame hides", function()
				local rawFrame = mockOptionsFrame()
				local spySetBoundingBoxViz = spy.on(ns.LootDisplay, "SetBoundingBoxVisibility")
				RLF:OnOptionsOpen(nil, "TestAddon", nil, nil)
				rawFrame.onHide()
				assert.spy(spySetBoundingBoxViz).was.called_with(_, false)
			end)

			it("hides the bounding box again if the options were closed before the hook installed", function()
				mockOptionsFrame(false)
				local spySetBoundingBoxViz = spy.on(ns.LootDisplay, "SetBoundingBoxVisibility")
				RLF:OnOptionsOpen(nil, "TestAddon", nil, nil)
				assert.spy(spySetBoundingBoxViz).was.called_with(_, true)
				assert.spy(spySetBoundingBoxViz).was.called_with(_, false)
			end)

			it("hides the bounding box if the options frame cannot be found", function()
				ns.acd = { OpenFrames = {} }
				local spySetBoundingBoxViz = spy.on(ns.LootDisplay, "SetBoundingBoxVisibility")
				RLF:OnOptionsOpen(nil, "TestAddon", nil, nil)
				assert.spy(spySetBoundingBoxViz).was.called_with(_, false)
			end)

			it("only hooks a recycled options frame once", function()
				local rawFrame = mockOptionsFrame()
				RLF:OnOptionsOpen(nil, "TestAddon", nil, nil)
				rawFrame.onHide()
				RLF:OnOptionsOpen(nil, "TestAddon", nil, nil)
				assert.spy(rawFrame.HookScript).was.called(1)
			end)

			it("ignores a hide when the options overlay is not open", function()
				local spySetBoundingBoxViz = spy.on(ns.LootDisplay, "SetBoundingBoxVisibility")
				RLF:OnOptionsClose()
				assert.spy(spySetBoundingBoxViz).was_not.called()
			end)
		end)
	end)

	describe("EllesmereUI skin registration", function()
		local after_each = busted.after_each

		local function loadCoreWithEllesmereUI(ellesmereUI)
			_G.EllesmereUI = ellesmereUI
			---@type test_G_RLF
			ns = nsMocks:unitLoadedAfter(nsMocks.LoadSections.All)
			RLF = assert(loadfile("RPGLootFeed/Core.lua"))("TestAddon", ns)
			return ns
		end

		after_each(function()
			_G.EllesmereUI = nil
		end)

		it("leaves both handles nil when EllesmereUI is absent", function()
			loadCoreWithEllesmereUI(nil)
			assert.is_nil(ns.EllesmereUI)
			assert.is_nil(ns.EUISkin)
		end)

		it("registers under the addon name when EllesmereUI is present", function()
			local eui = { RegisterSkin = function() end }
			stub(eui, "RegisterSkin")
			loadCoreWithEllesmereUI(eui)
			assert.stub(eui.RegisterSkin).was.called(1)
			assert.equal("TestAddon", eui.RegisterSkin.calls[1].vals[1])
		end)

		it("captures the facade when the callback is dispatched", function()
			local facade = { SquareIcon = function() end }
			local eui = {
				-- EllesmereUI dispatches at PLAYER_LOGIN; calling straight
				-- through models a late/LoD registration.
				RegisterSkin = function(_, applyFn)
					applyFn(facade)
				end,
			}
			loadCoreWithEllesmereUI(eui)
			assert.equal(eui, ns.EllesmereUI)
			assert.equal(facade, ns.EUISkin)
		end)

		it("exposes EllesmereUI but no facade until the callback runs", function()
			-- Queued registration, or third-party skinning disabled in
			-- EllesmereUI's own options: the callback never fires.
			local eui = { RegisterSkin = function() end }
			loadCoreWithEllesmereUI(eui)
			assert.equal(eui, ns.EllesmereUI)
			assert.is_nil(ns.EUISkin)
		end)

		it("does not register when EllesmereUI predates the skinning API", function()
			local eui = {}
			loadCoreWithEllesmereUI(eui)
			assert.equal(eui, ns.EllesmereUI)
			assert.is_nil(ns.EUISkin)
		end)
	end)
end)
