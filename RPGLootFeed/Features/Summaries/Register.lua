local addonName, ns = ...
local G_RLF = ns

G_RLF.FeatureRegistry:Register({
	module = G_RLF.Summaries,
	key = "summaries",
	order = 11,
	logColorARGB = "FF20B2AA",
	logAbbrev = "SUMM",
	-- Consumes the public stream; publishes nothing on it.
	publicEvents = false,
})
