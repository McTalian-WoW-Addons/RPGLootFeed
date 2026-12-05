---@type string, table
local addonName, ns = ...

---@class G_RLF
local G_RLF = ns

---@class RLF_Money: RLF_Module, AceEvent-3.0
local Money = G_RLF.FeatureBase:new("Money", {
	di = {
		publicStream = "PublicStream",
		defaultIcons = "DefaultIcons",
		itemQualEnum = "ItemQualEnum",
		textTemplateEngine = "TextTemplateEngine",
		moneyApi = "WoWAPI.Money",
		soundService = "SoundService",
	},
	logging = true,
}, "AceEvent-3.0")
Money._settings = G_RLF.ModuleSettings:Get("money")

--- The public event for a change in the player's money. Nil when the amount is zero or nil.
---@param quantity number Signed copper: positive is income, negative is spending
---@param total? number Wallet copper after the change; read now when omitted
---@return RLF_PublicLootEvent?
function Money:BuildEvent(quantity, total)
	if not quantity or quantity == 0 then
		return nil
	end

	return {
		type = G_RLF.FeatureModule.Money,
		key = "MONEY_LOOT",
		quantity = quantity,
		isPlayer = true,
		source = "PLAYER_MONEY",
		money = { total = total or self.moneyApi.GetMoney() },
	}
end

function Money:OnInitialize()
	self.startingMoney = 0
	if self._settings:IsNeeded() then
		self:Enable()
	else
		self:Disable()
	end
end

function Money:OnEnable()
	self:RegisterEvent("PLAYER_MONEY")
	self:RegisterEvent("PLAYER_ENTERING_WORLD")
	-- The game's coin sound is muted only while a loot window is open (see SoundService).
	self:RegisterEvent("LOOT_OPENED")
	self:RegisterEvent("LOOT_CLOSED")
	-- Fires before LOOT_OPENED, so the mute is in place before the sound; not on every client.
	if self.moneyApi.IsValidEvent("LOOT_READY") then
		self:RegisterEvent("LOOT_READY")
	end
	self.startingMoney = self.moneyApi.GetMoney()
end

function Money:OnDisable()
	self:UnregisterEvent("PLAYER_MONEY")
	self:UnregisterEvent("PLAYER_ENTERING_WORLD")
	self:UnregisterEvent("LOOT_OPENED")
	self:UnregisterEvent("LOOT_CLOSED")
	if self.moneyApi.IsValidEvent("LOOT_READY") then
		self:UnregisterEvent("LOOT_READY")
	end
	-- Never leave the game's coin sound muted behind a disabled module.
	self.soundService:ReleaseMoneyLootMute()
end

--- Should the game's coin sound make way for an override? Only if a frame that shows Money
--- has one on: any of them may be the frame that plays it. A module enabled just for public
--- subscribers has nothing to play in its place.
---@return boolean
local function overrideEnabled()
	for _, frameId in ipairs(Money._settings:FrameIds()) do
		local config = Money._settings:Frame(frameId)
		if config and config.enabled and config.overrideMoneyLootSound then
			return true
		end
	end
	return false
end

--- A loot window is opening: silence the game's coin sound so the override can replace it.
function Money:LOOT_READY()
	if overrideEnabled() then
		self.soundService:BeginMoneyLootMute()
	end
end

function Money:LOOT_OPENED()
	if overrideEnabled() then
		self.soundService:BeginMoneyLootMute()
	end
end

--- The loot window closed: the game's coin sound comes back after a short tail.
function Money:LOOT_CLOSED()
	self.soundService:EndMoneyLootMute()
end

function Money:PLAYER_ENTERING_WORLD(eventName)
	self.startingMoney = self.moneyApi.GetMoney()
end

function Money:PLAYER_MONEY(eventName)
	local newMoney = self.moneyApi.GetMoney()
	local amountInCopper = newMoney - self.startingMoney
	if amountInCopper == 0 then
		return
	end
	self.startingMoney = newMoney

	-- Spending is published too: each frame's "only income" setting filters it.
	local event = self:BuildEvent(amountInCopper, newMoney)
	if event then
		self.publicStream:Publish(event)
	end
end

return Money
