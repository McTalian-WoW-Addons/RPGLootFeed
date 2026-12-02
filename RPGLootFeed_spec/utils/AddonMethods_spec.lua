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

local function contains_string(state, arguments)
	local expected = arguments[1]
	return function(value)
		return type(value) == "string" and string.find(value, expected, 1, true) ~= nil
	end
end

assert:register(
	"matcher",
	"contains_string",
	contains_string,
	"string contained expected value",
	"string did not contain expected value"
)

describe("AddonMethods", function()
	local _ = match._
	local ns
	describe("load order", function()
		it("loads the file correctly", function()
			require("RPGLootFeed_spec._mocks.Libs.LibStub")
			ns = nsMocks:unitLoadedAfter(nsMocks.LoadSections.Locale)
			assert(loadfile("RPGLootFeed/utils/AddonMethods.lua"))("TestAddon", ns)
			assert.is_not_nil(ns.fn)
			assert.is_not_nil(ns.NotifyChange)
			assert.is_not_nil(ns.Print)
			assert.is_not_nil(ns.IsRetail)
			assert.is_not_nil(ns.IsClassic)
			assert.is_not_nil(ns.IsTBCClassic)
			assert.is_not_nil(ns.IsCataClassic)
			assert.is_not_nil(ns.IsMoPClassic)
			assert.is_not_nil(ns.IsForever)
			assert.is_not_nil(ns.SendMessage)
			assert.is_not_nil(ns.RGBAToHexFormat)
			assert.is_not_nil(ns.LogDebug)
			assert.is_not_nil(ns.LogInfo)
			assert.is_not_nil(ns.LogWarn)
			assert.is_not_nil(ns.LogError)
			assert.is_not_nil(ns.CreatePatternSegmentsForStringNumber)
			assert.is_not_nil(ns.ExtractDynamicsFromPattern)
			assert.is_not_nil(ns.OpenOptions)
			assert.is_not_nil(ns.TableToCommaSeparatedString)
			assert.is_not_nil(ns.FontFlagsToString)
		end)
	end)

	describe("functionality", function()
		local functionMocks, errorHandlerSpy
		setup(function()
			functionMocks = require("RPGLootFeed_spec._mocks.WoWGlobals.Functions")
			local libStubMocks = require("RPGLootFeed_spec._mocks.Libs.LibStub")
			errorHandlerSpy = functionMocks.errorhandlerSpy
			-- Define the global G_RLF
			ns = nsMocks:unitLoadedAfter(nsMocks.LoadSections.All)
			stub(ns.RLF, "GetModule", function(_, moduleName)
				if moduleName == "Logger" then
					local module = {
						moduleName = "Logger",
					}
					stub(module, "Trace").returns("Trace")
					return module
				end
			end)
			-- Load the module before each test
			assert(loadfile("RPGLootFeed/utils/AddonMethods.lua"))("TestAddon", ns)
		end)

		describe("OpenOptions", function()
			local shown, hideLoot, saved

			local function texts()
				local out = {}
				for _, entry in ipairs(shown.entries) do
					table.insert(out, entry.text)
				end
				return out
			end

			before_each(function()
				saved = {
					LogDebug = ns.LogDebug,
					LogSecureGlobals = ns.LogSecureGlobals,
					WoWAPI = ns.WoWAPI,
					LootDisplay = ns.LootDisplay,
					Notifications = ns.Notifications,
					LauncherMenu = ns.LauncherMenu,
					db = ns.db,
					acd = ns.acd,
				}
				shown = nil
				hideLoot = spy.new(function() end)
				ns.LogDebug = spy.new(function() end)
				ns.WoWAPI = ns.WoWAPI or {}
				ns.WoWAPI.Input = {
					GetCompartmentButton = function()
						return "compartment button"
					end,
				}
				ns.LauncherMenu = {
					Show = function(_, title, entries, owner)
						shown = { title = title, entries = entries, owner = owner }
					end,
				}
				ns.LootDisplay = { HideLoot = hideLoot }
				ns.Notifications = {
					GetNumUnseenNotifications = function()
						return 0
					end,
				}
				ns.db = { global = { lootHistory = { enabled = false } } }
				ns.acd = { Open = spy.new(function() end) }
			end)

			after_each(function()
				for _, key in ipairs({
					"LogDebug",
					"LogSecureGlobals",
					"WoWAPI",
					"LootDisplay",
					"Notifications",
					"LauncherMenu",
					"db",
					"acd",
				}) do
					ns[key] = saved[key]
				end
			end)

			it("opens the options on a left click and no menu", function()
				ns:OpenOptions("LeftButton")
				assert.spy(ns.acd.Open).was.called(1)
				assert.is_nil(shown)
			end)

			it("takes a taint snapshot just before it opens the options window", function()
				local order = {}
				ns.LogSecureGlobals = function(_, context)
					table.insert(order, context)
				end
				ns.acd.Open = function()
					table.insert(order, "Open")
				end
				ns:OpenOptions("LeftButton")
				assert.same({ "before Open (launcher)", "Open" }, order)
			end)

			it("takes no taint snapshot for the right-click menu", function()
				local snapshots = 0
				ns.LogSecureGlobals = function()
					snapshots = snapshots + 1
				end
				ns:OpenOptions("RightButton")
				assert.equal(0, snapshots)
			end)

			it("opens our own menu on a right click, never a Blizzard one", function()
				_G.CloseDropDownMenus = function()
					error("a Blizzard menu must not be used")
				end
				_G.MenuUtil = setmetatable({}, {
					__index = function()
						error("a Blizzard menu must not be used")
					end,
				})
				assert.has_no.errors(function()
					ns:OpenOptions("RightButton")
				end)
				_G.CloseDropDownMenus, _G.MenuUtil = nil, nil
				assert.equal("TestAddon", shown.title)
			end)

			it("lists Clear rows and Close, and nothing else by default", function()
				ns:OpenOptions("RightButton")
				assert.same({ ns.L["Clear rows"], ns.L["Close"] }, texts())
			end)

			it("adds the loot history entry when loot history is on", function()
				ns.db.global.lootHistory.enabled = true
				ns:OpenOptions("RightButton")
				assert.same({ ns.L["Clear rows"], ns.L["Toggle Loot History"], ns.L["Close"] }, texts())
			end)

			it("adds the notifications entry, with the count, when some are unseen", function()
				ns.Notifications.GetNumUnseenNotifications = function()
					return 2
				end
				ns:OpenOptions("RightButton")
				assert.equal(3, #shown.entries)
				assert.equal(string.format(ns.L["View Notifications"], 2), shown.entries[2].text)
			end)

			it("runs an entry's action and logs which entry was picked", function()
				ns:OpenOptions("RightButton")
				local logged = {}
				ns.LogSupport = function(_, message)
					table.insert(logged, message)
				end
				shown.entries[1].func()
				assert.spy(hideLoot).was.called(1)
				assert.is_truthy(logged[1]:find("launcher menu item: Clear rows", 1, true))
			end)

			it("lets the Close entry do nothing, since the menu closes itself", function()
				ns:OpenOptions("RightButton")
				assert.has_no.errors(shown.entries[#shown.entries].func)
			end)

			it("opens beside a minimap button, which is a real region with a data object", function()
				local minimapButton = { dataObject = {} }
				ns:OpenOptions("RightButton", minimapButton)
				assert.equal(minimapButton, shown.owner)
			end)

			it("opens beside the compartment's own button when the click came from the compartment", function()
				-- The compartment passes the menu's proxy, which has no data object and closes at once.
				ns:OpenOptions("RightButton", { notARegion = true })
				assert.equal("compartment button", shown.owner)
			end)

			it("falls back to the compartment's button when nothing was passed", function()
				ns:OpenOptions("RightButton")
				assert.equal("compartment button", shown.owner)
			end)
		end)

		describe("fn", function()
			it("calls the function with xpcall and errorhandler", function()
				local funcSpy = spy.new(function() end)
				local func = function(...)
					funcSpy(...)
				end
				ns:fn(func, 1, 2, 3)
				assert.spy(funcSpy).was.called_with(1, 2, 3)
			end)

			it("calls the errorhandler when the function throws an error", function()
				local func = function()
					error("test error")
				end
				pcall(function()
					ns:fn(func)
				end)
				assert.stub(errorHandlerSpy).was.called(1)
				---@diagnostic disable-next-line: undefined-field
				assert.spy(errorHandlerSpy).was.not_called_with(match.contains_string("Trace"))
			end)

			it("calls the errorhandler with stack trace if the calling module function throws an error", function()
				local func = function()
					error("test error")
				end
				local module = { moduleName = "TestModule" }
				pcall(function()
					ns.fn(module, func)
				end)
				---@diagnostic disable-next-line: undefined-field
				assert.spy(errorHandlerSpy).was.called_with(match.contains_string("Trace"))
			end)
		end)

		describe("SendMessage", function()
			it("sends a message to the addon channel", function()
				ns.RLF.SendMessage = spy.new(function() end)
				ns:SendMessage("TEST_TOPIC", "test message", 1)
				assert.spy(ns.RLF.SendMessage).was.called_with(_, "TEST_TOPIC", "test message", 1)
			end)
		end)

		describe("log categories (issue #650)", function()
			after_each(function()
				ns.db = nil
			end)

			it("does not log a message whose category is hidden", function()
				ns.SendMessage = spy.new(function() end)
				ns.db = { global = { logging = { hiddenCategories = { PIN = true } } } }
				ns:LogDebug("[PIN] Row:OnEnter key=abc")
				assert.spy(ns.SendMessage).was_not.called()
			end)

			it("logs the category once it is not hidden", function()
				ns.SendMessage = spy.new(function() end)
				ns.db = { global = { logging = { hiddenCategories = {} } } }
				ns:LogDebug("[PIN] Row:OnEnter key=abc")
				assert.spy(ns.SendMessage).was.called(1)
			end)

			it("never hides a message that carries no category tag", function()
				ns.SendMessage = spy.new(function() end)
				ns.db = { global = { logging = { hiddenCategories = { PIN = true } } } }
				ns:LogDebug("Row pinned")
				ns:LogDebug("[pin] lowercase is not a tag")
				assert.spy(ns.SendMessage).was.called(2)
			end)

			it("logs everything before the database exists", function()
				ns.SendMessage = spy.new(function() end)
				ns.db = nil
				ns:LogDebug("[PIN] early")
				assert.spy(ns.SendMessage).was.called(1)
			end)

			it("keeps 100 entries unless the player sets another limit", function()
				ns.db = nil
				assert.equal(100, ns:GetLogMaxEntries())
				ns.db = { global = { logging = { maxEntries = 750 } } }
				assert.equal(750, ns:GetLogMaxEntries())
				ns.db = { global = { logging = { maxEntries = 0 } } }
				assert.equal(100, ns:GetLogMaxEntries())
				ns.db = { global = { logging = { maxEntries = "lots" } } }
				assert.equal(100, ns:GetLogMaxEntries())
			end)
		end)

		describe("logging", function()
			it("logs a debug message", function()
				ns.SendMessage = spy.new(function() end)
				ns:LogDebug("test debug message")
				assert.spy(ns.SendMessage).was.called_with(_, "RLF_LOG", { "DEBUG", "test debug message" })
			end)

			it("logs an info message", function()
				ns.SendMessage = spy.new(function() end)
				ns:LogInfo("test info message")
				assert.spy(ns.SendMessage).was.called_with(_, "RLF_LOG", { "INFO", "test info message" })
			end)

			it("logs a warning message", function()
				ns.SendMessage = spy.new(function() end)
				ns:LogWarn("test warning message")
				assert.spy(ns.SendMessage).was.called_with(_, "RLF_LOG", { "WARN", "test warning message" })
			end)

			it("logs an error message", function()
				ns.SendMessage = spy.new(function() end)
				ns:LogError("test error message")
				assert.spy(ns.SendMessage).was.called_with(_, "RLF_LOG", { "ERROR", "test error message" })
			end)
		end)

		describe("RGBAToHexFormat", function()
			it("converts RGBA01 to WoW's hex color format", function()
				local result = ns:RGBAToHexFormat(0.1, 0.2, 0.3, 0.4)
				assert.are.equal(result, "|c6619334C")
			end)
		end)

		describe("Print", function()
			it("prints a message using RLF's Print method", function()
				ns.RLF.Print = spy.new(function() end)
				ns:Print("test message")
				assert.spy(ns.RLF.Print).was.called_with(_, "test message")
			end)
		end)

		describe("CreatePatternSegmentsForStringNumber", function()
			it("creates pattern segments for a string with a number", function()
				local segments = ns:CreatePatternSegmentsForStringNumber("Hello %s, you have %d messages")
				assert.are.same(segments, { "Hello ", ", you have ", " messages" })
			end)

			it("creates pattern segments for a string that uses a different format", function()
				local segments = ns:CreatePatternSegmentsForStringNumber("Hello %1$s, you have %2$d messages")
				assert.are.same(segments, { "Hello ", ", you have ", " messages" })
			end)
		end)

		describe("ExtractDynamicsFromPattern", function()
			it("extracts dynamic parts from a pattern", function()
				local segments = { "Hello ", ", you have ", " messages" }
				local str, num = ns:ExtractDynamicsFromPattern("Hello John, you have 5 messages", segments)
				assert.are.equal(str, "John")
				assert.are.equal(num, 5)
			end)

			it("extracts dynamic parts from a pattern that ends with a number", function()
				local segments = { "Hello ", ", you got ", "" }
				local str, num = ns:ExtractDynamicsFromPattern("Hello John, you got 5", segments)
				assert.are.equal(str, "John")
				assert.are.equal(num, 5)
			end)

			it("returns nil if the pattern does not match", function()
				local segments = { "Hello ", ", you have ", " messages" }
				local str, num = ns:ExtractDynamicsFromPattern("Goodbye John, you have 5 messages", segments)
				assert.is_nil(str)
				assert.is_nil(num)
			end)

			it("extracts a single dynamic part from a pattern", function()
				local segments = { "Вы получаете валюту – ", ".", "" }
				local msg = "Вы получаете валюту – [Currency]."
				local str, num = ns:ExtractDynamicsFromPattern(msg, segments)
				assert.are.equal(str, "[Currency]")
				assert.is_nil(num)
			end)
		end)

		describe("FontFlagsToString", function()
			--- Split the result so assertions do not depend on pairs() order.
			local function flagSet(result)
				local set = {}
				for flag in string.gmatch(result, "[^,%s]+") do
					set[flag] = true
				end
				return set
			end

			it("converts font flags to a string", function()
				ns.supportsSlug = false
				nsMocks.DbAccessor.Styling.returns({
					fontFlags = {
						["OUTLINE"] = true,
						["THICKOUTLINE"] = true,
					},
				})
				local result = ns:FontFlagsToString()
				local count = select(2, string.gsub(result, ", ", ""))
				local flags = flagSet(result)
				assert.is_true(flags["OUTLINE"], "Expected OUTLINE flag")
				assert.is_true(flags["THICKOUTLINE"], "Expected THICKOUTLINE flag")
				assert.are.equal(1, count, "Expected a single occurrence of ', '")
			end)

			it("adds SLUG alongside OUTLINE when the client accepts the flag", function()
				ns.supportsSlug = true
				nsMocks.DbAccessor.Styling.returns({ fontFlags = { ["OUTLINE"] = true } })
				local flags = flagSet(ns:FontFlagsToString())
				assert.is_true(flags["OUTLINE"])
				assert.is_true(flags["SLUG"])
			end)

			it("adds SLUG alongside THICKOUTLINE", function()
				ns.supportsSlug = true
				nsMocks.DbAccessor.Styling.returns({ fontFlags = { ["THICKOUTLINE"] = true } })
				local flags = flagSet(ns:FontFlagsToString())
				assert.is_true(flags["THICKOUTLINE"])
				assert.is_true(flags["SLUG"])
			end)

			it("does not add SLUG without an outline", function()
				ns.supportsSlug = true
				nsMocks.DbAccessor.Styling.returns({ fontFlags = { ["MONOCHROME"] = true } })
				assert.are.equal("MONOCHROME", ns:FontFlagsToString())
			end)

			it("does not add SLUG when the frame opts out", function()
				ns.supportsSlug = true
				nsMocks.DbAccessor.Styling.returns({
					fontFlags = { ["OUTLINE"] = true },
					disableSlug = true,
				})
				assert.are.equal("OUTLINE", ns:FontFlagsToString())
			end)

			it("does not add SLUG when the client does not accept the flag", function()
				ns.supportsSlug = false
				nsMocks.DbAccessor.Styling.returns({ fontFlags = { ["OUTLINE"] = true } })
				assert.are.equal("OUTLINE", ns:FontFlagsToString())
			end)

			it("ignores a SLUG flag saved by an earlier build", function()
				-- The flag lost its checkbox; an outline decides it now.
				ns.supportsSlug = true
				nsMocks.DbAccessor.Styling.returns({ fontFlags = { ["SLUG"] = true } })
				assert.are.equal("", ns:FontFlagsToString())
			end)

			it("never writes to the saved flags", function()
				ns.supportsSlug = true
				local fontFlags = { ["OUTLINE"] = true }
				nsMocks.DbAccessor.Styling.returns({ fontFlags = fontFlags })
				ns:FontFlagsToString()
				assert.is_nil(fontFlags["SLUG"])
			end)
		end)

		describe("ApplyFontStyle", function()
			local function makeFontString()
				local fs = {
					SetFont = function() end,
					SetShadowColor = function() end,
					SetShadowOffset = function() end,
				}
				stub(fs, "SetFont")
				stub(fs, "SetShadowColor")
				stub(fs, "SetShadowOffset")
				return fs
			end

			it("passes path, size and flags straight through to SetFont", function()
				local fs = makeFontString()
				ns:ApplyFontStyle(fs, "Fonts\\FRIZQT__.TTF", 14, "OUTLINE, SLUG", { 0.1, 0.2, 0.3, 0.4 }, 2, -3)
				assert.stub(fs.SetFont).was.called_with(fs, "Fonts\\FRIZQT__.TTF", 14, "OUTLINE, SLUG")
				assert.stub(fs.SetShadowColor).was.called_with(fs, 0.1, 0.2, 0.3, 0.4)
				assert.stub(fs.SetShadowOffset).was.called_with(fs, 2, -3)
			end)

			it("falls back to an opaque black shadow at (1, -1)", function()
				local fs = makeFontString()
				ns:ApplyFontStyle(fs, "Fonts\\FRIZQT__.TTF", 14, "", {})
				assert.stub(fs.SetShadowColor).was.called_with(fs, 0, 0, 0, 1)
				assert.stub(fs.SetShadowOffset).was.called_with(fs, 1, -1)
			end)
		end)

		describe("ProbeSlugSupport", function()
			local function probeReturning(outlineResult, slugResult)
				local fontString = { Hide = function() end }
				fontString.SetFont = function(_, _, _, flags)
					if flags == "SLUG" then
						return slugResult
					end
					return outlineResult
				end
				stub(_G.UIParent, "CreateFontString", function()
					return fontString
				end)
				nsMocks.lsm.Fetch.returns("Fonts\\FRIZQT__.TTF")
			end

			it("reports supported when the client accepts SLUG", function()
				probeReturning(true, true)
				assert.is_true(ns:ProbeSlugSupport())
			end)

			it("reports unsupported when the client rejects SLUG", function()
				probeReturning(true, false)
				assert.is_false(ns:ProbeSlugSupport())
			end)

			it("reports unsupported when the client never reports success", function()
				-- OUTLINE is valid everywhere, so a non-true result there means
				-- this client cannot answer the question at all.
				probeReturning(nil, nil)
				assert.is_false(ns:ProbeSlugSupport())
			end)

			it("reports unsupported when the font cannot be resolved", function()
				probeReturning(true, true)
				nsMocks.lsm.Fetch.returns(nil)
				assert.is_false(ns:ProbeSlugSupport())
			end)
		end)

		describe("GenerateGUID", function()
			it("generates a GUID", function()
				local uid = ns:GenerateGUID()
				assert.is_string(uid)
				assert.are.equal(#uid, 36)
			end)

			it("generates a unique identifier", function()
				local uid1 = ns:GenerateGUID()
				local uid2 = ns:GenerateGUID()
				assert.is_string(uid1)
				assert.is_string(uid2)
				assert.are.equal(#uid1, 36)
				assert.are.equal(#uid2, 36)
				assert.are_not.equal(uid1, uid2)
			end)
		end)

		describe("ParseVersion", function()
			it("parses a version string into a table", function()
				local major, minor, patch = ns:ParseVersion("v1.2.3")
				assert.are.same(major, 1)
				assert.are.same(minor, 2)
				assert.are.same(patch, 3)
			end)

			it("returns nil for invalid version strings", function()
				local major, minor, patch = ns:ParseVersion("invalid")
				assert.are.same(major, nil)
				assert.are.same(minor, nil)
				assert.are.same(patch, nil)
			end)

			it("returns nil for empty version strings", function()
				local major, minor, patch = ns:ParseVersion("")
				assert.are.same(major, nil)
				assert.are.same(minor, nil)
				assert.are.same(patch, nil)
			end)

			it("returns addonVersion for nil input", function()
				ns.addonVersion = "v3.2.1"
				local major, minor, patch = ns:ParseVersion(nil)
				assert.are.same(major, 3)
				assert.are.same(minor, 2)
				assert.are.same(patch, 1)
			end)
		end)

		describe("IsForever", function()
			local originalProjectId

			before_each(function()
				originalProjectId = _G.WOW_PROJECT_ID
			end)

			after_each(function()
				_G.WOW_PROJECT_ID = originalProjectId
			end)

			it("is true for the Camelot project", function()
				_G.WOW_PROJECT_ID = _G.WOW_PROJECT_CAMELOT
				assert.is_true(ns:IsForever())
			end)

			it("counts as Retail (modern API surface) on Camelot", function()
				_G.WOW_PROJECT_ID = _G.WOW_PROJECT_CAMELOT
				assert.is_true(ns:IsRetail())
			end)

			it("is not Retail on Classic Era", function()
				_G.WOW_PROJECT_ID = _G.WOW_PROJECT_CLASSIC
				assert.is_false(ns:IsRetail())
			end)

			it("is false for Retail", function()
				_G.WOW_PROJECT_ID = _G.WOW_PROJECT_MAINLINE
				assert.is_false(ns:IsForever())
			end)

			it("is false for Classic Era", function()
				_G.WOW_PROJECT_ID = _G.WOW_PROJECT_CLASSIC
				assert.is_false(ns:IsForever())
			end)
		end)

		describe("MouseIsOverFrame", function()
			it("returns true when frame is in GetMouseFoci list", function()
				local frame = {
					IsMouseOver = function()
						return false
					end,
				}
				_G.GetMouseFoci = function()
					return { frame }
				end
				local result = ns:MouseIsOverFrame(frame)
				assert.is_true(result)
				_G.GetMouseFoci = nil
			end)

			it("returns true when child of frame is in GetMouseFoci list", function()
				local parent = {}
				local child = {
					GetParent = function()
						return parent
					end,
				}
				_G.GetMouseFoci = function()
					return { child }
				end
				local result = ns:MouseIsOverFrame(parent)
				assert.is_true(result)
				_G.GetMouseFoci = nil
			end)

			it("returns false when frame not in GetMouseFoci list", function()
				local frame = {
					IsMouseOver = function()
						return false
					end,
				}
				local other = { GetParent = function() end }
				_G.GetMouseFoci = function()
					return { other }
				end
				local result = ns:MouseIsOverFrame(frame)
				assert.is_false(result)
				_G.GetMouseFoci = nil
			end)

			it("falls back to IsMouseOver when GetMouseFoci is nil (Classic)", function()
				_G.GetMouseFoci = nil
				local overSpy = spy.new(function()
					return true
				end)
				local frame = { IsMouseOver = overSpy }
				local result = ns:MouseIsOverFrame(frame)
				assert.is_true(result)
				assert.spy(overSpy).was.called(1)
			end)

			it("returns false from IsMouseOver fallback when mouse not over frame", function()
				_G.GetMouseFoci = nil
				local frame = {
					IsMouseOver = function()
						return false
					end,
				}
				local result = ns:MouseIsOverFrame(frame)
				assert.is_false(result)
			end)
		end)

		describe("CompareWithVersion", function()
			describe("major versions", function()
				it("handles when my major version is older than the compared version", function()
					local result = ns:CompareWithVersion("v1.2.3", "v2.0.0")
					assert.are.equal(result, ns.VersionCompare.NEWER)
				end)

				it("handles when my major version is newer than the compared version", function()
					local result = ns:CompareWithVersion("v2.0.0", "v1.2.3")
					assert.are.equal(result, ns.VersionCompare.OLDER)
				end)
			end)

			describe("minor versions", function()
				it("handles when my minor version is older than the compared version", function()
					local result = ns:CompareWithVersion("v1.2.3", "v1.3.0")
					assert.are.equal(result, ns.VersionCompare.NEWER)
				end)

				it("handles when my minor version is newer than the compared version", function()
					local result = ns:CompareWithVersion("v1.3.0", "v1.2.3")
					assert.are.equal(result, ns.VersionCompare.OLDER)
				end)
			end)

			describe("patch versions", function()
				it("handles when my patch version is older than the compared version", function()
					local result = ns:CompareWithVersion("v1.2.3", "v1.2.4")
					assert.are.equal(result, ns.VersionCompare.NEWER)
				end)

				it("handles when my patch version is newer than the compared version", function()
					local result = ns:CompareWithVersion("v1.2.4", "v1.2.3")
					assert.are.equal(result, ns.VersionCompare.OLDER)
				end)
			end)

			it("properly determines when versions are the same", function()
				local result = ns:CompareWithVersion("v1.2.3", "v1.2.3")
				assert.are.equal(result, ns.VersionCompare.SAME)
			end)
		end)

		describe("flavor detection", function()
			local savedProjectId
			before_each(function()
				savedProjectId = _G.WOW_PROJECT_ID
			end)
			after_each(function()
				_G.WOW_PROJECT_ID = savedProjectId
			end)

			it("IsTBCClassic is true only when WOW_PROJECT_ID is Burning Crusade Classic", function()
				_G.WOW_PROJECT_ID = _G.WOW_PROJECT_BURNING_CRUSADE_CLASSIC
				assert.is_true(ns:IsTBCClassic())

				_G.WOW_PROJECT_ID = _G.WOW_PROJECT_MAINLINE
				assert.is_false(ns:IsTBCClassic())
			end)

			it("IsRetail is false while flavor is TBC Classic", function()
				_G.WOW_PROJECT_ID = _G.WOW_PROJECT_BURNING_CRUSADE_CLASSIC
				assert.is_false(ns:IsRetail())
			end)
		end)
	end)
end)
