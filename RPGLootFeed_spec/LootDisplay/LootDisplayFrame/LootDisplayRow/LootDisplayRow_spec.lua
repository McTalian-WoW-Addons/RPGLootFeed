local nsMocks = require("RPGLootFeed_spec._mocks.Internal.addonNamespace")
local rowFrameMocks = require("RPGLootFeed_spec._mocks.Internal.LootDisplayRowFrame")
local assert = require("luassert")
local busted = require("busted")
local match = require("luassert.match")
local before_each = busted.before_each
local after_each = busted.after_each
local describe = busted.describe
local it = busted.it
local stub = busted.stub

local MIXIN_FILE = "RPGLootFeed/LootDisplay/LootDisplayFrame/LootDisplayRow/LootDisplayRow.lua"

describe("LootDisplayRowMixin", function()
	local ns, row
	before_each(function()
		-- Define the global G_RLF
		ns = nsMocks:unitLoadedAfter(nsMocks.LoadSections.All)

		-- Load the module before each test
		assert(loadfile(MIXIN_FILE))("TestAddon", ns)
	end)

	it("loads the file and exposes the global mixin table", function()
		assert.is_not_nil(_G.LootDisplayRowMixin)
	end)

	-- Helper: build a mock row with all the mixin methods mixed in and the
	-- minimal stubs that UpdateQuantity / BootstrapFromElement call.
	-- Returns: row, captures
	-- captures.showText = { r, g, b, a } from the last ShowText call
	-- captures.showAmountText = { text, r, g, b, a } from the last ShowAmountText call
	local function buildRow()
		local r = rowFrameMocks.new()
		local captures = { showText = {}, showAmountText = {} }
		-- Mix LootDisplayRowMixin methods into the mock row
		for k, v in pairs(LootDisplayRowMixin) do
			r[k] = v
		end
		-- Mix RowTextMixin methods (ShowText, ShowAmountText, UpdateSecondaryText, etc.)
		assert(loadfile("RPGLootFeed/LootDisplay/LootDisplayFrame/LootDisplayRow/RowTextMixin.lua"))("TestAddon", ns)
		for k, v in pairs(RLF_RowTextMixin) do
			r[k] = v
		end
		-- Replace ShowText/ShowAmountText with capturing fakes
		r.ShowText = function(self, rawText, cr, cg, cb, ca)
			captures.showText = { text = rawText, r = cr, g = cg, b = cb, a = ca }
		end
		r.ShowAmountText = function(self, amountText, cr, cg, cb, ca)
			captures.showAmountText = { text = amountText, r = cr, g = cg, b = cb, a = ca }
		end
		-- Stub mixin methods that touch UI internals we don't need to exercise
		stub(r, "UpdateSecondaryText")
		stub(r, "UpdateItemCount")
		stub(r, "UpdateStyles")
		stub(r, "StyleText")
		stub(r, "UpdateIcon")
		stub(r, "SetupTooltip")
		stub(r, "LogRow")
		stub(r, "StyleExitAnimation")
		stub(r, "Enter")
		stub(r, "PostBootstrapFromElement")
		stub(r, "CleanupLootRoll")
		-- PrimaryText:GetAlpha returns 1 so UpdateQuantity doesn't defer
		r.PrimaryText.GetAlpha = function()
			return 1
		end
		-- EnterAnimation / ElementFadeInAnimation not playing
		r.EnterAnimation = {
			IsPlaying = function()
				return false
			end,
		}
		r.ElementFadeInAnimation = {
			IsPlaying = function()
				return false
			end,
		}
		-- ExitAnimation stubs
		r.ExitAnimation = {
			IsPlaying = function()
				return false
			end,
			Stop = function() end,
			Play = function() end,
		}
		-- HighlightAnimation stubs
		r.HighlightAnimation = {
			Stop = function() end,
			Play = function() end,
		}
		-- Stub RunNextFrame to execute immediately
		_G.RunNextFrame = function(fn)
			fn()
		end
		-- Default db settings for animations
		ns.db.global.animations = ns.db.global.animations or {}
		ns.db.global.animations.update = ns.db.global.animations.update or {}
		ns.db.global.animations.update.disableHighlight = true
		-- Make DbAccessor:Animations() return the mock animations table
		ns.DbAccessor.Animations = function(_, frameType)
			return ns.db.global.animations
		end
		return r, captures
	end

	-- ── Styles ─────────────────────────────────────────────────────────────

	describe("Styles", function()
		-- Every timer bar option setter routes through UpdateRowStyles -> Styles,
		-- so omitting StyleTimerBar here left live rows unable to pick up a
		-- disabled (or restyled) timer bar.
		it("restyles the timer bar so config changes reach live rows", function()
			local r = buildRow()
			for _, method in ipairs({
				"StyleBackground",
				"StyleRowBackdrop",
				"StyleIcon",
				"StyleIconHighlight",
				"StyleUnitPortrait",
				"StyleTimerBar",
				"HandlerOnRightClick",
				"UpdateMouseState",
			}) do
				r[method] = function() end
				stub(r, method)
			end

			r:Styles()

			assert.stub(r.StyleTimerBar).was.called()
			-- Installing the row's scripts can change its mouse flags, so styling
			-- installs the right-click handler and then reasserts the mouse state.
			assert.stub(r.HandlerOnRightClick).was.called()
			assert.stub(r.UpdateMouseState).was.called()
		end)
	end)

	-- ── UpdateQuantity ─────────────────────────────────────────────────────

	describe("UpdateQuantity", function()
		describe("public event elements", function()
			local originalSecureCall

			before_each(function()
				originalSecureCall = _G.securecallfunction
				_G.securecallfunction = function(fn, ...)
					return fn(...)
				end
			end)

			after_each(function()
				_G.securecallfunction = originalSecureCall
			end)

			it("shows the same white on a new and a merged row when the renderer gives no color", function()
				local r, captures = buildRow()
				ns.WoWAPI = { ItemLoot = {} }
				ns.PublicAPI = { ALL_TYPES = "*" }
				ns.PublicStream = { SetCoreConsumer = function() end }
				for _, file in ipairs({ "LootElementBase", "PublicRenderers", "PublicEventRows" }) do
					assert(loadfile("RPGLootFeed/Features/_Internals/" .. file .. ".lua"))("TestAddon", ns)
				end
				ns.PublicAPI.RegisterRenderer("Other:Thing", {
					Render = function()
						return { text = "thing" }
					end,
				})
				local function element()
					return ns.PublicEventRows
						:BuildElement({ type = "Other:Thing", key = "thing", quantity = 1 })
						.ForFrame(1)
				end
				local function shownColor()
					local c = captures.showText
					return { c.r, c.g, c.b, c.a }
				end

				r:BootstrapFromElement(element())
				local bootstrapped = shownColor()
				captures.showText = {}
				r:UpdateQuantity(element())

				assert.equal(2, r.amount)
				assert.same({ 1, 1, 1, 1 }, bootstrapped)
				assert.same(bootstrapped, shownColor())
			end)
		end)

		describe("replacing elements", function()
			local function merge(fields)
				local r, captures = buildRow()
				r.amount = 5
				local seen = {}
				local element = {
					textFn = function(existing)
						seen.text = existing
						return "text"
					end,
					amountTextFn = function(existing)
						seen.amount = existing
						return ""
					end,
					colorFn = function(net)
						seen.color = net
						return 1, 1, 1, 1
					end,
					quantity = 3,
				}
				for k, v in pairs(fields or {}) do
					element[k] = v
				end
				r:UpdateQuantity(element)
				return r, seen
			end

			it("accumulates a direct element, which has no replacesTotal", function()
				local r, seen = merge()

				assert.equal(8, r.amount)
				assert.same({ text = 5, amount = 5, color = 8 }, seen)
			end)

			it("replaces the total and renders from an empty row", function()
				local r, seen = merge({ replacesTotal = true })

				assert.equal(3, r.amount)
				assert.same({ text = 0, amount = 0, color = 3 }, seen)
			end)
		end)

		describe("amount accumulation", function()
			it("passes the OLD amount to amountTextFn, not the already-updated value", function()
				local captures
				row, captures = buildRow()
				row.amount = 1

				local receivedAmount
				local element = {
					textFn = function()
						return "text"
					end,
					quantity = 2,
					itemCount = nil,
					r = 1,
					g = 1,
					b = 1,
					a = 1,
					amountTextFn = function(existingQuantity)
						receivedAmount = existingQuantity
						return "x" .. ((existingQuantity or 0) + 2)
					end,
				}

				row:UpdateQuantity(element)

				-- amountTextFn should have received the old amount (1), not 3
				assert.equal(1, receivedAmount)
			end)

			it("updates self.amount to old + element.quantity", function()
				local captures
				row, captures = buildRow()
				row.amount = 5

				local element = {
					textFn = function()
						return "text"
					end,
					quantity = 3,
					itemCount = nil,
					r = 1,
					g = 1,
					b = 1,
					a = 1,
				}

				row:UpdateQuantity(element)

				assert.equal(8, row.amount)
			end)

			it("displays correct cumulative amount text after multiple updates", function()
				local captures
				row, captures = buildRow()
				row.amount = 1

				-- Simulate the real amountTextFn pattern from ItemLoot/Currency/PartyLoot
				local function makeElement(qty)
					return {
						textFn = function()
							return "text"
						end,
						quantity = qty,
						itemCount = nil,
						r = 1,
						g = 1,
						b = 1,
						a = 1,
						amountTextFn = function(existingQuantity)
							local effective = (existingQuantity or 0) + qty
							return "x" .. effective
						end,
					}
				end

				-- First update: 1 existing + 2 new = 3
				row:UpdateQuantity(makeElement(2))
				assert.equal("x3", captures.showAmountText.text)
				assert.equal(3, row.amount)

				-- Second update: 3 existing + 4 new = 7
				row:UpdateQuantity(makeElement(4))
				assert.equal("x7", captures.showAmountText.text)
				assert.equal(7, row.amount)
			end)

			it("queues deferred updates and applies all deltas in order", function()
				local captures
				row, captures = buildRow()
				row.amount = 1

				local primaryAlpha = 0
				row.PrimaryText.GetAlpha = function()
					return primaryAlpha
				end

				local function makeElement(qty)
					return {
						textFn = function()
							return "text"
						end,
						quantity = qty,
						itemCount = nil,
						r = 1,
						g = 1,
						b = 1,
						a = 1,
						amountTextFn = function(existingQuantity)
							local effective = (existingQuantity or 0) + qty
							return "x" .. effective
						end,
					}
				end

				row:UpdateQuantity(makeElement(2))
				row:UpdateQuantity(makeElement(5))

				assert.is_true(row.updatePending)
				assert.is_not_nil(row.pendingElement)

				primaryAlpha = 1
				row:UpdateQuantity(row.pendingElement)

				assert.is_false(row.updatePending)
				assert.is_nil(row.pendingElement)
				assert.equal("x8", captures.showAmountText.text)
				assert.equal(8, row.amount)
			end)
		end)

		describe("negative amount coloring", function()
			it("overrides color to red when net amount is negative", function()
				local captures
				row, captures = buildRow()
				row.amount = 5

				local element = {
					textFn = function()
						return "-100 Faction"
					end,
					quantity = -10,
					itemCount = nil,
					r = 0.5,
					g = 0.8,
					b = 0.3,
					a = 1,
				}

				row:UpdateQuantity(element)

				assert.equal(1, captures.showText.r)
				assert.equal(0, captures.showText.g)
				assert.equal(0, captures.showText.b)
				assert.equal(0.8, captures.showText.a)
			end)

			it("preserves element color when net amount is positive", function()
				local captures
				row, captures = buildRow()
				row.amount = 10

				local element = {
					textFn = function()
						return "+5 Faction"
					end,
					quantity = 5,
					itemCount = nil,
					r = 0.2,
					g = 0.6,
					b = 0.9,
					a = 1,
				}

				row:UpdateQuantity(element)

				assert.equal(0.2, captures.showText.r)
				assert.equal(0.6, captures.showText.g)
				assert.equal(0.9, captures.showText.b)
				assert.equal(1, captures.showText.a)
			end)

			it("uses colorFn result when net amount is positive and colorFn is provided", function()
				local captures
				row, captures = buildRow()
				row.amount = -3

				local element = {
					textFn = function()
						return "+10 Money"
					end,
					quantity = 10,
					itemCount = nil,
					r = 1,
					g = 0,
					b = 0,
					a = 1,
					colorFn = function(netQty)
						if netQty < 0 then
							return 1, 0, 0, 1
						else
							return 1, 1, 1, 1
						end
					end,
				}

				row:UpdateQuantity(element)

				-- Net is 7 (positive), colorFn returns white, negative override doesn't trigger
				assert.equal(1, captures.showText.r)
				assert.equal(1, captures.showText.g)
				assert.equal(1, captures.showText.b)
				assert.equal(1, captures.showText.a)
			end)

			it("overrides colorFn color when net amount is still negative", function()
				local captures
				row, captures = buildRow()
				row.amount = -20

				local element = {
					textFn = function()
						return "-15 Money"
					end,
					quantity = -15,
					itemCount = nil,
					r = 0.5,
					g = 0.5,
					b = 0.5,
					a = 1,
					colorFn = function(netQty)
						-- colorFn returns some non-red color
						return 0.5, 0.5, 0.5, 1
					end,
				}

				row:UpdateQuantity(element)

				-- Net is -35 (negative), red override takes priority over colorFn
				assert.equal(1, captures.showText.r)
				assert.equal(0, captures.showText.g)
				assert.equal(0, captures.showText.b)
				assert.equal(0.8, captures.showText.a)
			end)
		end)

		-- ── iconFn ─────────────────────────────────────────────────────────
		-- Money is the first (and so far only) module to use iconFn: the row
		-- icon following the accumulated total (e.g. gold/silver/copper coin
		-- denomination) rather than staying fixed at whatever the row was
		-- created with.

		describe("iconFn (dynamic icon recompute on update)", function()
			-- UpdateIcon is stubbed out to a no-op by buildRow(); replace it with
			-- a fake that mimics the real mixin's synchronous `self.icon = icon`
			-- assignment (RowIconMixin.lua:160) so the early-out comparison has
			-- something real to check against.
			local function withIconSpy(r)
				local calls = {}
				r.UpdateIcon = function(self, key, icon, quality)
					table.insert(calls, { key = key, icon = icon, quality = quality })
					self.icon = icon
				end
				return calls
			end

			it("calls iconFn with the OLD amount, mirroring coinDataFn's convention", function()
				local captures
				row, captures = buildRow()
				row.amount = 40
				row.icon = nil
				withIconSpy(row)

				local receivedArg
				local element = {
					textFn = function()
						return "text"
					end,
					quantity = 20,
					r = 1,
					g = 1,
					b = 1,
					a = 1,
					iconFn = function(existingCopper)
						receivedArg = existingCopper
						return "some-icon"
					end,
				}

				row:UpdateQuantity(element)

				assert.equal(40, receivedArg)
			end)

			it("applies the new icon via UpdateIcon when the resolved icon changes", function()
				local captures
				row, captures = buildRow()
				row.amount = 50
				row.icon = "copper-icon"
				local calls = withIconSpy(row)

				local element = {
					textFn = function()
						return "text"
					end,
					quantity = 100,
					r = 1,
					g = 1,
					b = 1,
					a = 1,
					iconFn = function(existingCopper)
						local total = (existingCopper or 0) + 100
						if total >= 10000 then
							return "gold-icon"
						elseif total >= 100 then
							return "silver-icon"
						else
							return "copper-icon"
						end
					end,
				}

				row:UpdateQuantity(element)

				assert.equal(1, #calls)
				assert.equal("silver-icon", calls[1].icon)
				assert.equal("silver-icon", row.icon)
			end)

			it("does not call UpdateIcon when the resolved icon is unchanged (perf early-out)", function()
				local captures
				row, captures = buildRow()
				row.amount = 50
				row.icon = "copper-icon"
				local calls = withIconSpy(row)

				local element = {
					textFn = function()
						return "text"
					end,
					quantity = 10,
					r = 1,
					g = 1,
					b = 1,
					a = 1,
					iconFn = function()
						-- Always resolves to the icon the row already has --
						-- must not queue a redundant UpdateIcon/RunNextFrame call.
						return "copper-icon"
					end,
				}

				row:UpdateQuantity(element)

				assert.equal(0, #calls)
				assert.equal("copper-icon", row.icon)
			end)

			it("does nothing when the element has no iconFn (non-money rows)", function()
				local captures
				row, captures = buildRow()
				row.amount = 5
				row.icon = "some-icon"
				local calls = withIconSpy(row)

				local element = {
					textFn = function()
						return "text"
					end,
					quantity = 1,
					r = 1,
					g = 1,
					b = 1,
					a = 1,
				}

				row:UpdateQuantity(element)

				assert.equal(0, #calls)
				assert.equal("some-icon", row.icon)
			end)
		end)
	end)

	-- ── BootstrapFromElement ───────────────────────────────────────────────

	describe("BootstrapFromElement", function()
		describe("unit row keys", function()
			local function bootstrap(fields)
				local r = buildRow()
				local element = {
					key = "item",
					type = "PartyLoot",
					textFn = function()
						return "text"
					end,
					quantity = 1,
					unit = "party1",
				}
				for k, v in pairs(fields or {}) do
					element[k] = v
				end
				r:BootstrapFromElement(element)
				return r
			end

			it("prefixes a direct element's key with its unit token", function()
				local r = bootstrap()

				assert.equal("party1_item", r.key)
				assert.equal("party1", r.unit)
			end)

			it("prefixes with unitKey but keeps the token as the unit", function()
				local r = bootstrap({ unitKey = "Player-1-A" })

				assert.equal("Player-1-A_item", r.key)
				assert.equal("party1", r.unit)
			end)
		end)

		describe("negative amount coloring", function()
			it("overrides color to red when element quantity is negative", function()
				local captures
				row, captures = buildRow()

				local element = {
					key = "REP_123",
					textFn = function()
						return "-100 Faction"
					end,
					quantity = -100,
					quality = 1,
					r = 0.5,
					g = 0.8,
					b = 0.3,
					a = 1,
					highlight = false,
				}

				row:BootstrapFromElement(element)

				assert.equal(1, captures.showText.r)
				assert.equal(0, captures.showText.g)
				assert.equal(0, captures.showText.b)
				assert.equal(0.8, captures.showText.a)
			end)

			it("preserves element color when element quantity is positive", function()
				local captures
				row, captures = buildRow()

				local element = {
					key = "REP_456",
					textFn = function()
						return "+50 Faction"
					end,
					quantity = 50,
					quality = 1,
					r = 0.2,
					g = 0.6,
					b = 0.9,
					a = 1,
					highlight = false,
				}

				row:BootstrapFromElement(element)

				assert.equal(0.2, captures.showText.r)
				assert.equal(0.6, captures.showText.g)
				assert.equal(0.9, captures.showText.b)
				assert.equal(1, captures.showText.a)
			end)

			it("overrides color to red when element quantity is negative even with nil colors", function()
				local captures
				row, captures = buildRow()

				local element = {
					key = "MONEY",
					textFn = function()
						return "-5g"
					end,
					quantity = -5,
					quality = 1,
					highlight = false,
				}

				row:BootstrapFromElement(element)

				assert.equal(1, captures.showText.r)
				assert.equal(0, captures.showText.g)
				assert.equal(0, captures.showText.b)
				assert.equal(0.8, captures.showText.a)
			end)
		end)

		describe("keeping rows until they are dismissed (issue #400)", function()
			local featureConfig, rightClickAllowed

			before_each(function()
				featureConfig = { keepUntilDismissed = true }
				rightClickAllowed = true
				ns.FeatureKeyForType = { Currency = "currency", ItemLoot = "itemLoot" }
				ns.DbAccessor.Feature = function(_, _, key)
					if key == "currency" then
						return featureConfig
					end
					return {}
				end
				ns.DbAccessor.InteractionAllowed = function()
					return rightClickAllowed
				end
			end)

			local function element(overrides)
				local e = {
					key = "CURRENCY_1",
					type = "Currency",
					textFn = function()
						return "Valor"
					end,
					quantity = 5,
					quality = 1,
					highlight = false,
				}
				for k, v in pairs(overrides or {}) do
					e[k] = v
				end
				return e
			end

			it("never fades a row of a feature set to keep its rows", function()
				row = buildRow()
				row:BootstrapFromElement(element())
				assert.equal(math.pow(2, 19), row.showForSeconds)
				assert.is_true(row.hasElementFadeOverride)
			end)

			it("marks the row, so its countdown bar stays hidden", function()
				row = buildRow()
				row:BootstrapFromElement(element())
				assert.is_true(row.keepsUntilDismissed)
			end)

			it("does not mark a row that fades, or one it recycled from a kept row", function()
				row = buildRow()
				row:BootstrapFromElement(element())
				featureConfig.keepUntilDismissed = false
				row:BootstrapFromElement(element())
				assert.is_false(row.keepsUntilDismissed)
			end)

			it("fades the row as usual when the feature is not set to keep rows", function()
				featureConfig.keepUntilDismissed = false
				row = buildRow()
				row.showForSeconds = 5
				row:BootstrapFromElement(element())
				assert.equal(5, row.showForSeconds)
			end)

			it("fades the row as usual when right-click dismissal is off, so it could never be cleared", function()
				rightClickAllowed = false
				row = buildRow()
				row.showForSeconds = 5
				row:BootstrapFromElement(element())
				assert.equal(5, row.showForSeconds)
			end)

			it("leaves rows of other features alone", function()
				row = buildRow()
				row.showForSeconds = 5
				row:BootstrapFromElement(element({ type = "ItemLoot", key = "ITEM_1" }))
				assert.equal(5, row.showForSeconds)
			end)

			it("leaves a sample row alone, which has its own rules", function()
				row = buildRow()
				row.showForSeconds = 5
				row:BootstrapFromElement(element({ isSampleRow = true }))
				assert.is_false(row.hasElementFadeOverride)
				assert.not_equal(math.pow(2, 19), row.showForSeconds)
			end)

			it("overrides a duration the element asked for", function()
				row = buildRow()
				row:BootstrapFromElement(element({ showForSeconds = 3 }))
				assert.equal(math.pow(2, 19), row.showForSeconds)
			end)

			describe("KeepsUntilDismissed", function()
				it("is false for an element with no feature", function()
					row = buildRow()
					assert.is_false(row:KeepsUntilDismissed({ type = "Notifications" }))
				end)

				it("is false when the feature has no settings", function()
					ns.DbAccessor.Feature = function()
						return nil
					end
					row = buildRow()
					assert.is_false(row:KeepsUntilDismissed(element()))
				end)

				it("is true only with both the setting and right-click dismissal", function()
					row = buildRow()
					assert.is_true(row:KeepsUntilDismissed(element()))
					rightClickAllowed = false
					assert.is_false(row:KeepsUntilDismissed(element()))
				end)
			end)
		end)

		describe("per-element fade override", function()
			it("sets hasElementFadeOverride when element provides showForSeconds", function()
				local captures
				row, captures = buildRow()
				row.showForSeconds = 5

				local element = {
					key = "ITEM_123",
					textFn = function()
						return "Legendary Sword"
					end,
					quantity = 1,
					quality = 5,
					r = 1,
					g = 0.5,
					b = 0,
					a = 1,
					highlight = false,
					showForSeconds = 10,
				}

				row:BootstrapFromElement(element)

				assert.is_true(row.hasElementFadeOverride)
				assert.equal(10, row.showForSeconds)
			end)

			it("does not set hasElementFadeOverride for sample rows", function()
				local captures
				row, captures = buildRow()
				row.showForSeconds = 5

				local element = {
					key = "SAMPLE",
					textFn = function()
						return "Sample"
					end,
					quantity = 1,
					quality = 1,
					highlight = false,
					isSampleRow = true,
					showForSeconds = 99,
				}

				row:BootstrapFromElement(element)

				assert.is_false(row.hasElementFadeOverride)
			end)

			it("does not set hasElementFadeOverride when element has no showForSeconds", function()
				local captures
				row, captures = buildRow()
				row.showForSeconds = 5

				local element = {
					key = "ITEM_456",
					textFn = function()
						return "Common Item"
					end,
					quantity = 1,
					quality = 1,
					r = 1,
					g = 1,
					b = 1,
					a = 1,
					highlight = false,
				}

				row:BootstrapFromElement(element)

				assert.is_falsy(row.hasElementFadeOverride)
				assert.equal(5, row.showForSeconds)
			end)

			it("does not override showForSeconds when filterItemQuality has no frame config", function()
				local captures
				row, captures = buildRow()
				row.showForSeconds = 5
				-- frameType [1] has no itemQualitySettings in its itemLoot config
				ns.db.global.frames[1].features.itemLoot = { enabled = true }

				local element = {
					key = "ITEM_789",
					textFn = function()
						return "Rare Item"
					end,
					quantity = 1,
					quality = 3,
					r = 0,
					g = 0.44,
					b = 0.87,
					a = 1,
					highlight = false,
					filterItemQuality = 3,
				}
				row.frameType = ns.Frames.MAIN

				row:BootstrapFromElement(element)

				assert.is_falsy(row.hasElementFadeOverride)
				assert.equal(5, row.showForSeconds)
			end)

			it("applies per-frame quality duration override when duration > 0", function()
				local captures
				row, captures = buildRow()
				row.showForSeconds = 5
				ns.db.global.frames[1].features.itemLoot = {
					enabled = true,
					itemQualitySettings = {
						[4] = { enabled = true, duration = 12 },
					},
				}

				local element = {
					key = "ITEM_EPIC",
					textFn = function()
						return "Epic Item"
					end,
					quantity = 1,
					quality = 4,
					r = 0.64,
					g = 0.21,
					b = 0.93,
					a = 1,
					highlight = false,
					filterItemQuality = 4,
				}
				row.frameType = ns.Frames.MAIN

				row:BootstrapFromElement(element)

				assert.is_true(row.hasElementFadeOverride)
				assert.equal(12, row.showForSeconds)
			end)

			it("does not override showForSeconds when frame quality duration is 0", function()
				local captures
				row, captures = buildRow()
				row.showForSeconds = 5
				ns.db.global.frames[1].features.itemLoot = {
					enabled = true,
					itemQualitySettings = {
						[2] = { enabled = true, duration = 0 },
					},
				}

				local element = {
					key = "ITEM_UNCOMMON",
					textFn = function()
						return "Uncommon Item"
					end,
					quantity = 1,
					quality = 2,
					r = 0.12,
					g = 1,
					b = 0,
					a = 1,
					highlight = false,
					filterItemQuality = 2,
				}
				row.frameType = ns.Frames.MAIN

				row:BootstrapFromElement(element)

				assert.is_falsy(row.hasElementFadeOverride)
				assert.equal(5, row.showForSeconds)
			end)

			describe("per-item-type duration override (issue #415)", function()
				local function bootstrap(itemLootCfg, element)
					local captures
					row, captures = buildRow()
					row.showForSeconds = 5
					ns.db.global.frames[1].features.itemLoot = itemLootCfg
					row.frameType = ns.Frames.MAIN
					local full = {
						key = "ITEM_TYPED",
						textFn = function()
							return "Typed Item"
						end,
						quantity = 1,
						quality = 4,
						r = 1,
						g = 1,
						b = 1,
						a = 1,
						highlight = false,
					}
					for k, v in pairs(element) do
						full[k] = v
					end
					row:BootstrapFromElement(full)
				end

				it("applies the duration for the item's class when it is above 0", function()
					bootstrap(
						{ enabled = true, itemTypeSettings = { [0] = { duration = 20 } } },
						{ filterItemClassId = 0 }
					)
					assert.is_true(row.hasElementFadeOverride)
					assert.equal(20, row.showForSeconds)
				end)

				it("beats the quality duration when both are set", function()
					bootstrap({
						enabled = true,
						itemTypeSettings = { [4] = { duration = 20 } },
						itemQualitySettings = { [4] = { enabled = true, duration = 9 } },
					}, { filterItemClassId = 4, filterItemQuality = 4 })
					assert.equal(20, row.showForSeconds)
				end)

				it("falls back to the quality duration when the class duration is 0", function()
					bootstrap({
						enabled = true,
						itemTypeSettings = { [4] = { duration = 0 } },
						itemQualitySettings = { [4] = { enabled = true, duration = 9 } },
					}, { filterItemClassId = 4, filterItemQuality = 4 })
					assert.equal(9, row.showForSeconds)
				end)

				it("falls back to the quality duration for a class with no setting", function()
					bootstrap({
						enabled = true,
						itemTypeSettings = { [0] = { duration = 20 } },
						itemQualitySettings = { [4] = { enabled = true, duration = 9 } },
					}, { filterItemClassId = 2, filterItemQuality = 4 })
					assert.equal(9, row.showForSeconds)
				end)

				it("leaves the frame's normal duration alone with no override anywhere", function()
					bootstrap(
						{ enabled = true, itemTypeSettings = { [4] = { duration = 0 } } },
						{ filterItemClassId = 4 }
					)
					assert.is_falsy(row.hasElementFadeOverride)
					assert.equal(5, row.showForSeconds)
				end)

				it("works for an older saved config with no itemTypeSettings table", function()
					bootstrap({ enabled = true }, { filterItemClassId = 4 })
					assert.is_falsy(row.hasElementFadeOverride)
					assert.equal(5, row.showForSeconds)
				end)

				it("is beaten by element.showForSeconds", function()
					bootstrap(
						{ enabled = true, itemTypeSettings = { [4] = { duration = 20 } } },
						{ filterItemClassId = 4, showForSeconds = 99 }
					)
					assert.equal(99, row.showForSeconds)
				end)
			end)

			it("element.showForSeconds takes priority over frame quality duration", function()
				local captures
				row, captures = buildRow()
				row.showForSeconds = 5
				ns.db.global.frames[1].features.itemLoot = {
					enabled = true,
					itemQualitySettings = {
						[5] = { enabled = true, duration = 30 },
					},
				}

				local element = {
					key = "ITEM_LEGENDARY",
					textFn = function()
						return "Legendary Item"
					end,
					quantity = 1,
					quality = 5,
					r = 1,
					g = 0.5,
					b = 0,
					a = 1,
					highlight = false,
					filterItemQuality = 5,
					showForSeconds = 99,
				}
				row.frameType = ns.Frames.MAIN

				row:BootstrapFromElement(element)

				assert.is_true(row.hasElementFadeOverride)
				assert.equal(99, row.showForSeconds)
			end)

			it("preserves per-element showForSeconds when UpdateFadeoutDelay is called", function()
				row = buildRow()
				-- Load the animation mixin so UpdateFadeoutDelay is available
				assert(loadfile("RPGLootFeed/LootDisplay/LootDisplayFrame/LootDisplayRow/RowAnimationMixin.lua"))(
					"TestAddon",
					ns
				)
				for k, v in pairs(RLF_RowAnimationMixin) do
					row[k] = v
				end

				row.showForSeconds = 10
				row.hasElementFadeOverride = true
				row.isSampleRow = false

				-- Stub StyleExitAnimation to avoid UI calls
				stub(row, "StyleExitAnimation")

				row:UpdateFadeoutDelay()

				assert.equal(10, row.showForSeconds)
				assert.stub(row.StyleExitAnimation).was.called(1)
			end)

			it("overwrites showForSeconds with frame default when no override is set", function()
				row = buildRow()
				assert(loadfile("RPGLootFeed/LootDisplay/LootDisplayFrame/LootDisplayRow/RowAnimationMixin.lua"))(
					"TestAddon",
					ns
				)
				for k, v in pairs(RLF_RowAnimationMixin) do
					row[k] = v
				end

				row.showForSeconds = 10
				row.hasElementFadeOverride = false
				row.isSampleRow = false
				row.frameType = ns.Frames.MAIN

				-- Configure the frame default
				ns.db.global.animations.exit = ns.db.global.animations.exit or {}
				ns.db.global.animations.exit.fadeOutDelay = 3

				stub(row, "StyleExitAnimation")

				row:UpdateFadeoutDelay()

				assert.equal(3, row.showForSeconds)
			end)
		end)
	end)

	-- ── SetClickThrough ────────────────────────────────────────────────────

	describe("SetClickThrough", function()
		local function buildClickThroughRow()
			local r = buildRow()
			-- Add EnableMouse to row and its children
			stub(r, "EnableMouse")
			r.SetMouseClickEnabled = function() end
			stub(r, "SetMouseClickEnabled")
			r.SetMouseMotionEnabled = function() end
			stub(r, "SetMouseMotionEnabled")
			r.ClickableButton.EnableMouse = function() end
			stub(r.ClickableButton, "EnableMouse")
			r.Icon.EnableMouse = function() end
			stub(r.Icon, "EnableMouse")
			-- Make ExitAnimation.Play a spy so we can assert on it
			r.ExitAnimation.Play = spy.new(function() end)
			stub(r, "StartTimerBar")
			return r
		end

		it("disables mouse on row, ClickableButton, and Icon when enabled=true", function()
			row = buildClickThroughRow()
			row:SetClickThrough(true)

			assert.is_true(row.isClickThrough)
			assert.stub(row.EnableMouse).was.called_with(row, false)
			assert.stub(row.ClickableButton.EnableMouse).was.called_with(row.ClickableButton, false)
			assert.stub(row.Icon.EnableMouse).was.called_with(row.Icon, false)
		end)

		it("keeps the icon visible in click-through mode (it only loses mouse capture)", function()
			row = buildClickThroughRow()
			row.icon = "Interface\\Icons\\INV_Misc_QuestionMark"
			stub(row.Icon, "Hide")
			stub(row.Icon, "Show")

			row:SetClickThrough(true)

			assert.stub(row.Icon.Hide).was_not.called()
			assert.stub(row.Icon.EnableMouse).was.called_with(row.Icon, false)
		end)

		it("re-enables mouse on row, ClickableButton, and Icon when enabled=false", function()
			row = buildClickThroughRow()
			row.isClickThrough = true
			row:SetClickThrough(false)

			assert.is_false(row.isClickThrough)
			assert.stub(row.EnableMouse).was.called_with(row, true)
			assert.stub(row.ClickableButton.EnableMouse).was.called_with(row.ClickableButton, true)
			assert.stub(row.Icon.EnableMouse).was.called_with(row.Icon, true)
		end)

		it("IsInteractionAllowed asks DbAccessor with the row's frame type", function()
			row = buildClickThroughRow()
			row.frameType = 2
			ns.DbAccessor.InteractionAllowed = spy.new(function()
				return false
			end)

			assert.is_false(row:IsInteractionAllowed("tooltips"))
			assert.spy(ns.DbAccessor.InteractionAllowed).was.called_with(ns.DbAccessor, 2, "tooltips")
		end)

		it("IsInteractionAllowed uses only the global settings for history rows", function()
			row = buildClickThroughRow()
			row.isHistoryMode = true
			ns.DbAccessor.InteractionAllowed = spy.new(function()
				return false
			end)
			ns.DbAccessor.GlobalInteractionAllowed = spy.new(function()
				return true
			end)

			assert.is_true(row:IsInteractionAllowed("itemClicks"))
			assert.spy(ns.DbAccessor.InteractionAllowed).was_not.called()
			assert.spy(ns.DbAccessor.GlobalInteractionAllowed).was.called_with(ns.DbAccessor, "itemClicks")
		end)

		it("IsRowHoverAllowed follows DbAccessor:AllInteractionDisabled", function()
			row = buildClickThroughRow()
			ns.DbAccessor.AllInteractionDisabled = spy.new(function()
				return false
			end)
			assert.is_true(row:IsRowHoverAllowed())

			ns.DbAccessor.AllInteractionDisabled = spy.new(function()
				return true
			end)
			assert.is_false(row:IsRowHoverAllowed())
			assert.spy(ns.DbAccessor.AllInteractionDisabled).was.called_with(ns.DbAccessor, row.frameType)
		end)

		it("UpdateMouseState applies row and child mouse without touching visibility", function()
			row = buildClickThroughRow()
			row.isClickThrough = false
			stub(row.ClickableButton, "Hide")
			stub(row.ClickableButton, "Show")

			row:UpdateMouseState()

			assert.stub(row.EnableMouse).was.called_with(row, true)
			assert.stub(row.ClickableButton.EnableMouse).was.called_with(row.ClickableButton, true)
			assert.stub(row.ClickableButton.Hide).was_not.called()
			assert.stub(row.ClickableButton.Show).was_not.called()
		end)

		it("IsRowHoverAllowed is false for history rows when all interaction is disabled", function()
			row = buildClickThroughRow()
			row.isHistoryMode = true
			ns.db.global.interactions = { disableAllInteraction = true }

			assert.is_false(row:IsRowHoverAllowed())
		end)

		it("drops row mouse when hover highlight and pin are both disallowed", function()
			row = buildClickThroughRow()
			ns.DbAccessor.InteractionAllowed = function(_, _, key)
				return key ~= "hoverHighlight" and key ~= "pinOnHover"
			end
			row:SetClickThrough(false)

			assert.stub(row.EnableMouse).was.called_with(row, true) -- right-click dismiss still captures clicks
			assert.stub(row.SetMouseMotionEnabled).was.called_with(row, false)
			assert.stub(row.ClickableButton.EnableMouse).was.called_with(row.ClickableButton, true)
		end)

		it("drops child mouse when tooltips, item clicks and right-click dismiss are all disallowed", function()
			row = buildClickThroughRow()
			ns.DbAccessor.InteractionAllowed = function(_, _, key)
				return key ~= "tooltips" and key ~= "itemClicks" and key ~= "rightClickDismiss"
			end
			row:SetClickThrough(false)

			assert.stub(row.ClickableButton.EnableMouse).was.called_with(row.ClickableButton, false)
			assert.stub(row.Icon.EnableMouse).was.called_with(row.Icon, false)
			assert.stub(row.EnableMouse).was.called_with(row, true)
		end)

		it("captures clicks across the row while right-click dismiss is on", function()
			row = buildClickThroughRow()
			row:SetClickThrough(false)

			assert.stub(row.EnableMouse).was.called_with(row, true)
			assert.stub(row.SetMouseClickEnabled).was.called_with(row, true)
			assert.stub(row.SetMouseMotionEnabled).was.called_with(row, true)
		end)

		it("keeps the row motion-only (clicks pass through) when right-click dismiss is off", function()
			row = buildClickThroughRow()
			ns.DbAccessor.InteractionAllowed = function(_, _, key)
				return key ~= "rightClickDismiss"
			end
			row:SetClickThrough(false)

			assert.stub(row.EnableMouse).was.called_with(row, true)
			assert.stub(row.SetMouseClickEnabled).was.called_with(row, false)
		end)

		it("never captures clicks across history rows or loot roll rows", function()
			row = buildClickThroughRow()
			row.isHistoryMode = true
			row:SetClickThrough(false)
			assert.stub(row.SetMouseClickEnabled).was_not.called_with(row, true)

			row = buildClickThroughRow()
			row._isLootRollRow = true
			row:SetClickThrough(false)
			assert.stub(row.SetMouseClickEnabled).was_not.called_with(row, true)
		end)

		it("does not touch row click capture when click-through", function()
			row = buildClickThroughRow()
			row:SetClickThrough(true)

			assert.stub(row.SetMouseClickEnabled).was_not.called()
		end)

		it("cleans up hover state when enabled=true and hasMouseOver is true", function()
			_G.GameTooltip = { Hide = spy.new(function() end) }
			row = buildClickThroughRow()
			row.hasMouseOver = true
			row.isHistoryMode = false
			row.HighlightFadeIn = {
				IsPlaying = function()
					return true
				end,
				Stop = function() end,
			}
			stub(row.HighlightFadeIn, "Stop")
			row.HighlightFadeOut = { Play = function() end }
			stub(row.HighlightFadeOut, "Play")

			row:SetClickThrough(true)

			assert.is_false(row.hasMouseOver)
			assert.stub(row.HighlightFadeIn.Stop).was.called(1)
			assert.stub(row.HighlightFadeOut.Play).was.called(1)
			assert.spy(row.ExitAnimation.Play).was.called(1)
			assert.spy(_G.GameTooltip.Hide).was.called(1)
		end)

		it("does not play ExitAnimation in history mode when cleaning up hover", function()
			_G.GameTooltip = { Hide = spy.new(function() end) }
			row = buildClickThroughRow()
			row.hasMouseOver = true
			row.isHistoryMode = true
			row.HighlightFadeIn = {
				IsPlaying = function()
					return false
				end,
				Stop = function() end,
			}
			row.HighlightFadeOut = { Play = function() end }
			stub(row.HighlightFadeOut, "Play")

			row:SetClickThrough(true)

			assert.spy(row.ExitAnimation.Play).was_not.called()
		end)

		it("skips hover cleanup when hasMouseOver is false", function()
			_G.GameTooltip = { Hide = spy.new(function() end) }
			row = buildClickThroughRow()
			row.hasMouseOver = false

			row:SetClickThrough(true)

			assert.spy(row.ExitAnimation.Play).was_not.called()
			assert.spy(_G.GameTooltip.Hide).was_not.called()
		end)

		it("calls ReleasePin on frame when isPinned is true on SetClickThrough(true)", function()
			row = buildClickThroughRow()
			row.isPinned = true
			local mockFrame = { ReleasePin = spy.new(function() end) }
			stub(row, "GetParent").returns(mockFrame)
			row.hasMouseOver = false

			row:SetClickThrough(true)

			assert.spy(mockFrame.ReleasePin).was.called_with(mockFrame, row)
		end)

		it("does not call ReleasePin when isPinned is false on SetClickThrough(true)", function()
			row = buildClickThroughRow()
			row.isPinned = false
			local mockFrame = { ReleasePin = spy.new(function() end) }
			stub(row, "GetParent").returns(mockFrame)
			row.hasMouseOver = false

			row:SetClickThrough(true)

			assert.spy(mockFrame.ReleasePin).was_not.called()
		end)
	end)

	-- ── Chain anchoring ────────────────────────────────────────────────────

	describe("chain anchoring", function()
		local mockFrame

		local function anchorRow()
			local r = buildRow()
			stub(r, "ClearAllPoints")
			stub(r, "SetPoint")
			stub(r, "SetFrameLevel")
			r.PauseGlow = spy.new(function() end)
			r.ResumeGlow = spy.new(function() end)
			r.ReapplySlideStart = spy.new(function() end)
			return r
		end

		before_each(function()
			mockFrame = { vertDir = "BOTTOM", opposite = "TOP", yOffset = 6 }
		end)

		it("anchors the first row to the frame edge at the base frame level", function()
			row = anchorRow()
			row._prev = nil

			row:UpdatePosition(mockFrame)

			assert.stub(row.SetPoint).was.called_with(match.ref(row), "BOTTOM", match.ref(mockFrame), "BOTTOM")
			assert.stub(row.SetFrameLevel).was.called_with(match.ref(row), 500)
			assert.equal(mockFrame, row.anchorTo)
			assert.is_nil(row.opposite)
			assert.is_nil(row.yOffset)
		end)

		it("anchors a later row below the row before it, ten frame levels lower", function()
			row = anchorRow()
			local prev = {
				GetFrameLevel = function()
					return 300
				end,
			}
			row._prev = prev

			row:UpdatePosition(mockFrame)

			assert.stub(row.SetPoint).was.called_with(match.ref(row), "BOTTOM", match.ref(prev), "TOP", 0, 6)
			assert.stub(row.SetFrameLevel).was.called_with(match.ref(row), 290)
			assert.equal(prev, row.anchorTo)
			assert.equal("TOP", row.opposite)
			assert.equal(6, row.yOffset)
		end)

		it("pauses the glow around the move and restores a playing slide's start", function()
			row = anchorRow()

			row:UpdatePosition(mockFrame)

			assert.spy(row.PauseGlow).was.called(1)
			assert.spy(row.ReapplySlideStart).was.called(1)
			assert.spy(row.ResumeGlow).was.called(1)
		end)

		it("re-anchors the next row after the released row's predecessor", function()
			row = anchorRow()
			local nextRow = anchorRow()
			local prev = {
				GetFrameLevel = function()
					return 300
				end,
			}
			row._prev = prev
			row._next = nextRow

			row:UpdateNeighborPositions(mockFrame)

			assert.stub(nextRow.SetPoint).was.called_with(match.ref(nextRow), "BOTTOM", match.ref(prev), "TOP", 0, 6)
		end)

		it("moves the next row to the frame edge when the released row was first", function()
			row = anchorRow()
			local nextRow = anchorRow()
			row._prev = nil
			row._next = nextRow

			row:UpdateNeighborPositions(mockFrame)

			assert.stub(nextRow.SetPoint).was.called_with(match.ref(nextRow), "BOTTOM", match.ref(mockFrame), "BOTTOM")
		end)

		it("leaves a pinned next row alone", function()
			row = anchorRow()
			local nextRow = anchorRow()
			nextRow.isPinned = true
			row._next = nextRow

			row:UpdateNeighborPositions(mockFrame)

			assert.stub(nextRow.ClearAllPoints).was_not.called()
		end)
	end)

	-- ── PinPosition ────────────────────────────────────────────────────────

	describe("PinPosition", function()
		local function buildPinRow()
			local r = buildRow()
			stub(r, "GetBottom").returns(300)
			stub(r, "GetTop").returns(322)
			stub(r, "ClearAllPoints")
			stub(r, "SetPoint")
			r.PauseGlow = function() end
			r.ResumeGlow = function() end
			-- Animation-mixin methods PinPosition relies on; a row that is not animating
			-- reports its anchored edge.
			r.GetVisualEdgeY = function(self, vertDir)
				return vertDir == "BOTTOM" and self:GetBottom() or self:GetTop()
			end
			r.IsShifting = function()
				return false
			end
			r.AbsorbSlideIn = spy.new(function() end)
			r.ReapplySlideStart = spy.new(function() end)
			r.isPinned = false
			r.pinnedFrameOffset = nil
			return r
		end

		it("pins the row with frame-relative anchor (growUp, BOTTOM)", function()
			row = buildPinRow()
			ns.db.global.interactions = { pinOnHover = true }
			local mockFrame = {
				vertDir = "BOTTOM",
				hasPinnedRow = false,
				GetBottom = function()
					return 100
				end,
			}

			row:PinPosition(mockFrame)

			assert.is_true(row.isPinned)
			assert.equal(200, row.pinnedFrameOffset) -- 300 - 100
			assert.is_true(mockFrame.hasPinnedRow)
			assert.stub(row.ClearAllPoints).was.called(1)
			assert.stub(row.SetPoint).was.called_with(match.ref(row), "BOTTOM", match.ref(mockFrame), "BOTTOM", 0, 200)
		end)

		it("pins the row with frame-relative anchor (growDown, TOP)", function()
			row = buildPinRow()
			ns.db.global.interactions = { pinOnHover = true }
			local mockFrame = {
				vertDir = "TOP",
				hasPinnedRow = false,
				GetTop = function()
					return 500
				end,
			}

			row:PinPosition(mockFrame)

			assert.is_true(row.isPinned)
			assert.equal(-178, row.pinnedFrameOffset) -- 322 - 500
			assert.is_true(mockFrame.hasPinnedRow)
		end)

		describe("while the row is still moving", function()
			local function shiftingPinRow(drawnEdge)
				local r = buildPinRow()
				ns.db.global.interactions = { pinOnHover = true }
				r.GetVisualEdgeY = function()
					return drawnEdge
				end
				r.IsShifting = function()
					return true
				end
				r.ShiftAnimation = { Stop = spy.new(function() end) }
				return r
			end

			it("pins at the drawn position, not the anchored one", function()
				row = shiftingPinRow(250) -- anchored at 300, drawn at 250
				local mockFrame = {
					vertDir = "BOTTOM",
					hasPinnedRow = false,
					shiftingRowCount = 2,
					GetBottom = function()
						return 100
					end,
					RestoreRowChain = spy.new(function() end),
					RetargetShiftsAfter = spy.new(function() end),
				}

				row:PinPosition(mockFrame)

				assert.equal(150, row.pinnedFrameOffset) -- 250 - 100
				assert
					.stub(row.SetPoint).was
					.called_with(match.ref(row), "BOTTOM", match.ref(mockFrame), "BOTTOM", 0, 150)
			end)

			it("stops the shift so its OnFinished cannot undo the pin, and counts it out", function()
				row = shiftingPinRow(250)
				local mockFrame = {
					vertDir = "BOTTOM",
					hasPinnedRow = false,
					shiftingRowCount = 2,
					GetBottom = function()
						return 100
					end,
					RestoreRowChain = spy.new(function() end),
					RetargetShiftsAfter = spy.new(function() end),
				}

				row:PinPosition(mockFrame)

				assert.spy(row.ShiftAnimation.Stop).was.called(1)
				assert.equal(1, mockFrame.shiftingRowCount)
				-- Other rows are still shifting, so they restore the chain when they finish.
				assert.spy(mockFrame.RestoreRowChain).was_not.called()
			end)

			it("retargets the rows after it, whose shifts assumed it would finish moving", function()
				row = shiftingPinRow(250)
				local mockFrame = {
					vertDir = "BOTTOM",
					hasPinnedRow = false,
					shiftingRowCount = 2,
					GetBottom = function()
						return 100
					end,
					RestoreRowChain = spy.new(function() end),
					RetargetShiftsAfter = spy.new(function() end),
				}

				row:PinPosition(mockFrame)

				assert.spy(mockFrame.RetargetShiftsAfter).was.called_with(match.ref(mockFrame), match.ref(row))
			end)

			it("does not retarget anything when the pinned row was not shifting", function()
				row = buildPinRow()
				ns.db.global.interactions = { pinOnHover = true }
				local mockFrame = {
					vertDir = "BOTTOM",
					hasPinnedRow = false,
					GetBottom = function()
						return 100
					end,
					RetargetShiftsAfter = spy.new(function() end),
				}

				row:PinPosition(mockFrame)

				assert.spy(mockFrame.RetargetShiftsAfter).was_not.called()
			end)

			it("restores the chain when it was the last row shifting", function()
				row = shiftingPinRow(250)
				local mockFrame = {
					vertDir = "BOTTOM",
					hasPinnedRow = false,
					shiftingRowCount = 1,
					GetBottom = function()
						return 100
					end,
					RestoreRowChain = spy.new(function() end),
					RetargetShiftsAfter = spy.new(function() end),
				}

				row:PinPosition(mockFrame)

				assert.equal(0, mockFrame.shiftingRowCount)
				assert.spy(mockFrame.RestoreRowChain).was.called(1)
				assert.is_true(row.isPinned)
			end)

			it("folds a playing slide-in into the pin and keeps a sideways slide's start", function()
				row = shiftingPinRow(250)
				local mockFrame = {
					vertDir = "BOTTOM",
					hasPinnedRow = false,
					shiftingRowCount = 2,
					GetBottom = function()
						return 100
					end,
					RestoreRowChain = function() end,
					RetargetShiftsAfter = function() end,
				}

				row:PinPosition(mockFrame)

				assert.spy(row.AbsorbSlideIn).was.called(1)
				assert.spy(row.ReapplySlideStart).was.called(1)
			end)
		end)

		it("is a no-op when already pinned", function()
			row = buildPinRow()
			ns.db.global.interactions = { pinOnHover = true }
			row.isPinned = true
			local mockFrame = { vertDir = "BOTTOM", hasPinnedRow = false }

			row:PinPosition(mockFrame)

			assert.stub(row.ClearAllPoints).was_not.called()
			assert.is_false(mockFrame.hasPinnedRow) -- unchanged
		end)

		it("is a no-op when pinOnHover setting is disabled", function()
			row = buildPinRow()
			ns.DbAccessor.InteractionAllowed = function(_, _, key)
				return key ~= "pinOnHover"
			end
			local mockFrame = { vertDir = "BOTTOM", hasPinnedRow = false }

			row:PinPosition(mockFrame)

			assert.is_false(row.isPinned)
			assert.stub(row.ClearAllPoints).was_not.called()
		end)
	end)

	-- ── Reset clears pin state ─────────────────────────────────────────────

	describe("Reset pin state cleanup", function()
		it("clears isPinned and pinnedFrameOffset in Reset()", function()
			-- Build row from the mixin and provide the minimum stubs Reset() needs.
			row = {}
			for k, v in pairs(LootDisplayRowMixin) do
				row[k] = v
			end
			row.isPinned = true
			row.pinnedFrameOffset = 42
			row.cachedSecondaryInline = true
			row.CleanupLootRoll = function() end

			local function noopEl()
				return {
					SetAlpha = function() end,
					SetText = function() end,
					SetTextColor = function() end,
					Hide = function() end,
					SetTexture = function() end,
					SetVertexColor = function() end,
				}
			end

			stub(row, "Hide")
			stub(row, "SetAlpha")
			stub(row, "ClearAllPoints")
			stub(row, "CreateTopLeftText")
			stub(row, "StopAllAnimations")
			stub(row, "ResetHighlightStyle")
			stub(row, "StopScriptedEffects")
			stub(row, "HideCoinDisplay")
			stub(row, "HideSecondaryCoinDisplay")

			row.TopBorder = noopEl()
			row.RightBorder = noopEl()
			row.BottomBorder = noopEl()
			row.LeftBorder = noopEl()
			row.UnitPortrait = noopEl()
			row.HighlightBGOverlay = noopEl()
			row.PrimaryText = noopEl()
			row.AmountText = noopEl()
			row.ItemCountText = noopEl()
			row.SecondaryText = noopEl()
			row.SecondaryLineLayout = { Hide = function() end }
			row.Icon = {
				Reset = function() end,
				SetScript = function() end,
				topLeftText = { Hide = function() end },
				IconBorder = noopEl(),
				NormalTexture = noopEl(),
				HighlightTexture = noopEl(),
				PushedTexture = noopEl(),
			}
			row.ClickableButton = {
				Hide = function() end,
				GetRegions = function() end,
				SetScript = function() end,
			}

			row:Reset()

			assert.is_false(row.isPinned)
			assert.is_nil(row.pinnedFrameOffset)
			-- A pooled row must rebuild its text layout, not inherit the last one's.
			assert.is_nil(row.cachedSecondaryInline)
		end)
	end)
end)
