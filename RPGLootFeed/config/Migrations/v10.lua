---@type string, table
local addonName, ns = ...

---@class G_RLF
local G_RLF = ns

local version = 10

local migration = {}

local EPIC = 4
local LEGENDARY = 5

--- The lowest quality a per-quality checkbox set still allows. A quality the table does
--- not mention was left at its default, which was on. The slider tops out at Legendary,
--- so a set that only allows heirlooms or artifacts maps to Legendary.
---@param filter table|nil
---@return number
local function minimumFromFilter(filter)
	filter = filter or {}
	for quality = 0, 7 do
		if filter[quality] ~= false then
			return math.min(quality, LEGENDARY)
		end
	end
	return LEGENDARY
end

--- Party Loot's per-quality checkboxes and its two "Only Epic and Above" toggles became a
--- minimum quality plus an optional override for raids and for other instances.
--- A toggle that was never touched was on (its default), so a missing value counts as on.
--- With both an Epic toggle and a higher minimum, the override keeps the higher one, so
--- the feed shows exactly what it showed before.
function migration:run()
	if not G_RLF:ShouldRunMigration(version) then
		return
	end

	for _, frame in pairs(G_RLF.db.global.frames or {}) do
		local partyLoot = frame.features and rawget(frame.features, "partyLoot")
		if type(partyLoot) == "table" then
			local minQuality = minimumFromFilter(rawget(partyLoot, "itemQualityFilter"))
			local function override(oldKey)
				local old = rawget(partyLoot, oldKey)
				return { enabled = old ~= false, minQuality = math.max(EPIC, minQuality) }
			end
			partyLoot.minQuality = minQuality
			partyLoot.raidOverride = override("onlyEpicAndAboveInRaid")
			partyLoot.instanceOverride = override("onlyEpicAndAboveInInstance")
			partyLoot.itemQualityFilter = nil
			partyLoot.onlyEpicAndAboveInRaid = nil
			partyLoot.onlyEpicAndAboveInInstance = nil
		end
	end

	G_RLF.db.global.migrationVersion = version
end

G_RLF.migrations[version] = migration

return migration
