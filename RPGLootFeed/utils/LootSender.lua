---@type string, table
local addonName, ns = ...

---@class G_RLF
local G_RLF = ns

--- Decides whether a CHAT_MSG_LOOT line was about the player, shared by Item Loot (which
--- shows the player's own loot) and Party Loot (which must not).
---@class RLF_LootSender
local LootSender = {}

---@class RLF_LootSenderApi
---@field UnitName fun(unit: string): string?
---@field GetUnitName fun(unit: string, showServer: boolean): string?
---@field GetPlayerGuid fun(): string?

--- Is this loot line the player's own?
---
--- The GUID decides whenever both sides have one: a bare name can belong to a character on
--- another realm, but a GUID cannot. The sender name is only trusted when a GUID is missing
--- (not every flavor provides one).
---@param api RLF_LootSenderApi
---@param playerName2 string? The sender as the event reports it, maybe with a realm suffix
---@param guid string? The sender's GUID as the event reports it
---@return boolean isMe
---@return string reason Why, for the log
function LootSender.IsMe(api, playerName2, guid)
	local name = playerName2 or ""
	local sender = name:gsub("%-.+", "")
	-- Forever senders are "First Last"; UnitName("player") returns only the first name.
	local byName = sender == api.UnitName("player") or name == api.GetUnitName("player", false)

	local myGuid = api.GetPlayerGuid()
	if type(guid) == "string" and guid ~= "" and type(myGuid) == "string" and myGuid ~= "" then
		if guid == myGuid then
			return true, "guid matches"
		end
		return false, byName and "guid differs although the name matches" or "guid differs"
	end

	if byName then
		return true, "name matches, no guid to compare"
	end
	return false, "name differs, no guid to compare"
end

G_RLF.LootSender = LootSender

return LootSender
