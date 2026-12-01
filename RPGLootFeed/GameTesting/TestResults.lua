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
		run = {
			{
				"Verify", -- nocheck
				function()
					TestMode:VerifyAll(true)
				end,
			},
			{
				"Smoke", -- nocheck
				function()
					TestMode:SmokeTest()
				end,
			},
			{
				"Integration", -- nocheck
				function()
					TestMode:IntegrationTest()
				end,
			},
			{
				"Config", -- nocheck
				function()
					TestMode:ConfigTest()
				end,
			},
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

--- Start a fresh record for a suite; call at the top of a run.
---@param suite string
function TestMode:BeginTestRun(suite)
	store:Begin(suite)
end

--- Print a diagnostic line and keep it with the suite's saved results.
---@param suite string
---@param text string
function TestMode:LogDiagnostic(suite, text)
	store:Note(suite, text)
end

--- Save a finished suite's counts and failed assertions.
---@param result LibGameTestResult
function TestMode:RecordTestResult(result)
	store:Record(result)
end
--@end-alpha@
