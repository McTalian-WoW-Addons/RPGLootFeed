local addonName, ns = ...
local G_RLF = ns

G_RLF.FeatureRegistry:Register({
	module = G_RLF.QuestObjectives,
	key = "questObjectives",
	order = 12,
	logColorARGB = "FFFFD700",
	logAbbrev = "QOBJ",
	beta = true,
})
