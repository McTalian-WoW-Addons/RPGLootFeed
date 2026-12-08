---@type string, table
local addonName, ns = ...

---@class G_RLF
local G_RLF = ns

local Money = G_RLF.Money

--- A wallet total above this many copper (1000g) drops its silver and copper.
local TRUNCATE_WALLET_ABOVE = 10000000

--- How Money events become rows: coins (or plain text), a denomination icon, the sign's
--- color or accountant parentheses, and the wallet total on the second line.
---@class RLF_MoneyRenderer: RLF_Renderer
local MoneyRenderer = {}

--- Decomposes a non-negative copper amount into gold/silver/copper parts. The icon and the
--- coin display share it, so they can never disagree.
---@param totalCopper number Non-negative copper amount
---@return number gold, number silver, number copper
local function decomposeCopper(totalCopper)
	local gold = math.floor(totalCopper / 10000)
	local silver = math.floor((totalCopper % 10000) / 100)
	local copper = totalCopper % 100
	return gold, silver, copper
end

--- Format a copper amount as plain text (e.g. "1g 2s 3c") instead of the
--- real-Texture coin display, mirroring ItemLoot's plainTextPrices formatter.
--- No |T|/|A| markup -> no animation jank.
---@param totalCopper number Non-negative copper amount
---@param colored boolean? Wrap each denomination in its coin color
---@param abbreviate boolean? Collapse to an abbreviated gold-only string at >=1000g
---@return string
local function plainMoneyString(totalCopper, colored, abbreviate)
	local gold, silver, copper = decomposeCopper(totalCopper)

	local function colorWrap(hex, text)
		if colored then
			return "|cff" .. hex .. text .. "|r"
		end
		return text
	end

	if abbreviate and gold >= 1000 then
		local goldText = Money.textTemplateEngine:AbbreviateNumber(gold) .. Money.moneyApi.GetGoldAmountSymbol()
		return colorWrap("ffd700", goldText)
	end

	local parts = {}
	if gold > 0 then
		table.insert(parts, colorWrap("ffd700", gold .. Money.moneyApi.GetGoldAmountSymbol()))
	end
	if silver > 0 or gold > 0 then
		table.insert(parts, colorWrap("c7c7cf", silver .. Money.moneyApi.GetSilverAmountSymbol()))
	end
	table.insert(parts, colorWrap("eda55f", copper .. Money.moneyApi.GetCopperAmountSymbol()))
	return table.concat(parts, " ")
end

--- The wallet total the second line shows.
---@param event RLF_PublicLootEvent
---@return number copper
local function walletTotal(event)
	local total = (event.money and event.money.total) or Money.moneyApi.GetMoney()
	if total > TRUNCATE_WALLET_ABOVE then
		total = math.floor(total / 10000) * 10000
	end
	return total
end

--- The primary line: the sign or accountant mode's "(", and the amount when it is shown as
--- plain text. Otherwise the amount is drawn as coins beside it.
---@param total number Signed copper
---@param config table Money's feature settings
---@return string
function MoneyRenderer.FormatText(total, config)
	local prefix, sign = "", total < 0 and "-" or ""
	-- Accountant mode wraps only negative amounts, and the parentheses replace the minus.
	if config.accountantMode and total < 0 then
		prefix, sign = "(", ""
	end
	local amount = ""
	if config.plainTextMoney then
		amount = plainMoneyString(math.abs(total), config.plainTextMoneyColored, false)
	end
	return prefix .. sign .. amount
end

--- The suffix after the amount: accountant mode's closing ")".
---@param total number Signed copper
---@param config table Money's feature settings
---@return string
function MoneyRenderer.FormatAmountText(total, config)
	if config.accountantMode and total < 0 then
		return ")"
	end
	return ""
end

---@param event RLF_PublicLootEvent
---@param state RLF_RendererState
---@param frameConfig? RLF_FrameConfig The frame the row is for
---@return RLF_RendererDisplay
function MoneyRenderer.Render(event, state, frameConfig)
	local config = Money._settings:In(frameConfig)
	local total = state.total + event.quantity
	local gold, silver, copper = decomposeCopper(math.abs(total))

	---@type RLF_RendererDisplay
	local display = {
		text = MoneyRenderer.FormatText(total, config),
		amountText = MoneyRenderer.FormatAmountText(total, config),
		quality = Money.itemQualEnum.Poor,
		color = total < 0 and { 1, 0, 0, 1 } or { 1, 1, 1, 1 },
		secondaryText = "",
	}

	-- The icon follows the highest denomination of the row's total, so a row that only
	-- ever holds silver or copper doesn't read as gold.
	if Money._settings:ShowsIcon(config) then
		local icons = Money.defaultIcons
		display.icon = (gold > 0 and icons.MONEY) or (silver > 0 and icons.MONEY_SILVER) or icons.MONEY_COPPER
	end

	if not config.plainTextMoney then
		display.coins = { gold = gold, silver = silver, copper = copper }
	end

	if config.showMoneyTotal then
		local wallet = walletTotal(event)
		if config.plainTextMoney then
			display.secondaryText = plainMoneyString(wallet, config.plainTextMoneyColored, config.abbreviateTotal)
		else
			-- A space keeps the second line, where the wallet coins are drawn.
			display.secondaryText = " "
			local walletGold, walletSilver, walletCopper = decomposeCopper(wallet)
			display.secondaryCoins = { gold = walletGold, silver = walletSilver, copper = walletCopper }
			if config.abbreviateTotal and walletGold >= 1000 then
				display.secondaryCoins.goldText = Money.textTemplateEngine:AbbreviateNumber(walletGold)
			end
		end
	end

	-- The sound replaces the game's money *loot* sound; spending money at a vendor, the mail
	-- or the auction house is not loot and would only make a sound the game never made.
	if event.quantity > 0 and config.overrideMoneyLootSound then
		display.sound = config.moneyLootSound
	end

	return display
end

G_RLF.PublicAPI.RegisterRenderer(Money.moduleName, MoneyRenderer)

G_RLF.MoneyRenderer = MoneyRenderer

return MoneyRenderer
