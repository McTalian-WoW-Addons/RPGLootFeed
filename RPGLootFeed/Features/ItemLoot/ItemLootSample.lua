---@type string, table
local addonName, ns = ...

---@class G_RLF
local G_RLF = ns

local SAMPLE_ITEM_ID = 14344
local SAMPLE_ITEM_LINK = "|cff0070dd|Hitem:14344::::::::60:::::|h[Large Brilliant Shard]|h|r"
local SAMPLE_ITEM_COUNT = 14

--- Build the sample row for the ItemLoot feature in the options preview. It is rendered like a
--- looted row, with the previewed frame's settings, so the two cannot drift apart.
---@param frame integer Frame ID
---@param features table Per-frame feature config
function G_RLF.ItemLoot:GetSampleRows(frame, features)
	if not features.itemLoot or not features.itemLoot.enabled then
		return
	end
	if not self:IsEnabled() then
		return
	end
	local ok, icon = pcall(self.itemLootApi.GetItemIconByID, SAMPLE_ITEM_ID)

	---@type RLF_PublicLootEvent
	local event = {
		type = G_RLF.FeatureModule.ItemLoot,
		key = "sample_item_loot",
		quantity = 2,
		isPlayer = true,
		source = "CHAT_MSG_LOOT",
		id = SAMPLE_ITEM_ID,
		link = SAMPLE_ITEM_LINK,
		quality = G_RLF.ItemQualEnum.Rare,
		icon = ok and icon or nil,
		-- No filter facts: a frame previews its settings even if it filters out the sample item.
		filter = {},
		item = {},
	}
	-- The frame's own element: it goes only to that frame, and plays no sound.
	local element = G_RLF.PublicEventRows:BuildElement(event).ForFrame(frame)
	-- A made-up count: the player may hold none of the sample item.
	element.itemCountFn = function()
		local itemDb = self._settings:Frame(frame) or {}
		if not itemDb.itemCountTextEnabled then
			return nil
		end
		return SAMPLE_ITEM_COUNT, G_RLF.ItemLootRenderer.ItemCountOptions(itemDb)
	end
	element.targetFrame = frame
	element.isSampleRow = true
	element.sampleTooltipText = G_RLF.L["Item Loot"]
	element:Show()
end

return {}
