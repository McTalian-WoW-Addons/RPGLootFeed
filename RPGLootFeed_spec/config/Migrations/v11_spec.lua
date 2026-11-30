local assert = require("luassert")
local busted = require("busted")
local describe = busted.describe
local it = busted.it

local function makeNs(frames, migrationVersion)
	local ns = {
		db = { global = { migrationVersion = migrationVersion or 10, frames = frames } },
		migrations = {},
	}
	function ns:ShouldRunMigration(version)
		return ns.db.global.migrationVersion < version
	end
	return ns
end

local function run(frames, migrationVersion)
	local ns = makeNs(frames, migrationVersion)
	local migration = assert(loadfile("RPGLootFeed/config/Migrations/v11.lua"))("TestAddon", ns)
	migration:run()
	return ns
end

local function itemLoot(ns, id)
	return ns.db.global.frames[id or 1].features.itemLoot
end

describe("migration v11: quest starters get their own highlight", function()
	it("gives items that start a quest the settings the old quest highlight had", function()
		local ns = run({
			[1] = {
				features = {
					itemLoot = {
						itemHighlights = { quest = true },
						itemHighlightColors = { quest = { 0.1, 0.2, 0.3 } },
						itemHighlightStyles = { quest = "rowTint" },
						itemHighlightCorners = { quest = "BOTTOMLEFT" },
					},
				},
			},
		})
		local il = itemLoot(ns)
		assert.is_true(il.itemHighlights.questStarter)
		assert.same({ 0.1, 0.2, 0.3 }, il.itemHighlightColors.questStarter)
		assert.equal("rowTint", il.itemHighlightStyles.questStarter)
		assert.equal("BOTTOMLEFT", il.itemHighlightCorners.questStarter)
	end)

	it("leaves the quest item settings as they were", function()
		local ns = run({
			[1] = {
				features = {
					itemLoot = { itemHighlights = { quest = true }, itemHighlightStyles = { quest = "glow" } },
				},
			},
		})
		local il = itemLoot(ns)
		assert.is_true(il.itemHighlights.quest)
		assert.equal("glow", il.itemHighlightStyles.quest)
	end)

	it("keeps a quest highlight that was switched off off for both", function()
		local ns = run({ [1] = { features = { itemLoot = { itemHighlights = { quest = false } } } } })
		assert.is_false(itemLoot(ns).itemHighlights.quest)
		assert.is_false(itemLoot(ns).itemHighlights.questStarter)
	end)

	it("copies a color instead of sharing it, so changing one does not change the other", function()
		local ns = run({
			[1] = { features = { itemLoot = { itemHighlightColors = { quest = { 1, 0, 0 } } } } },
		})
		local colors = itemLoot(ns).itemHighlightColors
		colors.quest[1] = 0.5
		assert.equal(1, colors.questStarter[1])
	end)

	it("sets nothing for a setting the player never changed, so the defaults apply", function()
		local ns = run({ [1] = { features = { itemLoot = { itemHighlights = { mounts = false } } } } })
		local il = itemLoot(ns)
		assert.is_nil(il.itemHighlights.questStarter)
		assert.is_nil(il.itemHighlightColors)
	end)

	it("converts every frame on its own settings", function()
		local ns = run({
			[1] = { features = { itemLoot = { itemHighlights = { quest = true } } } },
			[2] = { features = { itemLoot = { itemHighlights = { quest = false } } } },
		})
		assert.is_true(itemLoot(ns, 1).itemHighlights.questStarter)
		assert.is_false(itemLoot(ns, 2).itemHighlights.questStarter)
	end)

	it("skips a frame with no Item Loot settings of its own", function()
		local ns = run({ [1] = { features = {} } })
		assert.is_nil(ns.db.global.frames[1].features.itemLoot)
	end)

	it("records the version and does not run twice", function()
		local ns = run({ [1] = { features = { itemLoot = { itemHighlights = { quest = true } } } } })
		assert.equal(11, ns.db.global.migrationVersion)
		itemLoot(ns).itemHighlights.questStarter = false
		ns.migrations[11]:run()
		assert.is_false(itemLoot(ns).itemHighlights.questStarter)
	end)
end)
