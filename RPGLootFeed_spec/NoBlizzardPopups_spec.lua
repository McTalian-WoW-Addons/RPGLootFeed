local assert = require("luassert")
local busted = require("busted")
local describe = busted.describe
local it = busted.it

--- Blizzard's StaticPopup runs an addon's callback inside its own click and hide path. The
--- callback taints that path, and on a gamepad Blizzard's code then calls a protected function
--- (SetPreferredGamepadInteractTarget) and is blocked, so spells stop responding until the player
--- closes a menu. Confirmations go through G_RLF.ConfirmDialog instead.
describe("Blizzard popups", function()
	local function packagedLuaFiles()
		local files = {}
		local handle = io.popen(
			"find RPGLootFeed -name '*.lua' -not -path '*/Libs/*' -not -path '*/GameTesting/*' -not -path '*/locale/*'"
		)
		assert(handle, "could not list the addon files")
		for path in handle:lines() do
			table.insert(files, path)
		end
		handle:close()
		return files
	end

	it("are never opened or defined by addon code", function()
		local files = packagedLuaFiles()
		assert.is_true(#files > 50, "the file search found too few files")
		local offenders = {}
		for _, path in ipairs(files) do
			local lineNumber = 0
			for line in io.lines(path) do
				lineNumber = lineNumber + 1
				local code = line:gsub("%-%-.*$", "")
				if code:find("StaticPopup_Show", 1, true) or code:find("StaticPopupDialogs", 1, true) then
					table.insert(offenders, path .. ":" .. lineNumber)
				end
			end
		end
		assert.same({}, offenders)
	end)
end)
