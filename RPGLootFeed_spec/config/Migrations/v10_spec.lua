local assert = require("luassert")
local busted = require("busted")
local before_each = busted.before_each
local describe = busted.describe
local it = busted.it

local function makeNs(frames, migrationVersion)
	local ns = {
		db = { global = { migrationVersion = migrationVersion or 9, frames = frames } },
		migrations = {},
	}
	function ns:ShouldRunMigration(version)
		return ns.db.global.migrationVersion < version
	end
	return ns
end

local function run(frames, migrationVersion)
	local ns = makeNs(frames, migrationVersion)
	local migration = assert(loadfile("RPGLootFeed/config/Migrations/v10.lua"))("TestAddon", ns)
	migration:run()
	return ns
end

describe("migration v10: Party Loot minimum quality", function()
	local function partyLoot(ns, id)
		return ns.db.global.frames[id or 1].features.partyLoot
	end

	it("maps the old defaults to the new defaults", function()
		-- Untouched settings are not saved, so a table with only unrelated keys is the default.
		local ns = run({ [1] = { features = { partyLoot = { enabled = true } } } })
		local pl = partyLoot(ns)
		assert.equal(0, pl.minQuality)
		assert.same({ enabled = true, minQuality = 4 }, pl.raidOverride)
		assert.same({ enabled = true, minQuality = 4 }, pl.instanceOverride)
	end)

	it("turns an Only Epic toggle that was switched off into a disabled override", function()
		local ns = run({
			[1] = {
				features = {
					partyLoot = { onlyEpicAndAboveInRaid = false, onlyEpicAndAboveInInstance = true },
				},
			},
		})
		assert.is_false(partyLoot(ns).raidOverride.enabled)
		assert.is_true(partyLoot(ns).instanceOverride.enabled)
	end)

	it("uses the lowest quality the old checkboxes allowed as the minimum", function()
		local ns = run({
			[1] = { features = { partyLoot = { itemQualityFilter = { [0] = false, [1] = false, [2] = true } } } },
		})
		assert.equal(2, partyLoot(ns).minQuality)
	end)

	it("treats a quality the old checkboxes did not mention as on", function()
		local ns = run({ [1] = { features = { partyLoot = { itemQualityFilter = { [0] = false } } } } })
		assert.equal(1, partyLoot(ns).minQuality)
	end)

	it("caps the minimum at Legendary, the top of the slider", function()
		local ns = run({
			[1] = {
				features = {
					partyLoot = {
						itemQualityFilter = {
							[0] = false,
							[1] = false,
							[2] = false,
							[3] = false,
							[4] = false,
							[5] = false,
							[6] = true,
							[7] = true,
						},
					},
				},
			},
		})
		assert.equal(5, partyLoot(ns).minQuality)
	end)

	it("keeps a higher minimum instead of lowering it to Epic inside an override", function()
		local ns = run({
			[1] = {
				features = {
					partyLoot = {
						itemQualityFilter = {
							[0] = false,
							[1] = false,
							[2] = false,
							[3] = false,
							[4] = false,
							[5] = true,
						},
					},
				},
			},
		})
		assert.equal(5, partyLoot(ns).raidOverride.minQuality)
		assert.equal(5, partyLoot(ns).instanceOverride.minQuality)
	end)

	it("removes the old settings", function()
		local ns = run({
			[1] = {
				features = {
					partyLoot = {
						itemQualityFilter = { [0] = true },
						onlyEpicAndAboveInRaid = true,
						onlyEpicAndAboveInInstance = false,
					},
				},
			},
		})
		local pl = partyLoot(ns)
		assert.is_nil(pl.itemQualityFilter)
		assert.is_nil(pl.onlyEpicAndAboveInRaid)
		assert.is_nil(pl.onlyEpicAndAboveInInstance)
	end)

	it("converts every frame on its own settings", function()
		local ns = run({
			[1] = { features = { partyLoot = { itemQualityFilter = { [0] = false } } } },
			[2] = { features = { partyLoot = { onlyEpicAndAboveInRaid = false } } },
		})
		assert.equal(1, partyLoot(ns, 1).minQuality)
		assert.equal(0, partyLoot(ns, 2).minQuality)
		assert.is_false(partyLoot(ns, 2).raidOverride.enabled)
	end)

	it("skips a frame that has no Party Loot settings of its own", function()
		local ns = run({ [1] = { features = {} } })
		assert.is_nil(ns.db.global.frames[1].features.partyLoot)
	end)

	it("records the version and does not run twice", function()
		local ns = run({ [1] = { features = { partyLoot = {} } } })
		assert.equal(10, ns.db.global.migrationVersion)
		partyLoot(ns).minQuality = 3
		ns.migrations[10]:run()
		assert.equal(3, partyLoot(ns).minQuality)
	end)
end)
