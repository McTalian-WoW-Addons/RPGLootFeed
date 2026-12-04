local assert = require("luassert")
local busted = require("busted")
local spy = busted.spy
local before_each = busted.before_each
local describe = busted.describe
local it = busted.it

describe("PublicRenderers", function()
	local ns, API, Renderers

	before_each(function()
		ns = {
			LogWarn = spy.new(function() end),
			PublicAPI = { ALL_TYPES = "*" },
			ItemQualEnum = { Common = 1 },
			db = { global = { misc = { showOneQuantity = false } } },
			WoWAPI = {
				ItemLoot = {
					GetItemQualityColor = function(quality)
						return quality / 10, 0.5, 0.25
					end,
				},
			},
		}
		Renderers = assert(loadfile("RPGLootFeed/Features/_Internals/PublicRenderers.lua"))("TestAddon", ns)
		API = ns.PublicAPI
	end)

	local function renderer(overrides)
		local r = {
			Render = function()
				return {}
			end,
		}
		for k, v in pairs(overrides or {}) do
			r[k] = v
		end
		return r
	end

	describe("registration", function()
		it("returns the registered renderer for its type only", function()
			local custom = renderer()

			assert.is_true(API.RegisterRenderer("Money", custom))

			assert.are.equal(custom, Renderers:Get("Money"))
			assert.are.equal(Renderers.Default, Renderers:Get("Currency"))
		end)

		it("keeps the first renderer when a type is registered twice", function()
			local first = renderer()
			API.RegisterRenderer("Money", first)

			assert.is_false(API.RegisterRenderer("Money", renderer()))

			assert.are.equal(first, Renderers:Get("Money"))
			assert.spy(ns.LogWarn).was.called(1)
		end)

		it("accepts both merge modes and an ItemCount function", function()
			assert.is_true(API.RegisterRenderer("A", renderer({ mergeMode = "accumulate" })))
			assert.is_true(API.RegisterRenderer("B", renderer({ mergeMode = "replace", ItemCount = function() end })))
		end)

		local invalid = {
			["a non-string type"] = { 5, { Render = function() end } },
			["the reserved type"] = { "*", { Render = function() end } },
			["a non-table renderer"] = { "Money", function() end },
			["a renderer without Render"] = { "Money", {} },
			["an unknown merge mode"] = { "Money", { Render = function() end, mergeMode = "sum" } },
			["a non-function ItemCount"] = { "Money", { Render = function() end, ItemCount = 3 } },
		}
		for name, args in pairs(invalid) do
			it("rejects " .. name, function()
				assert.is_false(API.RegisterRenderer(args[1], args[2]))
				assert.are.equal(Renderers.Default, Renderers:Get("Money"))
				assert.spy(ns.LogWarn).was.called(1)
			end)
		end
	end)

	describe("default renderer", function()
		local function render(event, total, link)
			event.type = event.type or "Other:Thing"
			event.quantity = event.quantity or 1
			return Renderers.Default.Render(event, { total = total or 0, link = link or event.link })
		end

		it("accumulates", function()
			assert.are.equal("accumulate", Renderers.Default.mergeMode)
			assert.is_nil(Renderers.Default.ItemCount)
		end)

		it("shows the stored link, else the name, else the type", function()
			assert.are.equal("[first]", render({ link = "[new]", name = "Thing" }, 1, "[first]").text)
			assert.are.equal("Thing", render({ name = "Thing" }).text)
			assert.are.equal("Other:Thing", render({}).text)
		end)

		it("shows the new total as the amount", function()
			assert.are.equal("x5", render({ quantity = 3 }, 2).amountText)
			assert.are.equal("x-2", render({ quantity = -2 }).amountText)
		end)

		it("hides an amount of one unless the user asks for it", function()
			assert.are.equal("", render({}).amountText)
			ns.db.global.misc.showOneQuantity = true
			assert.are.equal("x1", render({}).amountText)
		end)

		it("colors by quality, with no second line", function()
			local display = render({ quality = 4, icon = 7 })

			assert.are.same({ 0.4, 0.5, 0.25, 1 }, display.color)
			assert.are.equal(4, display.quality)
			assert.are.equal(7, display.icon)
			assert.is_nil(display.secondaryText)
		end)

		it("leaves color and quality unset without a quality when there is a link", function()
			local display = render({ icon = 7, link = "[l]" })

			assert.is_nil(display.color)
			assert.is_nil(display.quality)
		end)

		it("gives an icon with neither quality nor link a plain quality, so it shows", function()
			local display = render({ icon = 7 })

			assert.are.equal(1, display.quality)
			assert.is_nil(display.color)
		end)
	end)
end)
