local assert = require("luassert")
local busted = require("busted")
local stub = busted.stub
local spy = busted.spy
local before_each = busted.before_each
local after_each = busted.after_each
local describe = busted.describe
local it = busted.it

local fakeCallbackHandler = require("RPGLootFeed_spec._mocks.Libs.CallbackHandler")

describe("PublicAPI", function()
	local ns, PublicStream, API
	local secrets, errors, libStub, originalSecureCall

	local function moneyEvent(overrides)
		local event = {
			type = "Money",
			key = "MONEY_LOOT",
			quantity = 125,
			isPlayer = true,
			source = "PLAYER_MONEY",
		}
		for k, v in pairs(overrides or {}) do
			event[k] = v
		end
		return event
	end

	--- CallbackHandler only accepts real functions, so wrap each spy in one.
	---@return table spy
	---@return function subscriber
	local function subscriber()
		local calls = spy.new(function() end)
		return calls, function(...)
			calls(...)
		end
	end

	local function loadModule()
		API = assert(loadfile("RPGLootFeed/Features/_Internals/PublicAPI.lua"))("TestAddon", ns)
		PublicStream = ns.PublicStream
	end

	before_each(function()
		secrets, errors = {}, {}
		libStub = stub(_G, "LibStub").returns(fakeCallbackHandler)
		originalSecureCall = _G.securecallfunction
		_G.securecallfunction = function(fn, ...)
			local ok, err = pcall(fn, ...)
			if not ok then
				table.insert(errors, err)
			end
		end

		ns = {
			LogDebug = spy.new(function() end),
			FeatureRegistry = { features = {} },
			WoWAPI = {
				PublicAPI = {
					IsSecretValue = function(value)
						return value ~= nil and secrets[value] == true
					end,
					GetTime = function()
						return 42.5
					end,
				},
			},
		}
		loadModule()
	end)

	after_each(function()
		libStub:revert()
		_G.securecallfunction = originalSecureCall
	end)

	it("keeps the pre-release surface on the namespace, without publishing", function()
		assert.are.equal(0, API.API_VERSION)
		assert.are.equal(API, ns.PublicAPI)
		assert.is_nil(API.Publish)
		assert.is_nil(API.SetCoreConsumer)
		assert.is_nil(API.SetSubscribersChangedHandler)
		assert.is_nil(_G.RPGLootFeedAPI)
	end)

	describe("subscriptions", function()
		it("delivers an event to subscribers of its type only", function()
			local money, moneyFn = subscriber()
			local currency, currencyFn = subscriber()
			API.RegisterCallback("a", "Money", moneyFn)
			API.RegisterCallback("a", "Currency", currencyFn)
			local event = moneyEvent()

			PublicStream:Publish(event)

			assert.spy(money).was.called_with("Money", event)
			assert.spy(currency).was_not.called()
		end)

		it("delivers every type to an ALL_TYPES subscriber", function()
			local seen = {}
			API.RegisterCallback("a", API.ALL_TYPES, function(name, event)
				table.insert(seen, name .. ":" .. event.type)
			end)

			PublicStream:Publish(moneyEvent())
			PublicStream:Publish(moneyEvent({ type = "Currency" }))

			assert.are.same({ "*:Money", "*:Currency" }, seen)
		end)

		it("stops delivering after UnregisterCallback", function()
			local calls, fn = subscriber()
			API.RegisterCallback("a", "Money", fn)
			API.UnregisterCallback("a", "Money")

			PublicStream:Publish(moneyEvent())

			assert.spy(calls).was_not.called()
		end)

		it("removes all of one owner's subscriptions with UnregisterAllCallbacks", function()
			local mine, mineFn = subscriber()
			local other, otherFn = subscriber()
			API.RegisterCallback("a", "Money", mineFn)
			API.RegisterCallback("a", API.ALL_TYPES, mineFn)
			API.RegisterCallback("b", "Money", otherFn)

			API.UnregisterAllCallbacks("a")
			PublicStream:Publish(moneyEvent())

			assert.spy(mine).was_not.called()
			assert.spy(other).was.called(1)
		end)
	end)

	describe("dispatch", function()
		it("runs subscribers before Publish returns, type subscribers first", function()
			local order = {}
			API.RegisterCallback("all", API.ALL_TYPES, function()
				table.insert(order, "all")
			end)
			API.RegisterCallback("typed", "Money", function()
				table.insert(order, "typed")
			end)

			assert.is_true(PublicStream:Publish(moneyEvent()))
			table.insert(order, "returned")

			assert.are.same({ "typed", "all", "returned" }, order)
		end)

		it("keeps delivering when a subscriber errors", function()
			local survivor, survivorFn = subscriber()
			local all, allFn = subscriber()
			API.RegisterCallback("bad1", "Money", function()
				error("boom")
			end)
			API.RegisterCallback("good", "Money", survivorFn)
			API.RegisterCallback("bad2", "Money", function()
				error("bang")
			end)
			API.RegisterCallback("all", API.ALL_TYPES, allFn)

			assert.has_no.errors(function()
				PublicStream:Publish(moneyEvent())
			end)

			assert.spy(survivor).was.called(1)
			assert.spy(all).was.called(1)
			assert.are.equal(2, #errors)
		end)
	end)

	describe("Core consumer", function()
		it("receives the event before any public subscriber", function()
			local order = {}
			API.RegisterCallback("typed", "Money", function()
				table.insert(order, "typed")
			end)
			API.RegisterCallback("all", API.ALL_TYPES, function()
				table.insert(order, "all")
			end)
			PublicStream:SetCoreConsumer(function(event)
				table.insert(order, "core:" .. event.type)
			end)

			PublicStream:Publish(moneyEvent())

			assert.are.same({ "core:Money", "typed", "all" }, order)
		end)

		it("does not count as a subscriber", function()
			PublicStream:SetCoreConsumer(function() end)

			assert.is_false(API.HasSubscribers("Money"))
		end)

		it("does not stop public subscribers when it errors", function()
			local calls, fn = subscriber()
			API.RegisterCallback("a", "Money", fn)
			PublicStream:SetCoreConsumer(function()
				error("boom")
			end)

			assert.is_true(PublicStream:Publish(moneyEvent()))

			assert.spy(calls).was.called(1)
			assert.are.equal(1, #errors)
		end)

		it("receives nothing for a dropped event", function()
			local calls, fn = subscriber()
			PublicStream:SetCoreConsumer(fn)

			PublicStream:Publish({ type = "Money" })

			assert.spy(calls).was_not.called()
		end)

		it("can be cleared", function()
			local calls, fn = subscriber()
			PublicStream:SetCoreConsumer(fn)
			PublicStream:SetCoreConsumer(nil)

			PublicStream:Publish(moneyEvent())

			assert.spy(calls).was_not.called()
		end)
	end)

	describe("HasSubscribers", function()
		it("is false with no subscribers", function()
			assert.is_false(API.HasSubscribers("Money"))
		end)

		it("is true only for the subscribed type", function()
			API.RegisterCallback("a", "Money", function() end)

			assert.is_true(API.HasSubscribers("Money"))
			assert.is_false(API.HasSubscribers("Currency"))
		end)

		it("is true for any type with an ALL_TYPES subscriber", function()
			API.RegisterCallback("a", API.ALL_TYPES, function() end)

			assert.is_true(API.HasSubscribers("Currency"))
		end)

		it("stays true until the last subscriber of a type leaves", function()
			API.RegisterCallback("a", "Money", function() end)
			API.RegisterCallback("b", "Money", function() end)

			API.UnregisterCallback("a", "Money")
			assert.is_true(API.HasSubscribers("Money"))

			API.UnregisterCallback("b", "Money")
			assert.is_false(API.HasSubscribers("Money"))
		end)

		it("is false for every type once the ALL_TYPES subscriber leaves", function()
			API.RegisterCallback("a", API.ALL_TYPES, function() end)
			API.UnregisterAllCallbacks("a")

			assert.is_false(API.HasSubscribers("Money"))
			assert.is_false(API.HasSubscribers("Currency"))
		end)

		it("counts a registration made during a dispatch once it ends", function()
			API.RegisterCallback("a", "Money", function()
				API.RegisterCallback("b", "Currency", function() end)
			end)

			PublicStream:Publish(moneyEvent())

			assert.is_true(API.HasSubscribers("Currency"))
		end)
	end)

	describe("subscribers-changed handler", function()
		local changes

		before_each(function()
			changes = {}
			PublicStream:SetSubscribersChangedHandler(function(eventType, inUse)
				table.insert(changes, { eventType, inUse })
			end)
		end)

		it("fires on a type's first subscriber and not on later ones", function()
			API.RegisterCallback("a", "Money", function() end)
			API.RegisterCallback("b", "Money", function() end)
			API.RegisterCallback("a", "Money", function() end)

			assert.are.same({ { "Money", true } }, changes)
		end)

		it("fires when the last subscriber leaves", function()
			API.RegisterCallback("a", "Money", function() end)
			API.RegisterCallback("b", "Money", function() end)
			API.UnregisterCallback("a", "Money")
			API.UnregisterCallback("b", "Money")
			API.UnregisterCallback("b", "Money")

			assert.are.same({ { "Money", true }, { "Money", false } }, changes)
		end)

		it("reports ALL_TYPES under its own name", function()
			API.RegisterCallback("a", API.ALL_TYPES, function() end)
			API.UnregisterAllCallbacks("a")

			assert.are.same({ { "*", true }, { "*", false } }, changes)
		end)

		it("fires for a registration made during a dispatch", function()
			API.RegisterCallback("a", "Money", function()
				API.RegisterCallback("b", "Currency", function() end)
			end)

			PublicStream:Publish(moneyEvent())

			assert.are.same({ { "Money", true }, { "Currency", true } }, changes)
		end)

		it("sees the new state from HasSubscribers", function()
			local seen = {}
			PublicStream:SetSubscribersChangedHandler(function(eventType)
				table.insert(seen, API.HasSubscribers(eventType))
			end)

			API.RegisterCallback("a", "Money", function() end)
			API.UnregisterCallback("a", "Money")

			assert.are.same({ true, false }, seen)
		end)

		it("does not break subscribing when it errors", function()
			PublicStream:SetSubscribersChangedHandler(function()
				error("boom")
			end)

			assert.has_no.errors(function()
				API.RegisterCallback("a", "Money", function() end)
			end)

			assert.is_true(API.HasSubscribers("Money"))
			assert.are.equal(1, #errors)
		end)

		it("ignores Core's consumer", function()
			PublicStream:SetCoreConsumer(function() end)

			assert.are.same({}, changes)
		end)

		it("can be cleared", function()
			PublicStream:SetSubscribersChangedHandler(nil)

			API.RegisterCallback("a", "Money", function() end)

			assert.are.same({}, changes)
		end)
	end)

	describe("timestamp", function()
		it("stamps a missing timestamp", function()
			local event = moneyEvent()
			PublicStream:Publish(event)
			assert.are.equal(42.5, event.timestamp)
		end)

		it("keeps a timestamp the publisher set", function()
			local event = moneyEvent({ timestamp = 7 })
			PublicStream:Publish(event)
			assert.are.equal(7, event.timestamp)
		end)
	end)

	describe("secret values", function()
		local received

		before_each(function()
			local fn
			received, fn = subscriber()
			API.RegisterCallback("a", API.ALL_TYPES, fn)
		end)

		for _, field in ipairs({ "link", "name" }) do
			it("removes a secret " .. field, function()
				secrets["hidden"] = true
				local event = moneyEvent({ [field] = "hidden" })

				assert.is_true(PublicStream:Publish(event))

				assert.is_nil(event[field])
				assert.spy(received).was.called(1)
			end)
		end

		for _, field in ipairs({ "name", "realm", "class", "guid" }) do
			it("removes a secret unit." .. field .. " and keeps the token", function()
				secrets["hidden"] = true
				local unit = { token = "party1", name = "Ann", realm = "Realm", class = "MAGE", guid = "Player-1" }
				unit[field] = "hidden"
				local event = moneyEvent({ unit = unit })

				assert.is_true(PublicStream:Publish(event))

				assert.is_nil(event.unit[field])
				assert.are.equal("party1", event.unit.token)
			end)
		end

		for field, value in pairs({ type = "Money", key = "MONEY_LOOT", quantity = 125 }) do
			it("drops the event when " .. field .. " is secret", function()
				secrets[value] = true

				assert.is_false(PublicStream:Publish(moneyEvent()))

				assert.spy(received).was_not.called()
				assert.spy(ns.LogDebug).was.called_with(ns, "Dropped public loot event: secret " .. field, "TestAddon")
			end)
		end
	end)

	describe("validation", function()
		local received

		before_each(function()
			local fn
			received, fn = subscriber()
			API.RegisterCallback("a", API.ALL_TYPES, fn)
		end)

		local function assertDropped(event)
			assert.has_no.errors(function()
				assert.is_false(PublicStream:Publish(event))
			end)
			assert.spy(received).was_not.called()
			assert.spy(ns.LogDebug).was.called(1)
		end

		for _, field in ipairs({ "type", "key", "quantity", "isPlayer", "source" }) do
			it("drops an event without " .. field, function()
				local event = moneyEvent()
				event[field] = nil
				assertDropped(event)
			end)
		end

		for field, value in pairs({
			type = 1,
			key = 1,
			quantity = "1",
			isPlayer = "yes",
			source = 1,
			timestamp = "now",
		}) do
			it("drops an event whose " .. field .. " has the wrong type", function()
				assertDropped(moneyEvent({ [field] = value }))
			end)
		end

		it("drops an event using the reserved ALL_TYPES type", function()
			assertDropped(moneyEvent({ type = "*" }))
		end)

		it("drops a value that is not a table", function()
			assertDropped(nil)
		end)

		it("accepts false and zero in required fields", function()
			assert.is_true(PublicStream:Publish(moneyEvent({ isPlayer = false, quantity = 0 })))
		end)
	end)

	describe("GetAvailableTypes", function()
		local isRetail, isForever, expansion

		--- Load a real feature module, so its own flavor gate answers, and register it.
		local function loadFeature(name)
			local path = "RPGLootFeed/Features/" .. name .. "/" .. name .. ".lua"
			ns[name] = assert(loadfile(path))("TestAddon", ns)
			assert(loadfile("RPGLootFeed/Features/" .. name .. "/Register.lua"))("TestAddon", ns)
		end

		local function loadRegistration(name)
			ns[name] = { moduleName = name }
			assert(loadfile("RPGLootFeed/Features/" .. name .. "/Register.lua"))("TestAddon", ns)
		end

		before_each(function()
			ns.Expansion = { WOTLK = 2, BFA = 7 }
			-- Feature modules take a settings handle when they load.
			ns.ModuleSettings = {
				Get = function()
					return {}
				end,
			}
			ns.FeatureBase = {
				new = function(_, name)
					return {
						moduleName = name,
						isRetail = function()
							return isRetail
						end,
						isForever = function()
							return isForever
						end,
						currencyApi = {
							GetExpansionLevel = function()
								return expansion
							end,
						},
					}
				end,
			}
			ns.FeatureRegistry.Register = function(registry, opts)
				registry.features[opts.key] = opts
			end
			-- Every Register.lua in the addon, so a new or private feature shows up here.
			for _, name in ipairs({
				"ItemLoot",
				"PartyLoot",
				"Money",
				"Experience",
				"Reputation",
				"Professions",
				"Transmog",
				"LootRolls",
				"Summaries",
			}) do
				loadRegistration(name)
			end
			loadFeature("Currency")
			loadFeature("TravelPoints")
		end)

		local function types(currency, travelPoints)
			local list = { "ItemLoot", "PartyLoot" }
			local function add(...)
				for _, name in ipairs({ ... }) do
					table.insert(list, name)
				end
			end
			if currency then
				add("Currency")
			end
			add("Money", "Experience", "Reputation", "Professions")
			if travelPoints then
				add("TravelPoints")
			end
			add("Transmog")
			return list
		end

		for _, flavor in ipairs({
			{ "Retail", true, false, 11, types(true, true) },
			{ "Forever", true, true, 0, types(true, false) },
			{ "MoP Classic", false, false, 4, types(true, false) },
			{ "TBC Anniversary", false, false, 1, types(false, false) },
			{ "Classic Era", false, false, 0, types(false, false) },
		}) do
			it("lists the public types of " .. flavor[1] .. " in feature order", function()
				isRetail, isForever, expansion = flavor[2], flavor[3], flavor[4]
				assert.are.same(flavor[5], API.GetAvailableTypes())
			end)
		end
	end)
end)
