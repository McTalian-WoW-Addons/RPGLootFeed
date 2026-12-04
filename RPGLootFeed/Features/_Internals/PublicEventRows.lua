---@type string, table
local addonName, ns = ...

---@class G_RLF
local G_RLF = ns

local PublicStream = G_RLF.PublicStream
local PublicRenderers = G_RLF.PublicRenderers
local LootElementBase = G_RLF.LootElementBase

--- Core's consumer of the public stream: turns an event and its type's renderer
--- into the element LootDisplay already consumes.
---@class RLF_PublicEventRows
local PublicEventRows = {
	_soundService = G_RLF.SoundService,
}

local function deepCopy(value, seen)
	if type(value) ~= "table" then
		return value
	end
	if seen[value] then
		return seen[value]
	end
	local copy = {}
	seen[value] = copy
	for k, v in pairs(value) do
		copy[k] = deepCopy(v, seen)
	end
	return copy
end

local function mainFrameConfig()
	return G_RLF.db.global.frames[G_RLF.Frames.MAIN]
end

--- Run a renderer, isolated so that a broken one cannot break the row.
---@return RLF_RendererDisplay
local function render(renderer, event, total, link)
	local fallback = PublicRenderers.Default
	if renderer ~= fallback then
		local display = securecallfunction(renderer.Render, event, { total = total, link = link }, mainFrameConfig())
		if type(display) == "table" then
			return display
		end
		G_RLF:LogDebug("Renderer returned no display, using the default: " .. event.type, addonName)
	end
	return fallback.Render(event, { total = total, link = link }, mainFrameConfig())
end

--- Build the row element for an event. The event is copied: publishers and later
--- subscribers can change theirs without affecting the row.
---
--- The row hands its stored link (the first event's) only to textFn, which it
--- calls first in every row operation; the other closures reuse that value. So an
--- item count deferred a frame can see another frame's link if two frames' rows
--- under one key started from different links. Item keys are the link, so this
--- needs a third-party type whose key is not.
---@param publicEvent RLF_PublicLootEvent
---@return RLF_BaseLootElement
function PublicEventRows:BuildElement(publicEvent)
	local event = deepCopy(publicEvent, {}) --[[@as RLF_PublicLootEvent]]
	local renderer = PublicRenderers:Get(event.type)
	local replaces = renderer.mergeMode == PublicRenderers.MergeMode.REPLACE
	local storedLink = event.link
	local quantity = event.quantity

	-- One Render per (old total, link): the row asks for each field separately.
	local cache = {}
	local function displayFor(total)
		local byLink = cache[total]
		if not byLink then
			byLink = {}
			cache[total] = byLink
		end
		local linkKey = storedLink or false
		if not byLink[linkKey] then
			byLink[linkKey] = render(renderer, event, total, storedLink)
		end
		return byLink[linkKey]
	end

	local initial = displayFor(0)
	local isLink = event.link ~= nil and initial.isLink ~= false
	local filter = event.filter or {}
	local color = initial.color or {}
	local highlight = initial.highlight

	---@type RLF_ElementPayload
	local payload = {
		key = event.key,
		type = event.type,
		quantity = quantity,
		isLink = isLink,
		unit = event.unit and event.unit.token,
		icon = initial.icon,
		quality = initial.quality,
		topLeftText = initial.topLeftText,
		topLeftColor = initial.topLeftColor,
		secondaryTextColor = initial.secondaryTextColor,
		r = color[1],
		g = color[2],
		b = color[3],
		a = color[4],
		highlight = highlight ~= nil,
		highlightColor = highlight and highlight.color,
		highlightStyle = highlight and highlight.style,
		highlightIndicator = highlight and highlight.indicator,
		junkIndicator = initial.junkIndicator,
		isCustomLink = initial.onClick ~= nil or nil,
		customBehavior = initial.onClick,
		showForSeconds = initial.showForSeconds,
		filterItemId = filter.itemId,
		filterItemQuality = filter.itemQuality,
		filterItemClassId = filter.itemClassId,
		filterIsCraftingMaterial = filter.isCraftingMaterial,
		filterCurrencyId = filter.currencyId,
		-- A row still queued when its module is turned off is dropped. A type with no
		-- registered module has only its publisher to decide that.
		IsEnabled = function()
			local key = G_RLF.FeatureKeyForType[event.type]
			local registration = key and G_RLF.FeatureRegistry.features[key]
			return not registration or registration.module:IsEnabled()
		end,
	}

	-- The row passes some closures its old total and others its new one.
	payload.textFn = function(existingQuantity, link)
		if existingQuantity == nil and isLink then
			-- The row's first call asks for the link to store.
			storedLink = event.link
			return event.link
		end
		storedLink = (not replaces and link) or event.link
		return displayFor(existingQuantity or 0).text or ""
	end
	payload.amountTextFn = function(existingQuantity)
		return displayFor(existingQuantity or 0).amountText or ""
	end
	payload.secondaryTextFn = function(newTotal)
		return displayFor(newTotal - quantity).secondaryText or ""
	end
	payload.colorFn = function(newTotal)
		local c = displayFor(newTotal - quantity).color
		if not c then
			return 1, 1, 1, 1
		end
		return c[1], c[2], c[3], c[4] or 1
	end
	payload.coinDataFn = function(existingQuantity)
		local coins = displayFor(existingQuantity or 0).coins
		if coins then
			return coins.gold, coins.silver, coins.copper
		end
	end
	payload.secondaryCoinDataFn = function(existingQuantity)
		local coins = displayFor(existingQuantity or 0).secondaryCoins
		if coins then
			return coins.gold, coins.silver, coins.copper, coins.atlas, coins.atlasSize, coins.goldText
		end
	end
	if initial.icon then
		payload.iconFn = function(existingQuantity)
			return displayFor(existingQuantity or 0).icon or initial.icon
		end
	end
	if renderer.ItemCount then
		-- No argument on a new row, the new total on a merged one. Not cached:
		-- the count reads live state.
		payload.itemCountFn = function(newTotal)
			local total = newTotal and (newTotal - quantity) or 0
			return securecallfunction(
				renderer.ItemCount,
				event,
				{ total = total, link = storedLink },
				mainFrameConfig()
			)
		end
	end

	local element = LootElementBase:fromPayload(payload)
	element.replacesTotal = replaces or nil
	if event.unit then
		-- Tokens are reassigned on roster changes, so rows go by guid where known.
		element.unitKey = event.unit.guid or event.unit.token
	end
	local sound = initial.sound
	if sound and sound ~= "" then
		element.onAccepted = function()
			self._soundService:PlaySound(sound)
		end
	end
	return element
end

---@param event RLF_PublicLootEvent
function PublicEventRows:Consume(event)
	self:BuildElement(event):Show()
end

PublicStream:SetCoreConsumer(function(event)
	PublicEventRows:Consume(event)
end)

G_RLF.PublicEventRows = PublicEventRows

return PublicEventRows
