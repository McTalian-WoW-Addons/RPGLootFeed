local assert = require("luassert")
local busted = require("busted")
local stub = busted.stub
local spy = busted.spy
local before_each = busted.before_each
local after_each = busted.after_each
local describe = busted.describe
local it = busted.it

local fakeCallbackHandler = require("RPGLootFeed_spec._mocks.Libs.CallbackHandler")

describe("PublicEventRows", function()
	local ns, Rows, API, Stream, sent, played, errors, libStub, originalSecureCall
	local mainFrame

	local function load(path)
		return assert(loadfile("RPGLootFeed/" .. path))("TestAddon", ns)
	end

	before_each(function()
		sent, played, errors = {}, {}, {}
		libStub = stub(_G, "LibStub").returns(fakeCallbackHandler)
		originalSecureCall = _G.securecallfunction
		local function caught(ok, ...)
			if not ok then
				table.insert(errors, (...))
				return
			end
			return ...
		end
		_G.securecallfunction = function(fn, ...)
			return caught(pcall(fn, ...))
		end

		mainFrame = { features = {} }
		ns = {
			LogDebug = spy.new(function() end),
			LogInfo = function() end,
			LogWarn = function() end,
			SendMessage = function(_, message, element)
				table.insert(sent, { message = message, element = element })
			end,
			FeatureRegistry = { features = {} },
			FeatureKeyForType = {},
			Frames = { MAIN = 1 },
			ItemQualEnum = { Common = 1 },
			db = { global = { misc = { showOneQuantity = false }, frames = { mainFrame } } },
			SoundService = {
				PlaySound = function(_, sound)
					table.insert(played, sound)
				end,
			},
			WoWAPI = {
				PublicAPI = {
					IsSecretValue = function()
						return false
					end,
					GetTime = function()
						return 1
					end,
				},
				ItemLoot = {
					GetItemQualityColor = function()
						return 0.1, 0.2, 0.3
					end,
				},
			},
		}
		load("Features/_Internals/PublicAPI.lua")
		load("Features/_Internals/LootElementBase.lua")
		load("Features/_Internals/PublicRenderers.lua")
		Rows = load("Features/_Internals/PublicEventRows.lua")
		API, Stream = ns.PublicAPI, ns.PublicStream
	end)

	after_each(function()
		libStub:revert()
		_G.securecallfunction = originalSecureCall
	end)

	local function lootEvent(overrides)
		local event = {
			type = "Other:Thing",
			key = "thing",
			quantity = 3,
			isPlayer = true,
			source = "TEST",
			timestamp = 1,
		}
		for k, v in pairs(overrides or {}) do
			event[k] = v
		end
		return event
	end

	--- Register a renderer that records each call and returns what build() says.
	local function register(build, extra)
		local calls = {}
		local renderer = {
			Render = function(event, state, frameConfig)
				table.insert(calls, { event = event, total = state.total, link = state.link, frame = frameConfig })
				return build(event, state)
			end,
		}
		for k, v in pairs(extra or {}) do
			renderer[k] = v
		end
		assert.is_true(API.RegisterRenderer("Other:Thing", renderer))
		return calls
	end

	local function totals(event, state)
		local total = state.total + event.quantity
		return {
			text = "text " .. total,
			amountText = "x" .. total,
			secondaryText = "second " .. total,
			color = { total / 100, 0, 0 },
			coins = { gold = total, silver = 1, copper = 2 },
			secondaryCoins = { gold = total, silver = 3, copper = 4, atlas = "a", atlasSize = 9, goldText = "g" },
			icon = total,
		}
	end

	--- The row element of the main frame.
	local function build(event)
		return Rows:BuildElement(event).ForFrame(1)
	end

	it("sends the element a published event builds on the existing row message", function()
		assert.is_true(Stream:Publish(lootEvent()))

		assert.are.equal(1, #sent)
		assert.are.equal("RLF_NEW_LOOT", sent[1].message)
		assert.are.equal("thing", sent[1].element.key)
		assert.are.equal("Other:Thing", sent[1].element.type)
		assert.are.equal(3, sent[1].element.quantity)
		assert.is_true(sent[1].element:IsEnabled())
		assert.are.equal("x3", sent[1].element.ForFrame(1).amountTextFn(0))
	end)

	it("copies the event, so later changes to it do not reach the row", function()
		register(function(event)
			return { text = event.item.equipLoc }
		end)
		local event = lootEvent({ item = { equipLoc = "INVTYPE_HEAD" } })
		local element = build(event)

		event.quantity = 99
		event.item.equipLoc = "changed"

		assert.are.equal(3, element.quantity)
		assert.are.equal("INVTYPE_HEAD", element.textFn(5))
	end)

	it("gives the renderer the config of the frame it renders for", function()
		local calls = register(totals)

		build(lootEvent())

		assert.are.equal(mainFrame, calls[1].frame)
		assert.are.equal(0, calls[1].total)
	end)

	it("renders every closure from the old total, whichever total the row passes", function()
		register(totals)
		local element = build(lootEvent())

		-- The row holds 10 and merges this event's 3.
		assert.are.equal("text 13", element.textFn(10))
		assert.are.equal("x13", element.amountTextFn(10))
		assert.are.equal("second 13", element.secondaryTextFn(13))
		assert.are.same({ 0.13, 0, 0, 1 }, { element.colorFn(13) })
		assert.are.same({ 13, 1, 2 }, { element.coinDataFn(10) })
		assert.are.same({ 13, 3, 4, "a", 9, "g" }, { element.secondaryCoinDataFn(10) })
		assert.are.equal(13, element.iconFn(10))
	end)

	it("renders once per total", function()
		local calls = register(totals)
		local element = build(lootEvent())

		element.textFn()
		element.amountTextFn(0)
		element.secondaryTextFn(3)
		element.coinDataFn(0)
		assert.are.equal(1, #calls)

		element.textFn(10)
		element.colorFn(13)
		assert.are.equal(2, #calls)
	end)

	it("hands the row the event's link first, then renders with the row's stored link", function()
		register(function(_, state)
			return { text = state.link }
		end)
		local element = build(lootEvent({ link = "[new]" }))

		assert.is_true(element.isLink)
		assert.are.equal("[new]", element.textFn())
		assert.are.equal("[new]", element.textFn(0, "[new]"))
		assert.are.equal("[first]", element.textFn(2, "[first]"))
	end)

	it("keeps the stored link for the closures the row does not give it to", function()
		register(function(_, state)
			return { amountText = state.link }
		end)
		local element = build(lootEvent({ link = "[new]" }))

		element.textFn(2, "[first]")

		assert.are.equal("[first]", element.amountTextFn(2))
	end)

	it("lets a renderer keep an event with a link from being a link row", function()
		register(function()
			return { text = "plain", isLink = false }
		end)
		local element = build(lootEvent({ link = "[new]" }))

		assert.is_false(element.isLink)
		assert.are.equal("plain", element.textFn())
	end)

	it("maps the static display fields onto the element", function()
		local onClick = function() end
		register(function()
			return {
				icon = 5,
				quality = 4,
				color = { 0.1, 0.2, 0.3, 0.4 },
				secondaryTextColor = { r = 1 },
				topLeftText = "70",
				topLeftColor = { 1, 1, 1 },
				highlight = { color = { 1 }, style = "s", indicator = { atlas = "a", corner = "c" } },
				junkIndicator = { corner = "c" },
				onClick = onClick,
				showForSeconds = 12,
			}
		end)

		local element = build(lootEvent({ link = "[l]" }))

		assert.are.equal(5, element.icon)
		assert.are.equal(4, element.quality)
		assert.are.same({ 0.1, 0.2, 0.3, 0.4 }, { element.r, element.g, element.b, element.a })
		assert.are.same({ r = 1 }, element.secondaryTextColor)
		assert.is_nil(element.secondaryText)
		assert.are.equal("70", element.topLeftText)
		assert.are.same({ 1, 1, 1 }, element.topLeftColor)
		assert.is_true(element.highlight)
		assert.are.same({ 1 }, element.highlightColor)
		assert.are.equal("s", element.highlightStyle)
		assert.are.same({ atlas = "a", corner = "c" }, element.highlightIndicator)
		assert.are.same({ corner = "c" }, element.junkIndicator)
		assert.is_true(element.isCustomLink)
		assert.are.equal(onClick, element.customBehavior)
		assert.are.equal(12, element.showForSeconds)
	end)

	it("leaves a bare display's element plain", function()
		register(function()
			return {}
		end)

		local element = build(lootEvent())

		assert.are.equal("", element.textFn())
		assert.are.equal("", element.amountTextFn(0))
		assert.are.equal("", element.secondaryTextFn(3))
		assert.are.same({ 1, 1, 1, 1 }, { element.colorFn(3) })
		assert.is_nil(element.coinDataFn(0))
		assert.is_nil(element.secondaryCoinDataFn(0))
		assert.is_nil(element.iconFn)
		assert.is_nil(element.itemCountFn)
		assert.is_false(element.highlight)
		assert.is_nil(element.isCustomLink)
		assert.is_nil(element.showForSeconds)
		assert.is_nil(element.onAccepted)
		assert.is_nil(element.acceptedSound)
		assert.is_nil(element.replacesTotal)
		assert.is_nil(element.unitKey)
	end)

	it("drops a row whose registered module has been turned off", function()
		local enabled = true
		ns.FeatureKeyForType["Other:Thing"] = "thing"
		ns.FeatureRegistry.features.thing = {
			module = {
				IsEnabled = function()
					return enabled
				end,
			},
		}
		local element = build(lootEvent())

		assert.is_true(element.IsEnabled())
		enabled = false
		assert.is_false(element.IsEnabled())
	end)

	it("maps the filter inputs", function()
		local element = build(lootEvent({
			filter = { itemId = 1, itemQuality = 2, itemClassId = 3, isCraftingMaterial = true, currencyId = 4 },
		}))

		assert.are.equal(1, element.filterItemId)
		assert.are.equal(2, element.filterItemQuality)
		assert.are.equal(3, element.filterItemClassId)
		assert.is_true(element.filterIsCraftingMaterial)
		assert.are.equal(4, element.filterCurrencyId)
	end)

	it("keys unit rows by guid, keeping the token as the unit", function()
		local element = build(lootEvent({ unit = { token = "party1", guid = "Player-1-A" } }))

		assert.are.equal("party1", element.unit)
		assert.are.equal("Player-1-A", element.unitKey)
	end)

	it("keys unit rows by token without a guid", function()
		local element = build(lootEvent({ unit = { token = "party1" } }))

		assert.are.equal("party1", element.unitKey)
	end)

	it("marks elements of a replacing type", function()
		register(totals, { mergeMode = "replace" })

		assert.is_true(build(lootEvent()).replacesTotal)
	end)

	it("renders a replacing element with the new event's link", function()
		register(function(_, state)
			return { text = state.link }
		end, { mergeMode = "replace" })
		local element = build(lootEvent({ link = "[new]" }))

		assert.are.equal("[new]", element.textFn(0, "[first]"))
	end)

	it("re-runs the item count on every call, without a new event", function()
		local bags, seen = 1, {}
		register(totals, {
			ItemCount = function(_, state)
				table.insert(seen, state.total)
				bags = bags + 1
				return bags, { showSign = true }
			end,
		})
		local element = build(lootEvent())

		assert.are.same({ 2, { showSign = true } }, { element.itemCountFn() })
		assert.are.equal(3, (element.itemCountFn(13)))
		assert.are.equal(4, (element.itemCountFn(13)))
		assert.are.same({ 0, 10, 10 }, seen)
	end)

	it("renders nothing until a frame asks for its row", function()
		local calls = register(totals)

		local element = Rows:BuildElement(lootEvent())

		assert.are.same({}, calls)
		assert.is_nil(element.textFn)
		element.ForFrame(1)
		assert.are.equal(1, #calls)
	end)

	describe("two frames with different settings", function()
		local second

		before_each(function()
			mainFrame.suffix = "main"
			second = { features = {}, suffix = "second" }
			ns.db.global.frames[2] = second
			assert.is_true(API.RegisterRenderer("Other:Thing", {
				Render = function(event, state, frameConfig)
					local total = state.total + event.quantity
					return {
						text = frameConfig.suffix .. " " .. total,
						sound = frameConfig.sound,
						highlight = frameConfig == second and { style = "s" } or nil,
					}
				end,
				ItemCount = function(_, _, frameConfig)
					return frameConfig.suffix
				end,
			}))
		end)

		it("renders the same event differently for each", function()
			local element = Rows:BuildElement(lootEvent())
			local first, other = element.ForFrame(1), element.ForFrame(2)

			assert.are.equal("main 3", first.textFn())
			assert.are.equal("second 3", other.textFn())
			assert.is_false(first.highlight)
			assert.is_true(other.highlight)
			assert.are.equal("main", first.itemCountFn())
			assert.are.equal("second", other.itemCountFn())
		end)

		it("merges a later event with each frame's own settings and total", function()
			local element = Rows:BuildElement(lootEvent())

			assert.are.equal("main 13", element.ForFrame(1).textFn(10))
			assert.are.equal("second 103", element.ForFrame(2).textFn(100))
		end)

		it("keeps each row's stored link apart", function()
			local counted = {}
			API.RegisterRenderer("Other:Linked", {
				Render = function(_, state)
					return { amountText = state.link }
				end,
				ItemCount = function(_, state)
					table.insert(counted, state.link)
				end,
			})
			local element = Rows:BuildElement(lootEvent({ type = "Other:Linked", link = "[new]" }))
			local first, other = element.ForFrame(1), element.ForFrame(2)

			first.textFn(2, "[first]")
			other.textFn(2, "[other]")
			first.itemCountFn()
			other.itemCountFn()

			assert.are.equal("[first]", first.amountTextFn(2))
			assert.are.same({ "[first]", "[other]" }, counted)
		end)

		it("plays one sound per event: that of the first accepting row that has one", function()
			second.sound = "second.ogg"
			local element = Rows:BuildElement(lootEvent())

			element.onAccepted({ element.ForFrame(1), element.ForFrame(2) })
			assert.are.same({ "second.ogg" }, played)

			mainFrame.sound = "main.ogg"
			element = Rows:BuildElement(lootEvent())
			element.onAccepted({ element.ForFrame(1), element.ForFrame(2) })
			assert.are.same({ "second.ogg", "main.ogg" }, played)
		end)

		it("takes no sound from a frame that did not accept the row", function()
			mainFrame.sound = "main.ogg"
			local element = Rows:BuildElement(lootEvent())

			element.onAccepted({ element.ForFrame(2) })

			assert.are.same({}, played)
		end)
	end)

	it("plays nothing for an empty sound", function()
		register(function()
			return { sound = "" }
		end)
		local element = Rows:BuildElement(lootEvent())

		element.onAccepted({ element.ForFrame(1) })

		assert.are.same({}, played)
	end)

	local broken = {
		["errors"] = function()
			error("boom")
		end,
		["returns nothing"] = function() end,
	}
	for name, broke in pairs(broken) do
		it("falls back to the default renderer when one " .. name, function()
			register(broke)

			local element = build(lootEvent({ name = "Thing" }))

			assert.are.equal("Thing", element.textFn())
			assert.are.equal("x3", element.amountTextFn(0))
			assert
				.spy(ns.LogDebug).was
				.called_with(ns, "Renderer returned no display, using the default: Other:Thing", "TestAddon")
		end)
	end

	it("isolates an erroring item count", function()
		register(totals, {
			ItemCount = function()
				error("boom")
			end,
		})

		assert.is_nil(build(lootEvent()).itemCountFn())
		assert.are.equal(1, #errors)
	end)
end)
