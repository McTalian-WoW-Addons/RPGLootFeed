local assert = require("luassert")
local busted = require("busted")
local describe = busted.describe
local it = busted.it

--- Blizzard's StaticPopup runs an addon's callback inside its own click and hide path. The
--- callback taints that path, and on a gamepad Blizzard's code then calls a protected function
--- (SetPreferredGamepadInteractTarget) and is blocked, so spells stop responding until the player
--- closes a menu. Confirmations go through G_RLF.ConfirmDialog instead.
---
--- The same goes for Blizzard's menus (the legacy UIDropDownMenu and the newer MenuUtil menu):
--- opening one from addon code runs Blizzard's menu and gamepad-binding code inside our tainted call.
--- The launcher menu is G_RLF.LauncherMenu.
describe("Blizzard popups and menus", function()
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

	--- What addon code must never call or define, as plain text found in a line of code.
	local forbidden = {
		"StaticPopup_Show",
		"StaticPopupDialogs",
		"UIDropDownMenu",
		"EasyMenu",
		"CloseDropDownMenus",
		"MenuUtil",
	}

	it("are never opened or defined by addon code", function()
		local files = packagedLuaFiles()
		assert.is_true(#files > 50, "the file search found too few files")
		local offenders = {}
		for _, path in ipairs(files) do
			local lineNumber = 0
			for line in io.lines(path) do
				lineNumber = lineNumber + 1
				local code = line:gsub("%-%-.*$", "")
				for _, word in ipairs(forbidden) do
					if code:find(word, 1, true) then
						table.insert(offenders, path .. ":" .. lineNumber .. " " .. word)
					end
				end
			end
		end
		assert.same({}, offenders)
	end)
end)
