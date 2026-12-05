---@type string, table
local addonName, ns = ...

---@class G_RLF
local G_RLF = ns

local PublicAPI = G_RLF.PublicAPI

--- How a second event with a live row's key changes that row.
---   accumulate  Quantities add up. The default.
---   replace     The new event's quantity becomes the row's total, and the
---               renderer sees an empty row with the new event's link.
--- Declared per renderer, so per type. If roll lifecycle rows (#707) need more
--- than these two, extend the contract then.
local MergeMode = {
	ACCUMULATE = "accumulate",
	REPLACE = "replace",
}

local VALID_MERGE_MODES = {
	[MergeMode.ACCUMULATE] = true,
	[MergeMode.REPLACE] = true,
}

--- What a row already holds when an event is rendered.
---@class RLF_RendererState
---@field total number The row's quantity before this event; 0 on a new row. The new total is total + event.quantity
---@field link? string Stored link of the row's first event; the event's own link on a new row

---@class RLF_RendererCoins
---@field gold? number
---@field silver? number
---@field copper? number

---@class RLF_RendererSecondaryCoins: RLF_RendererCoins
---@field atlas? string Atlas drawn before the coins
---@field atlasSize? number
---@field goldText? string Abbreviated gold amount, shown instead of gold

--- How a row looks. Every field is optional. Fields marked "new row" are read
--- when the row is created; a merged event does not apply them again.
---@class RLF_RendererDisplay
---@field text? string Primary line
---@field isLink? boolean False if a row for an event with a link should not treat it as one. New row
---@field amountText? string Suffix after the primary line, e.g. "x2"
---@field secondaryText? string Second line. Use " " to keep the line for secondaryCoins alone
---@field secondaryTextColor? table With .r, .g, .b. New row
---@field coins? RLF_RendererCoins Coins on the primary line
---@field secondaryCoins? RLF_RendererSecondaryCoins Coins on the second line
---@field icon? number|string
---@field quality? number Border color of the icon. Without it the icon comes from the link. New row
---@field color? number[] {r, g, b, a} of the primary line. Core forces red on a negative total
---@field topLeftText? string Text on the icon's corner. New row
---@field topLeftColor? number[] New row
---@field highlight? { color?: number[], style?: string, indicator?: { atlas: string, corner: string } } Present means highlighted. New row
---@field junkIndicator? { corner: string } New row
---@field onClick? fun() Replaces the link's click behavior. New row
---@field showForSeconds? number Overrides the row's duration. New row
---@field sound? string Sound file Core plays once per event if any frame shows it

---@class RLF_ItemCountOptions
---@field color? string
---@field wrapChar? number G_RLF.WrapCharEnum
---@field showSign? boolean

--- Turns events of one type into row display fields. Render must depend only on
--- its arguments and live game state: Core calls it when it needs the result,
--- possibly several times per row update. Treat the arguments as read-only.
--- frameConfig is the config of the frame being rendered for: Core renders an
--- event once for each frame that shows it. It is the live saved table.
---@class RLF_Renderer
---@field mergeMode? "accumulate"|"replace"
---@field Render fun(event: RLF_PublicLootEvent, state: RLF_RendererState, frameConfig: RLF_FrameConfig?): RLF_RendererDisplay
---@field ItemCount? fun(event: RLF_PublicLootEvent, state: RLF_RendererState, frameConfig: RLF_FrameConfig?): (number|string|nil), RLF_ItemCountOptions? The count beside the amount. Separate from Render because bag changes re-run it without a new event

--- Renderer lookup. Registration is on the public surface (PublicAPI).
---@class RLF_PublicRenderers
local PublicRenderers = {
	MergeMode = MergeMode,
	_itemApi = G_RLF.WoWAPI.ItemLoot,
}

---@type table<string, RLF_Renderer>
local renderers = {}

--- The row built from event data alone: icon, link or name, "xN" from the
--- accumulated quantity, quality color, no second line.
---@type RLF_Renderer
local defaultRenderer = {
	mergeMode = MergeMode.ACCUMULATE,
	Render = function(event, state)
		local total = state.total + event.quantity
		local amountText = ""
		if total ~= 1 or G_RLF.db.global.misc.showOneQuantity then
			amountText = "x" .. total
		end

		local quality = event.quality
		local color = nil
		if quality then
			local r, g, b = PublicRenderers._itemApi.GetItemQualityColor(quality)
			color = { r, g, b, 1 }
		elseif event.icon and not state.link then
			-- A row without a quality takes its icon from the link. With no link
			-- there is nothing to take it from, so give the icon a plain quality.
			quality = G_RLF.ItemQualEnum.Common
		end

		return {
			text = state.link or event.name or event.type,
			amountText = amountText,
			icon = event.icon,
			quality = quality,
			color = color,
		}
	end,
}

PublicRenderers.Default = defaultRenderer

--- The renderer for a type, or the default one.
---@param eventType string
---@return RLF_Renderer
function PublicRenderers:Get(eventType)
	return renderers[eventType] or defaultRenderer
end

local function reject(reason)
	G_RLF:LogWarn("Rejected renderer: " .. reason, addonName)
	return false
end

--- Register how events of a type become rows. A type has one renderer; types
--- without one use the default.
---@param eventType string
---@param renderer RLF_Renderer
---@return boolean registered
function PublicAPI.RegisterRenderer(eventType, renderer)
	if type(eventType) ~= "string" or eventType == PublicAPI.ALL_TYPES then
		return reject("not an event type: " .. tostring(eventType))
	end
	if type(renderer) ~= "table" or type(renderer.Render) ~= "function" then
		return reject(eventType .. " has no Render function")
	end
	if renderer.mergeMode ~= nil and not VALID_MERGE_MODES[renderer.mergeMode] then
		return reject(eventType .. " has unknown mergeMode " .. tostring(renderer.mergeMode))
	end
	if renderer.ItemCount ~= nil and type(renderer.ItemCount) ~= "function" then
		return reject(eventType .. " ItemCount is not a function")
	end
	if renderers[eventType] then
		return reject(eventType .. " already has a renderer")
	end
	renderers[eventType] = renderer
	return true
end

G_RLF.PublicRenderers = PublicRenderers

return PublicRenderers
