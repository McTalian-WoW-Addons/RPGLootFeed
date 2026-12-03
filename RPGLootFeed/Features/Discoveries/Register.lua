local addonName, ns = ...
local G_RLF = ns

G_RLF.FeatureRegistry:Register({
	module = G_RLF.Discoveries,
	key = "discoveries",
	order = 13,
	logColorARGB = "FF66CCFF",
	logAbbrev = "DISC",
	beta = true,
})
