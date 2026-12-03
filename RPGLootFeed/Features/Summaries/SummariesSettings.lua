---@type string, table
local addonName, ns = ...

---@class G_RLF
local G_RLF = ns

--- What Summaries owns in SavedVariables. Loads before Summaries.lua, which
--- takes the handle.
--- Summary rows: one row that sums up the inventory (junk to sell, bag space).
G_RLF.ModuleSettings:Register({
	key = "summaries",
	frameDefaults = {
		enableIcon = true,
		--- How long a summary row stays, in seconds; 0 uses the feed's normal show time.
		duration = 10,
		--- A row when junk is looted: how many junk items are in the bags and what a
		--- vendor pays for all of them.
		junk = {
			enabled = true,
			showItemCount = true,
			--- When the Vendor addon is installed, count what it will sell by its own
			--- lists instead of poor quality items.
			useVendor = true,
		},
		--- A warning row as the bags fill up.
		bagSpace = {
			enabled = true,
			--- First warning, as a percent of general bag slots in use.
			percentWarn = 80,
			--- Stronger warning, as a percent in use.
			percentUrgent = 90,
			--- Warn when fewer than this many slots are free (0 turns this one off).
			freeSlotsBelow = 5,
		},
	},
})

return {}
