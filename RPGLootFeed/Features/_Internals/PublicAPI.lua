---@type string, table
local addonName, ns = ...

---@class G_RLF
local G_RLF = ns

local CallbackHandler = LibStub("CallbackHandler-1.0")
local FeatureRegistry = G_RLF.FeatureRegistry

local ALL_TYPES = "*"

--- The surface other addons will use. It lives on the addon namespace only:
--- #713 publishes it as the global RPGLootFeedAPI when version 1 ships.
---
--- PRE-RELEASE: API_VERSION 0 means anything here, including the event shape,
--- may still change. The stability promise starts at version 1: fields are only
--- added, and a removal or meaning change bumps the version.
---
--- Subscribe with dot calls, as with any CallbackHandler library:
---   PublicAPI.RegisterCallback(owner, eventType, fn)
---   PublicAPI.UnregisterCallback(owner, eventType)
---   PublicAPI.UnregisterAllCallbacks(owner)
--- eventType is a loot type such as "Money", or PublicAPI.ALL_TYPES.
--- fn receives (subscribedType, event), so an ALL_TYPES subscriber reads
--- event.type.
---
--- Dispatch is synchronous: subscribers run inside the publish call, those for
--- the event's type before the ALL_TYPES ones. Order within either group is
--- undefined. A subscriber that errors is reported to the error handler and does
--- not stop the others. Every subscriber gets the same event table: treat it as
--- read-only.
---@class RLF_PublicAPI
---@field RegisterCallback fun(owner: table|string, eventType: string, fn: function|string, arg?: any)
---@field UnregisterCallback fun(owner: table|string, eventType: string)
---@field UnregisterAllCallbacks fun(...: table|string)
local PublicAPI = {
	API_VERSION = 0,
	ALL_TYPES = ALL_TYPES,
}

-- CallbackHandler dispatches through securecallfunction, which isolates errors.
local callbacks = CallbackHandler:New(PublicAPI)

--- Core's side of the stream: publishing, and Core's own consumer. Never part of
--- the surface above.
---@class RLF_PublicStream
---@field _coreConsumer? fun(event: RLF_PublicLootEvent)
local PublicStream = {
	_publicApiAdapter = G_RLF.WoWAPI.PublicAPI,
}

local function hasHandlers(registrations, eventType)
	local handlers = registrations and rawget(registrations, eventType)
	return handlers ~= nil and next(handlers) ~= nil
end

--- Would any public subscriber receive an event of this type? Core's own
--- consumer does not count.
---@param eventType string
---@return boolean
function PublicAPI.HasSubscribers(eventType)
	-- insertQueue holds registrations made while an event is being dispatched.
	return hasHandlers(callbacks.events, eventType)
		or hasHandlers(callbacks.events, ALL_TYPES)
		or hasHandlers(callbacks.insertQueue, eventType)
		or hasHandlers(callbacks.insertQueue, ALL_TYPES)
end

--- The event types that exist on this client, whether or not the player has
--- them enabled. A feature module without IsSupported() exists everywhere.
---@return string[]
function PublicAPI.GetAvailableTypes()
	local available = {}
	for _, registration in pairs(FeatureRegistry.features) do
		local module = registration.module
		if registration.publicEvents ~= false and (not module.IsSupported or module:IsSupported()) then
			table.insert(available, registration)
		end
	end
	table.sort(available, function(a, b)
		return a.order < b.order
	end)

	local types = {}
	for i, registration in ipairs(available) do
		types[i] = registration.module.moduleName
	end
	return types
end

local REQUIRED_FIELDS = {
	{ "type", "string" },
	{ "key", "string" },
	{ "quantity", "number" },
	{ "isPlayer", "boolean" },
	{ "source", "string" },
	{ "timestamp", "number" },
}

-- Chat- or unit-derived values that Midnight can hand out as secrets. A secret
-- one must never reach a third party, which would error on comparing it.
local SECRET_REQUIRED_FIELDS = { "type", "key", "quantity" }
local SECRET_OPTIONAL_FIELDS = { "link", "name" }
local SECRET_UNIT_FIELDS = { "name", "realm", "class", "guid" }

local function logDrop(reason)
	G_RLF:LogDebug("Dropped public loot event: " .. reason, addonName)
end

local function stripSecrets(target, fields, prefix)
	for _, field in ipairs(fields) do
		if PublicStream._publicApiAdapter.IsSecretValue(target[field]) then
			target[field] = nil
			G_RLF:LogDebug("Removed secret field from public loot event: " .. prefix .. field, addonName)
		end
	end
end

--- Remove secret values from the event.
---@param event table
---@return string? secretField A required field that is secret, so the event cannot be sent
local function guardSecrets(event)
	for _, field in ipairs(SECRET_REQUIRED_FIELDS) do
		if PublicStream._publicApiAdapter.IsSecretValue(event[field]) then
			return field
		end
	end
	stripSecrets(event, SECRET_OPTIONAL_FIELDS, "")
	if type(event.unit) == "table" then
		stripSecrets(event.unit, SECRET_UNIT_FIELDS, "unit.")
	end
end

---@param event table
---@return string? reason Why the event is invalid
local function validate(event)
	for _, required in ipairs(REQUIRED_FIELDS) do
		local field, expected = required[1], required[2]
		if type(event[field]) ~= expected then
			return field .. " is not a " .. expected
		end
	end
	if event.type == ALL_TYPES then
		return "type is reserved"
	end
end

--- Register Core's own consumer, which receives every published event before any
--- public subscriber. There is one slot; nil clears it. Public subscribers get
--- the same table afterwards and could change it, so the consumer must copy what
--- it needs and never keep a reference to the event.
---@param consumer? fun(event: RLF_PublicLootEvent)
function PublicStream:SetCoreConsumer(consumer)
	self._coreConsumer = consumer
end

--- Send an event to Core, then to subscribers, synchronously. Modifies the table
--- passed in: stamps a missing timestamp and removes secret optional fields. An
--- event that is invalid, or secret in a required field, is dropped and logged.
---@param event RLF_PublicLootEvent
---@return boolean published
function PublicStream:Publish(event)
	if type(event) ~= "table" then
		logDrop("not a table")
		return false
	end

	-- Secrets first: validate() compares values.
	local secretField = guardSecrets(event)
	if secretField then
		logDrop("secret " .. secretField)
		return false
	end

	if event.timestamp == nil then
		event.timestamp = self._publicApiAdapter.GetTime()
	end

	local reason = validate(event)
	if reason then
		logDrop(reason)
		return false
	end

	if self._coreConsumer then
		securecallfunction(self._coreConsumer, event)
	end
	callbacks:Fire(event.type, event)
	callbacks:Fire(ALL_TYPES, event)
	return true
end

G_RLF.PublicStream = PublicStream
G_RLF.PublicAPI = PublicAPI

return PublicAPI
