---@type string, table
local addonName, ns = ...

---@class G_RLF
local G_RLF = ns

local PublicStream = G_RLF.PublicStream
local PublicRenderers = G_RLF.PublicRenderers
local LootElementBase = G_RLF.LootElementBase

--- Core's consumer of the public stream: turns an event and its type's renderer
--- into the elements LootDisplay consumes, one for each frame that shows it.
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

--- Run a renderer, isolated so that a broken one cannot break the row.
---@return RLF_RendererDisplay
local function render(renderer, event, total, link, frameConfig)
	local fallback = PublicRenderers.Default
	if renderer ~= fallback then
		local display = securecallfunction(renderer.Render, event, { total = total, link = link }, frameConfig)
		if type(display) == "table" then
			return display
		end
		G_RLF:LogDebug("Renderer returned no display, using the default: " .. event.type, addonName)
	end
	return fallback.Render(event, { total = total, link = link }, frameConfig)
end

--- A row still queued when its module is turned off is dropped. A type with no
--- registered module has only its publisher to decide that.
---@param eventType string
---@return fun(): boolean
local function enabledCheck(eventType)
	return function()
		local key = G_RLF.FeatureKeyForType[eventType]
		local registration = key and G_RLF.FeatureRegistry.features[key]
		return not registration or registration.module:IsEnabled()
	end
end

--- The payload fields every element of an event shares: identity, routing and
--- the per-frame filter inputs. None of them depend on a frame's settings.
---@param event RLF_PublicLootEvent
---@return table
local function routingPayload(event)
	local filter = event.filter or {}
	return {
		key = event.key,
		type = event.type,
		quantity = event.quantity,
		unit = event.unit and event.unit.token,
		filterItemId = filter.itemId,
		filterItemQuality = filter.itemQuality,
		filterItemClassId = filter.itemClassId,
		filterIsCraftingMaterial = filter.isCraftingMaterial,
		filterCurrencyId = filter.currencyId,
		IsEnabled = enabledCheck(event.type),
	}
end

---@param payload table
---@param event RLF_PublicLootEvent
---@return RLF_BaseLootElement
local function newElement(payload, event)
	local element = LootElementBase:fromPayload(payload)
	if event.unit then
		-- Tokens are reassigned on roster changes, so rows go by guid where known.
		element.unitKey = event.unit.guid or event.unit.token
	end
	return element
end

--- The element for one frame's row, rendered with that frame's settings.
---
--- The row hands its stored link (the first event's) only to textFn, which it
--- calls first in every row operation; the other closures reuse that value.
---@param event RLF_PublicLootEvent
---@param renderer RLF_Renderer
---@param frameId integer
---@return RLF_BaseLootElement
local function buildRowElement(event, renderer, frameId)
	local replaces = renderer.mergeMode == PublicRenderers.MergeMode.REPLACE
	local storedLink = event.link
	local quantity = event.quantity

	local function frameConfig()
		return G_RLF.db.global.frames[frameId]
	end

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
			byLink[linkKey] = render(renderer, event, total, storedLink, frameConfig())
		end
		return byLink[linkKey]
	end

	local initial = displayFor(0)
	local isLink = event.link ~= nil and initial.isLink ~= false
	local color = initial.color or {}
	local highlight = initial.highlight

	---@type RLF_ElementPayload
	local payload = routingPayload(event)
	payload.isLink = isLink
	payload.icon = initial.icon
	payload.quality = initial.quality
	payload.topLeftText = initial.topLeftText
	payload.topLeftColor = initial.topLeftColor
	payload.secondaryTextColor = initial.secondaryTextColor
	payload.r, payload.g, payload.b, payload.a = color[1], color[2], color[3], color[4]
	payload.highlight = highlight ~= nil
	payload.highlightColor = highlight and highlight.color
	payload.highlightStyle = highlight and highlight.style
	payload.highlightIndicator = highlight and highlight.indicator
	payload.junkIndicator = initial.junkIndicator
	payload.isCustomLink = initial.onClick ~= nil or nil
	payload.customBehavior = initial.onClick
	payload.showForSeconds = initial.showForSeconds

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
			return securecallfunction(renderer.ItemCount, event, { total = total, link = storedLink }, frameConfig())
		end
	end

	local element = newElement(payload, event)
	element.replacesTotal = replaces or nil
	if initial.sound ~= "" then
		element.acceptedSound = initial.sound
	end
	return element
end

--- Build the element for an event. It carries only what frames need to decide
--- whether to show it; ForFrame(frameId) renders the element for a frame's row.
--- The event is copied: publishers and later subscribers can change theirs
--- without affecting rows.
---@param publicEvent RLF_PublicLootEvent
---@return RLF_BaseLootElement
function PublicEventRows:BuildElement(publicEvent)
	local event = deepCopy(publicEvent, {}) --[[@as RLF_PublicLootEvent]]
	local renderer = PublicRenderers:Get(event.type)
	local element = newElement(routingPayload(event), event)
	element.ForFrame = function(frameId)
		return buildRowElement(event, renderer, frameId)
	end
	-- Once per event, however many frames show it: the sound of the first row
	-- element that has one. LootDisplay passes them in frame order.
	element.onAccepted = function(rowElements)
		for _, rowElement in ipairs(rowElements) do
			if rowElement.acceptedSound then
				self._soundService:PlaySound(rowElement.acceptedSound)
				return
			end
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
