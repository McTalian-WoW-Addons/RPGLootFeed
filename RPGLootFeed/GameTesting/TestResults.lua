---@type string, table
local addonName, ns = ...

---@class G_RLF
local G_RLF = ns

--@alpha@
---@type RLF_TestMode
local TestMode = G_RLF.RLF:GetModule(G_RLF.SupportModule.TestMode) --[[@as RLF_TestMode]]

local LibGameTest = LibStub("LibGameTest-1.0")

--- The last run of each suite is kept in the global DB (alpha builds only) so it can be
--- read from the SavedVariables file after a /reload, without copying chat output around.
local store = LibGameTest:NewResultsStore({
	root = function()
		if not (G_RLF.db and G_RLF.db.global) then
			return nil
		end
		G_RLF.db.global.testResults = G_RLF.db.global.testResults or {}
		return G_RLF.db.global.testResults
	end,
	addonVersion = function()
		return G_RLF.addonVersion
	end,
	printLine = function(text)
		G_RLF:Print(text)
	end,
	-- The Smoke Test makes up to about 480 assertions on Retail; the default of 500 is too close.
	maxCases = 800,
})

--- The window that lists each suite's last run and the runs before it, with a button per suite
--- that /rlf verify runs. It is built on first use. LibGameTest releases before MINOR 2 have no
--- window, so the addon still loads against them and says so when asked.
---@type table?
local resultsWindow

---@return boolean shown Whether the window is available on the embedded LibGameTest
local function ensureResultsWindow()
	if resultsWindow then
		return true
	end
	if not LibGameTest.NewResultsWindow then
		return false
	end
	resultsWindow = LibGameTest:NewResultsWindow(store, {
		title = "RPGLootFeed tests", -- nocheck
		-- Keyed by the exact suite names the runs save under. Smoke Test: Items runs as part of
		-- the Smoke Test; the Debug suites only keep notes.
		run = {
			["Verify"] = function() -- nocheck
				-- Every step, and no reload: the window shows the results as they come in.
				TestMode:VerifyAll("all noreload")
			end,
			["Smoke Test"] = function() -- nocheck
				TestMode:SmokeTest()
			end,
			["Smoke Test: Items"] = function() -- nocheck
				TestMode:SmokeTest()
			end,
			["Integration Test"] = function() -- nocheck
				TestMode:IntegrationTest()
			end,
			["Config Test"] = function() -- nocheck
				TestMode:ConfigTest()
			end,
			["Debug Probe"] = function() -- nocheck
				TestMode:DebugProbe()
			end,
			["Debug Rows"] = function() -- nocheck
				TestMode:FireTestRows()
			end,
			["Debug Styles"] = function() -- nocheck
				TestMode:FireStyleRows()
			end,
			["Debug Edges"] = function() -- nocheck
				TestMode:AuditRowEdges()
			end,
		},
	})
	return true
end

--- Show or hide the results window (/rlf results).
function TestMode:ToggleResultsWindow()
	if not ensureResultsWindow() then
		G_RLF:Print("The results window needs LibGameTest-1.0 MINOR 2 or newer") -- nocheck
		return
	end
	resultsWindow:Toggle()
end

--- A LibGameTest step runner that saves into the same store, so the results window shows it.
--- Needs LibGameTest-1.0 MINOR 4, which the .pkgmeta pin provides.
---@param opts? table suite, printLine, printHeader, defaultTags
---@return LibGameTestVerify
function TestMode:NewVerify(opts)
	return LibGameTest:NewVerify(store, opts)
end

--- Start a fresh record for a suite; call at the top of a run. A suite that only records notes
--- (no runner, no assertions) passes `{ notesOnly = true }` so it never reads as unfinished.
---@param suite string
---@param opts? { notesOnly?: boolean }
function TestMode:BeginTestRun(suite, opts)
	store:Begin(suite, opts)
end

--- Print a diagnostic line and keep it with the suite's saved results.
---@param suite string
---@param text string
function TestMode:LogDiagnostic(suite, text)
	store:Note(suite, text)
end

--- Options for a LibGameTest runner whose results and every assertion are saved with the suite
--- (and shown live in the results window). Pass the runner's own print and error options.
---@param extra? table printHeader, printLine, raiseError
---@return table
function TestMode:RunnerOptions(extra)
	if store.RunnerOptions then
		return store:RunnerOptions(extra)
	end
	-- An older LibGameTest keeps the counts but not each assertion.
	local opts = {}
	for key, value in pairs(extra or {}) do
		opts[key] = value
	end
	opts.record = function(result)
		store:Record(result)
	end
	return opts
end
--@end-alpha@
