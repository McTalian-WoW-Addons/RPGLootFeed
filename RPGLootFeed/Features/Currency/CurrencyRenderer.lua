---@type string, table
local addonName, ns = ...

---@class G_RLF
local G_RLF = ns

local Currency = G_RLF.Currency

local ETHEREAL_STRANDS_CURRENCY_ID = 3278

--- How Currency events become rows: the link, the amount, progress toward the cap on the
--- second line and the amount held beside it.
---@class RLF_CurrencyRenderer: RLF_Renderer
local CurrencyRenderer = {}

---@param event RLF_PublicLootEvent
---@return boolean
local function isAccountWideHonor(event)
	return event.id == Currency.currencyApi.GetAccountWideHonorCurrencyID()
end

--- The row's total as the game says to show it. Rows add up the raw quantity, so it is scaled
--- by this event's ratio of shown to raw.
---@param event RLF_PublicLootEvent
---@param total number The row's raw total, this event included
---@return number
local function shownTotal(event, total)
	local shown = event.currency and event.currency.displayQuantity
	if not shown or event.quantity == 0 then
		return total
	end
	return math.floor(total * shown / event.quantity + 0.5)
end

--- Progress toward the cap, colored by how close it is. Empty for a currency without one.
---@param event RLF_PublicLootEvent
---@param config table Currency's feature settings
---@return string
function CurrencyRenderer.FormatCap(event, config)
	local currency = event.currency or {}
	local honor = isAccountWideHonor(event)
	local cap, earned, held
	if honor then
		cap, earned, held = currency.honorMax, currency.honor, currency.honorLevel
	else
		cap, earned, held = currency.max, currency.totalEarned, currency.total
	end
	if not cap or cap <= 0 or not config.lowestColor then
		return ""
	end

	local numerator = (earned and earned > 0) and earned or held or 0
	local percentage = numerator / cap

	local color = config.lowestColor
	if not honor then
		if percentage >= config.upperThreshold then
			color = config.upperColor
		elseif percentage >= config.lowerThreshold then
			color = config.midColor
		end
	end

	local text = "    " .. G_RLF:RGBAToHexFormat(unpack(color)) .. numerator .. " / " .. cap .. "|r"
	if event.id == ETHEREAL_STRANDS_CURRENCY_ID then
		text = text .. "    (" .. G_RLF.L["ClickToOpenCloakTree"] .. ")"
	end
	return text
end

---@param event RLF_PublicLootEvent
---@param state RLF_RendererState
---@param frameConfig? RLF_FrameConfig The frame the row is for
---@return RLF_RendererDisplay
function CurrencyRenderer.Render(event, state, frameConfig)
	local config = Currency._settings:In(frameConfig)
	local total = shownTotal(event, state.total + event.quantity)

	local text = state.link or event.link or ""
	-- Account-wide honor reads as lifetime honor.
	local lifetimeHonor = isAccountWideHonor(event) and Currency.currencyApi.GetLifetimeHonorText()
	if lifetimeHonor then
		text = text:gsub("%[.-%]", function()
			return "[" .. lifetimeHonor .. "]"
		end, 1)
	end

	local amountText = ""
	if total ~= 1 or Currency._settings:CoreOption("showOneQuantity") then
		amountText = "x" .. total
	end

	---@type RLF_RendererDisplay
	local display = {
		text = text,
		amountText = amountText,
		secondaryText = CurrencyRenderer.FormatCap(event, config),
		quality = event.quality,
	}

	if Currency._settings:ShowsIcon(config) then
		display.icon = event.icon
	end

	if event.id == ETHEREAL_STRANDS_CURRENCY_ID then
		display.onClick = function()
			Currency.currencyApi.GenericTraitToggle()
		end
	end

	return display
end

--- The options for the amount held, from a frame's Currency settings.
---@param config table Currency's feature settings
---@return RLF_ItemCountOptions
function CurrencyRenderer.ItemCountOptions(config)
	return {
		color = G_RLF:RGBAToHexFormat(unpack(config.currencyTotalTextColor)),
		wrapChar = config.currencyTotalTextWrapChar,
	}
end

--- The amount held beside the row; the honor level for account-wide honor.
---@param event RLF_PublicLootEvent
---@param _ RLF_RendererState
---@param frameConfig? RLF_FrameConfig
---@return number?, RLF_ItemCountOptions?
function CurrencyRenderer.ItemCount(event, _, frameConfig)
	local config = Currency._settings:In(frameConfig)
	if not config.currencyTotalTextEnabled then
		return nil
	end
	local currency = event.currency or {}
	local held = currency.total
	if isAccountWideHonor(event) then
		held = currency.honorLevel
	end
	return held, CurrencyRenderer.ItemCountOptions(config)
end

G_RLF.PublicAPI.RegisterRenderer(Currency.moduleName, CurrencyRenderer)

G_RLF.CurrencyRenderer = CurrencyRenderer

return CurrencyRenderer
