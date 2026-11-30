---@type string, table
local addonName, ns = ...

---@class G_RLF
local G_RLF = ns

local version = 11

local migration = {}

--- Highlighting a "quest item" used to cover two things: quest-class items, and items that start
--- a quest. They are separate highlights now (`quest` and `questStarter`). Anyone who had the old
--- one set up keeps what they saw: the items that start a quest take over the old settings, so
--- the same rows are highlighted the same way, and the quest item setting is left as it was.
function migration:run()
	if not G_RLF:ShouldRunMigration(version) then
		return
	end

	local function copy(value)
		if type(value) ~= "table" then
			return value
		end
		local out = {}
		for k, v in pairs(value) do
			out[k] = v
		end
		return out
	end

	for _, frame in pairs(G_RLF.db.global.frames or {}) do
		local itemLoot = frame.features and rawget(frame.features, "itemLoot")
		if type(itemLoot) == "table" then
			for _, setting in ipairs({
				"itemHighlights",
				"itemHighlightColors",
				"itemHighlightStyles",
				"itemHighlightCorners",
			}) do
				local group = rawget(itemLoot, setting)
				if type(group) == "table" and rawget(group, "quest") ~= nil then
					group.questStarter = copy(rawget(group, "quest"))
				end
			end
		end
	end

	G_RLF.db.global.migrationVersion = version
end

G_RLF.migrations[version] = migration

return migration
