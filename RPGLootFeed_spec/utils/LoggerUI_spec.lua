local nsMocks = require("RPGLootFeed_spec._mocks.Internal.addonNamespace")
local assert = require("luassert")
local busted = require("busted")
local before_each = busted.before_each
local after_each = busted.after_each
local describe = busted.describe
local it = busted.it

describe("LoggerUI module", function()
	local ns, Logger

	before_each(function()
		require("RPGLootFeed_spec._mocks.Libs.LibStub")
		-- Define the global G_RLF
		ns = nsMocks:unitLoadedAfter(nsMocks.LoadSections.All)

		-- Load the core Logger module, then LoggerUI.lua on top of it, exactly
		-- like the real load order (Logger.lua then LoggerUI.lua per the .toc).
		-- LoggerUI overrides UpdateContent/InitializeFrame on the same module
		-- object, looking it up via G_RLF.RLF:GetModule(...) just like the real
		-- addon does. The generic embedLibUtil mock stubs GetModule to return
		-- an unrelated blank table, so point it at the real module returned
		-- above -- this is what a real AceAddon-3.0 GetModule call resolves to.
		Logger = assert(loadfile("RPGLootFeed/utils/Logger.lua"))("TestAddon", ns)
		ns.RLF.GetModule = function(_, _name)
			return Logger
		end
		assert(loadfile("RPGLootFeed/utils/LoggerUI.lua"))("TestAddon", ns)

		-- Stub out just enough of an AceGUI frame for UpdateContent to write into,
		-- without going through InitializeFrame's AceGUI widget construction.
		Logger.frame = {
			IsShown = function()
				return true
			end,
			contentBox = {
				text = nil,
				SetText = function(self, text)
					self.text = text
				end,
				SetLabel = function(self, label)
					self.label = label
				end,
			},
			filterBar = {
				moreButton = {
					SetText = function(self, text)
						self.text = text
					end,
					SetDisabled = function(self, disabled)
						self.disabled = disabled
					end,
				},
			},
		}

		-- Real production path for standing up log storage: PLAYER_ENTERING_WORLD
		-- on login, same as Core.lua fires it.
		Logger:PLAYER_ENTERING_WORLD(nil, true, false)
	end)

	describe("event type filter", function()
		it(
			"includes Profession-type log entries by default "
				.. "(regression: LoggerUI's eventType table must be keyed off "
				.. "G_RLF.FeatureModule.Profession's value, not a nonexistent "
				.. "plural 'Professions' FeatureModule key)",
			function()
				-- Real production entry point for adding a log line, exactly as
				-- G_RLF:LogInfo(...) would drive it for a Profession-sourced event.
				Logger:addLogEntry("INFO", "Profession log entry", "TestAddon", ns.FeatureModule.Profession)

				-- Real production method that applies the eventType filter built
				-- by LoggerUI.lua.
				Logger:UpdateContent()

				assert.is_not_nil(Logger.frame.contentBox.text)
				assert.is_true(Logger.frame.contentBox.text:find("Profession log entry", 1, true) ~= nil)
			end
		)
	end)

	describe("preset filters (issue #650)", function()
		before_each(function()
			Logger.frame.Show = function() end
		end)

		local function addEntries()
			Logger:addLogEntry("DEBUG", "item message", "TestAddon", ns.FeatureModule.ItemLoot)
			Logger:addLogEntry("INFO", "currency message", "TestAddon", ns.FeatureModule.Currency)
			Logger:addLogEntry("WARN", "general message", "TestAddon")
		end

		it("shows only the chosen feed's entries, plus the general ones", function()
			addEntries()
			Logger:ShowFiltered({ [ns.FeatureModule.ItemLoot] = true })
			local text = Logger.frame.contentBox.text
			assert.is_true(text:find("item message", 1, true) ~= nil)
			assert.is_true(text:find("general message", 1, true) ~= nil)
			assert.is_nil(text:find("currency message", 1, true))
		end)

		it("turns every log level back on, even ones a player had switched off", function()
			addEntries()
			-- A level switched off earlier is on again for the preset.
			Logger:ShowFiltered({ [ns.FeatureModule.ItemLoot] = true })
			Logger:addLogEntry("DEBUG", "another item debug", "TestAddon", ns.FeatureModule.ItemLoot)
			Logger:UpdateContent()
			assert.is_true(Logger.frame.contentBox.text:find("another item debug", 1, true) ~= nil)
		end)

		it("shows every feed when no feed is given", function()
			addEntries()
			Logger:ShowFiltered({ [ns.FeatureModule.ItemLoot] = true })
			Logger:ShowFiltered(nil)
			local text = Logger.frame.contentBox.text
			assert.is_true(text:find("item message", 1, true) ~= nil)
			assert.is_true(text:find("currency message", 1, true) ~= nil)
		end)

		it("opens the window, and never closes one that is open", function()
			local shown = 0
			Logger.frame.Show = function()
				shown = shown + 1
			end
			Logger:ShowFiltered(nil)
			Logger:ShowFiltered(nil)
			assert.equal(2, shown)
		end)

		it("keeps the last text for the copy button, as shown", function()
			addEntries()
			Logger:ShowFiltered({ [ns.FeatureModule.Currency] = true })
			assert.is_true(Logger.lastText:find("currency message", 1, true) ~= nil)
			assert.is_nil(Logger.lastText:find("item message", 1, true))
		end)
	end)

	describe("copy log", function()
		it("hands the current text, without color codes, to the copy box", function()
			Logger:addLogEntry("INFO", "copy me", "TestAddon", ns.FeatureModule.ItemLoot)
			local shown
			ns.CopyBox = {
				Plain = function(text)
					return (text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""))
				end,
				Show = function(_, title, text, instructions)
					shown = { title = title, text = text, instructions = instructions }
				end,
			}
			Logger:CopyLog()
			assert.is_not_nil(shown)
			assert.is_true(shown.text:find("copy me", 1, true) ~= nil)
			assert.is_nil(shown.text:find("|c", 1, true))
			assert.equal(ns.L["Copy Log"], shown.title)
			assert.equal(ns.L["CopyLogInstructions"], shown.instructions)
		end)
	end)

	describe("paging a long log", function()
		local function addEntries(count)
			for n = 1, count do
				Logger:addLogEntry("INFO", "entry " .. n, "TestAddon", ns.FeatureModule.ItemLoot)
			end
		end

		local function lineCount(text)
			local _, lines = text:gsub("\n", "")
			return lines
		end

		local realTimer

		before_each(function()
			Logger.frame.Show = function() end
			Logger:ResetDisplayLimit()
			-- The game holds live rebuilds back with a timer; here they never fire, so adding
			-- hundreds of entries does not rebuild after each one.
			realTimer = _G.C_Timer
			_G.C_Timer = { After = function() end }
			Logger.updateQueued = false
		end)

		after_each(function()
			_G.C_Timer = realTimer
		end)

		it("shows only the newest page of entries and counts the older ones", function()
			addEntries(1200)
			Logger:UpdateContent()
			assert.equal(500, lineCount(Logger.frame.contentBox.text))
			assert.equal(500, Logger.shownCount)
			assert.equal(700, Logger.hiddenCount)
		end)

		it("shows the newest entry first and leaves the oldest ones out", function()
			addEntries(1200)
			Logger:UpdateContent()
			local text = Logger.frame.contentBox.text
			assert.is_true(text:find("entry 1200", 1, true) < text:find("entry 1199", 1, true))
			assert.is_nil(text:find("entry 700 ", 1, true) or text:find("entry 100\n", 1, true))
			assert.is_true(text:find("entry 701", 1, true) ~= nil)
		end)

		it("only formats the page it shows, not the whole log", function()
			addEntries(1200)
			local formatted = 0
			local real = Logger.FormatLogEntry
			Logger.FormatLogEntry = function(...)
				formatted = formatted + 1
				return real(...)
			end
			Logger:UpdateContent()
			Logger.FormatLogEntry = real
			assert.equal(500, formatted)
		end)

		it("says how many entries are showing in the box's label", function()
			addEntries(1200)
			Logger:UpdateContent()
			assert.equal(string.format(ns.L["LogsShowing"], 500, 1200), Logger.frame.contentBox.label)
		end)

		it("shows a short log in full, with Show More turned off", function()
			addEntries(30)
			Logger:UpdateContent()
			assert.equal(0, Logger.hiddenCount)
			assert.is_true(Logger.frame.filterBar.moreButton.disabled)
		end)

		it("offers Show More, with the count of older entries, when some are left out", function()
			addEntries(1200)
			Logger:UpdateContent()
			local more = Logger.frame.filterBar.moreButton
			assert.is_false(more.disabled)
			assert.equal(string.format(ns.L["ShowMoreLogs"], 700), more.text)
		end)

		it("copies what the window shows, which is the page", function()
			addEntries(1200)
			Logger:UpdateContent()
			assert.equal(500, lineCount(Logger.lastText))
		end)

		it("goes back to the newest page when a preset filter is chosen", function()
			addEntries(1200)
			Logger:UpdateContent()
			Logger:ShowFiltered({ [ns.FeatureModule.ItemLoot] = true })
			assert.equal(500, Logger.shownCount)
		end)

		it("goes back to the newest page when the window is opened again", function()
			addEntries(1200)
			Logger:UpdateContent()
			Logger.frame.IsShown = function()
				return false
			end
			Logger:Show()
			assert.equal(500, Logger.shownCount)
		end)

		it("counts only entries that pass the filter as older entries", function()
			addEntries(600)
			for n = 1, 600 do
				Logger:addLogEntry("INFO", "other " .. n, "TestAddon", ns.FeatureModule.Currency)
			end
			Logger:ShowFiltered({ [ns.FeatureModule.ItemLoot] = true })
			assert.equal(100, Logger.hiddenCount)
		end)
	end)

	describe("live updates while the window is open", function()
		local realTimer, timers

		before_each(function()
			timers = {}
			realTimer = _G.C_Timer
			_G.C_Timer = {
				After = function(seconds, fn)
					table.insert(timers, { seconds = seconds, fn = fn })
				end,
			}
			Logger.updateQueued = false
		end)

		after_each(function()
			_G.C_Timer = realTimer
		end)

		it("makes one rebuild for a burst of new entries", function()
			local rebuilds = 0
			local real = Logger.UpdateContent
			Logger.UpdateContent = function(self)
				rebuilds = rebuilds + 1
				return real(self)
			end
			for n = 1, 50 do
				Logger:addLogEntry("INFO", "burst " .. n, "TestAddon", ns.FeatureModule.ItemLoot)
			end
			assert.equal(0, rebuilds)
			assert.equal(1, #timers)
			timers[1].fn()
			Logger.UpdateContent = real
			assert.equal(1, rebuilds)
			assert.is_true(Logger.frame.contentBox.text:find("burst 50", 1, true) ~= nil)
		end)

		it("holds the rebuild back a short while", function()
			Logger:addLogEntry("INFO", "x", "TestAddon", ns.FeatureModule.ItemLoot)
			assert.equal(0.5, timers[1].seconds)
		end)

		it("can queue again once the rebuild has run", function()
			Logger:addLogEntry("INFO", "a", "TestAddon", ns.FeatureModule.ItemLoot)
			timers[1].fn()
			Logger:addLogEntry("INFO", "b", "TestAddon", ns.FeatureModule.ItemLoot)
			assert.equal(2, #timers)
		end)
	end)
end)
