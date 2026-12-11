---@diagnostic disable: need-check-nil
local assert = require("luassert")
local busted = require("busted")
local before_each = busted.before_each
local describe = busted.describe
local it = busted.it

local itemLootModule = require("RPGLootFeed_spec._mocks.Internal.itemLootModule")
local makeItemInfo = itemLootModule.makeItemInfo

describe("ItemLoot renderer", function()
	---@type RLF_ItemLoot, table
	local ItemLoot, ns, renderer, known

	before_each(function()
		local seen
		ns, ItemLoot, seen = itemLootModule.load()
		renderer = seen.renderers.ItemLoot

		-- The renderer reads the item back from the client; hand it a copy of the stub.
		known = {}
		ItemLoot.itemInfo = {
			new = function(_, _, link)
				local info = known[link]
				if not info then
					return nil
				end
				local copy = {}
				for k, v in pairs(info) do
					copy[k] = v
				end
				return copy
			end,
		}
		ItemLoot.itemLootApi.GetItemInfo = function(link)
			if known[link] then
				return link
			end
		end
	end)

	--- A frame showing Item Loot with the spec's settings.
	local function frameConfig()
		return {
			features = { itemLoot = ns.db.global.item },
			styling = ns.DbAccessor:Styling(ns.Frames.MAIN),
		}
	end

	--- Render the event ItemLoot builds for an item.
	---@param total? number What the row already holds
	---@param link? string The row's stored link
	local function render(info, quantity, fromLink, total, link)
		known[info.itemLink] = info
		local event = ItemLoot:BuildEvent(info, quantity, fromLink)
		return renderer.Render(event, { total = total or 0, link = link or event.link }, frameConfig())
	end

	local function coins(display)
		local c = display.secondaryCoins
		if c then
			return c.gold, c.silver, c.copper, c.atlas, c.atlasSize
		end
	end

	local function itemCount(info)
		return renderer.ItemCount(ItemLoot:BuildEvent(info, 1), { total = 0 }, frameConfig())
	end

	describe("Render", function()
		it("shows the icon when icons are enabled", function()
			local info = makeItemInfo()
			local display = render(info, 1)

			assert.equals(info.itemTexture, display.icon)
		end)

		it("shows no icon when item icons are disabled", function()
			ns.db.global.item.enableIcon = false
			local info = makeItemInfo()
			local display = render(info, 1)

			assert.is_nil(display.icon)
		end)

		it("shows no icon when hideAllIcons is set", function()
			ns.db.global.misc.hideAllIcons = true
			local info = makeItemInfo()
			local display = render(info, 1)

			assert.is_nil(display.icon)
		end)

		it("sets topLeftText and topLeftColor for equippable non-poor items", function()
			ItemLoot.itemLootApi.GetItemQualityColor = function()
				return 0.5, 0.5, 1
			end
			local info = makeItemInfo({
				itemQuality = 3,
				itemLevel = 55,
				IsEquippableItem = function()
					return true
				end,
			})
			local display = render(info, 1)

			assert.equals("55", display.topLeftText)
			assert.same({ 0.5, 0.5, 1 }, display.topLeftColor)
		end)

		it("does not set topLeftText for non-equippable items", function()
			local info = makeItemInfo({ itemQuality = 3 })
			-- IsEquippableItem defaults to false in makeItemInfo
			local display = render(info, 1)

			assert.is_nil(display.topLeftText)
		end)

		it("applies the quest color when quest style override is enabled", function()
			ns.db.global.item.textStyleOverrides.quest.enabled = true
			ns.db.global.item.textStyleOverrides.quest.color = { 1, 0.82, 0, 1 }
			local info = makeItemInfo({
				IsQuestItem = function()
					return true
				end,
			})
			local display = render(info, 1)

			assert.same({ 1, 0.82, 0, 1 }, display.color)
		end)

		it("sets no color for non-quest items", function()
			local info = makeItemInfo()
			local display = render(info, 1)

			assert.is_nil(display.color)
		end)

		describe("text", function()
			it("is the item link", function()
				local info = makeItemInfo()

				assert.equals(info.itemLink, render(info, 1).text)
			end)

			it("keeps the row's stored link, with no quantity suffix", function()
				ns.db.global.misc.showOneQuantity = true
				local info = makeItemInfo()

				assert.equals("[Link]", render(info, 3, nil, 0, "[Link]").text)
			end)
		end)

		describe("second line of a merged row", function()
			it("prices the row's total, not the event's own quantity", function()
				ns.db.global.item.pricesForSellableItems = "VendorAH"
				local info = makeItemInfo({ sellPrice = 10000 }) -- 1g per item

				local text = render(info, 1, nil, 5).secondaryText

				assert.matches("6g", text)
				assert.is_nil(text:match("1g"))
			end)

			it("shows what an upgrade replaced", function()
				local fromLink = "|cffa335ee|Hitem:18789::::::::60:::::|h[Old]|h|r"
				known[fromLink] = makeItemInfo({ itemLink = fromLink, itemLevel = 50 })
				local info = makeItemInfo({
					GetUpgradeText = function(_, fromInfo)
						return "from " .. fromInfo.itemLevel
					end,
				})

				assert.equals("from 50", render(info, 1, fromLink).secondaryText)
			end)

			it("is empty while the client has no data for the item", function()
				local event = ItemLoot:BuildEvent(makeItemInfo(), 1)

				local display = renderer.Render(event, { total = 0, link = event.link }, frameConfig())

				assert.equals("", display.secondaryText)
				assert.is_nil(display.secondaryCoins)
			end)
		end)

		describe("amount", function()
			it("returns quantity suffix when showOneQuantity is true and quantity > 1", function()
				ns.db.global.misc.showOneQuantity = true
				local info = makeItemInfo()
				local display = render(info, 3)

				assert.equals("x3", display.amountText)
			end)

			it("returns empty string when showOneQuantity is false and quantity is 1", function()
				ns.db.global.misc.showOneQuantity = false
				local info = makeItemInfo()
				local display = render(info, 1)

				assert.equals("", display.amountText)
			end)
		end)

		describe("highlight", function()
			it("highlight is false when no conditions match", function()
				local info = makeItemInfo()
				local display = render(info, 1)

				assert.is_nil(display.highlight)
			end)

			it("highlight is true for mounts when itemHighlights.mounts is enabled", function()
				ns.db.global.item.itemHighlights.mounts = true
				local info = makeItemInfo({
					IsMount = function()
						return true
					end,
				})
				local display = render(info, 1)

				assert.is_not_nil(display.highlight)
			end)

			it("carries the glow color of the reason that matched", function()
				ns.db.global.item.itemHighlights.mounts = true
				ns.db.global.item.itemHighlights.legendary = true
				local info = makeItemInfo({
					IsMount = function()
						return true
					end,
					IsLegendary = function()
						return true
					end,
				})
				local display = render(info, 1)

				-- mounts come first, so the mount color wins over legendary
				assert.same({ 0.64, 0.21, 0.93 }, display.highlight.color)
			end)

			it("carries the style of the reason that won the highlight", function()
				ns.db.global.item.itemHighlights.mounts = true
				local info = makeItemInfo({
					IsMount = function()
						return true
					end,
				})
				assert.equal("rowTint", render(info, 1).highlight.style)
			end)

			it("carries the atlas and corner when the reason uses a corner indicator", function()
				ns.db.global.item.itemHighlights.mounts = true
				ns.db.global.item.itemHighlightStyles.mounts = "indicator"
				ns.db.global.item.itemHighlightCorners = { mounts = "BOTTOMRIGHT" }
				local info = makeItemInfo({
					IsMount = function()
						return true
					end,
				})
				local display = render(info, 1)
				assert.same(
					{ atlas = "hud-microbutton-mounts-up", corner = "BOTTOMRIGHT" },
					display.highlight.indicator
				)
			end)

			it("uses the icon the player picked for the reason", function()
				ns.db.global.item.itemHighlights.mounts = true
				ns.db.global.item.itemHighlightStyles.mounts = "indicator"
				ns.db.global.item.itemHighlightIcons = { mounts = "skull" }
				local info = makeItemInfo({
					IsMount = function()
						return true
					end,
				})
				assert.equal("dungeonskull", render(info, 1).highlight.indicator.atlas)
			end)

			it("keeps the reason's own icon when the choice is the default, unset or unknown", function()
				ns.db.global.item.itemHighlights.mounts = true
				ns.db.global.item.itemHighlightStyles.mounts = "indicator"
				local info = makeItemInfo({
					IsMount = function()
						return true
					end,
				})
				for _, choice in ipairs({ "default", "retired-icon" }) do
					ns.db.global.item.itemHighlightIcons = { mounts = choice }
					assert.equal("hud-microbutton-mounts-up", render(info, 1).highlight.indicator.atlas)
				end
				ns.db.global.item.itemHighlightIcons = nil
				assert.equal("hud-microbutton-mounts-up", render(info, 1).highlight.indicator.atlas)
			end)

			it("has no junk coin unless the frame asks for one", function()
				ns.db.global.item.junkIndicator = { enabled = false, corner = "BOTTOMRIGHT" }
				local display = render(makeItemInfo({ itemQuality = 0 }), 1)
				assert.is_nil(display.junkIndicator)
			end)

			it("gives a poor quality item a junk coin in the chosen corner when asked", function()
				ns.db.global.item.junkIndicator = { enabled = true, corner = "TOPRIGHT" }
				local display = render(makeItemInfo({ itemQuality = 0 }), 1)
				assert.same({ corner = "TOPRIGHT" }, display.junkIndicator)
			end)

			it("leaves any better quality item without a junk coin", function()
				ns.db.global.item.junkIndicator = { enabled = true, corner = "BOTTOMRIGHT" }
				local display = render(makeItemInfo({ itemQuality = 2 }), 1)
				assert.is_nil(display.junkIndicator)
			end)

			it("sends no indicator for the other styles", function()
				ns.db.global.item.itemHighlights.mounts = true
				local info = makeItemInfo({
					IsMount = function()
						return true
					end,
				})
				assert.is_nil(render(info, 1).highlight.indicator)
			end)

			it("has no style when nothing is highlighted", function()
				assert.is_nil(render(makeItemInfo(), 1).highlight)
			end)

			describe("quest items and items that start a quest", function()
				local function highlighted(overrides, settings)
					ns.db.global.item.itemHighlights.quest = settings.quest or false
					ns.db.global.item.itemHighlights.questStarter = settings.questStarter or false
					if overrides.IsQuestClassItem then
						overrides.classID = Enum.ItemClass.Questitem
					end
					local highlight = render(makeItemInfo(overrides), 1).highlight
					return highlight ~= nil, highlight and highlight.color
				end

				local function questClassItem()
					return true
				end

				it("highlights a quest item by the quest item setting", function()
					local on, color = highlighted({ IsQuestClassItem = questClassItem }, { quest = true })
					assert.is_true(on)
					assert.same({ 1, 0.82, 0 }, color)
				end)

				it("highlights an item that starts a quest by its own setting, in its own color", function()
					local on, color = highlighted({ StartsQuest = questClassItem }, { questStarter = true })
					assert.is_true(on)
					assert.same({ 1, 1, 0.35 }, color)
				end)

				it("does not highlight a quest starter when only the quest item setting is on", function()
					local on = highlighted({ StartsQuest = questClassItem }, { quest = true })
					assert.is_false(on)
				end)

				it("does not highlight a plain quest item when only the starter setting is on", function()
					local on = highlighted({ IsQuestClassItem = questClassItem }, { questStarter = true })
					assert.is_false(on)
				end)

				it("prefers the quest starter look for an item that is both", function()
					local on, color = highlighted(
						{ IsQuestClassItem = questClassItem, StartsQuest = questClassItem },
						{ quest = true, questStarter = true }
					)
					assert.is_true(on)
					assert.same({ 1, 1, 0.35 }, color)
				end)

				it("falls back to the quest item look when the starter setting is off", function()
					local on, color = highlighted(
						{ IsQuestClassItem = questClassItem, StartsQuest = questClassItem },
						{ quest = true, questStarter = false }
					)
					assert.is_true(on)
					assert.same({ 1, 0.82, 0 }, color)
				end)
			end)

			it("has no glow color when nothing is highlighted", function()
				local display = render(makeItemInfo(), 1)

				assert.is_nil(display.highlight)
			end)

			it("highlight is true for tertiary or socket items when hasTertiaryOrSocket is enabled", function()
				ns.db.global.item.itemHighlights.hasTertiaryOrSocket = true
				local info = makeItemInfo({
					itemRolls = { tertiaryStat = 1, numSockets = 0 },
				})
				local display = render(info, 1)

				assert.is_not_nil(display.highlight)
			end)

			it("highlight is false for tertiary or socket items when hasTertiaryOrSocket is off", function()
				ns.db.global.item.itemHighlights.hasTertiaryOrSocket = false
				local info = makeItemInfo({
					itemRolls = { tertiaryStat = 1, numSockets = 0 },
				})
				local display = render(info, 1)

				assert.is_nil(display.highlight)
			end)

			it("highlight is true for legendary items when itemHighlights.legendary is enabled", function()
				ns.db.global.item.itemHighlights.legendary = true
				local info = makeItemInfo({
					IsLegendary = function()
						return true
					end,
				})
				local display = render(info, 1)

				assert.is_not_nil(display.highlight)
			end)
		end)

		describe("sound", function()
			it("names the mount sound when mount sound is enabled and item is a mount", function()
				ns.db.global.item.sounds.mounts = { enabled = true, sound = "Interface/Sounds/mount.ogg" }
				local info = makeItemInfo({
					IsMount = function()
						return true
					end,
				})

				assert.equals("Interface/Sounds/mount.ogg", render(info, 1).sound)
			end)

			it("names the legendary sound when legendary sound is enabled and item is legendary", function()
				ns.db.global.item.sounds.legendary = { enabled = true, sound = "Interface/Sounds/legendary.ogg" }
				local info = makeItemInfo({
					IsLegendary = function()
						return true
					end,
				})

				assert.equals("Interface/Sounds/legendary.ogg", render(info, 1).sound)
			end)

			it("names no sound when no conditions match", function()
				local info = makeItemInfo()

				assert.is_nil(render(info, 1).sound)
			end)
		end)

		describe("ItemCount", function()
			it("returns nil when itemCountTextEnabled is false", function()
				ns.db.global.item.itemCountTextEnabled = false
				local info = makeItemInfo()
				local result = itemCount(info)

				assert.is_nil(result)
			end)

			it("returns item count and options when enabled and item is in cache", function()
				ns.db.global.item.itemCountTextEnabled = true
				ItemLoot.itemLootApi.GetItemInfo = function()
					return "Finkle's Lava Dredger"
				end
				ItemLoot.itemLootApi.GetItemCount = function()
					return 5
				end
				local info = makeItemInfo()
				local count, options = itemCount(info)

				assert.equals(5, count)
				assert.is_table(options)
			end)

			it("returns nil when GetItemInfo fails (item not in cache)", function()
				ns.db.global.item.itemCountTextEnabled = true
				ItemLoot.itemLootApi.GetItemInfo = function()
					error("item not cached")
				end
				local info = makeItemInfo()
				local result = itemCount(info)

				assert.is_nil(result)
			end)

			describe("bag and bank breakdown (showBagBankCounts)", function()
				local BAG = "|TInterface/AddOns/RPGLootFeed/Icons/BagCount:14:14|t"
				local BANK = "|TInterface/AddOns/RPGLootFeed/Icons/BankCount:14:14|t"

				--- GetItemCount(link, includeBank, includeUses, includeReagentBank, includeAccountBank)
				local function counts(bags, bank, warband)
					ItemLoot.itemLootApi.GetItemCount = function(
						_,
						includeBank,
						_,
						includeReagentBank,
						includeAccountBank
					)
						local n = bags
						if includeBank then
							n = n + bank
						end
						if includeAccountBank then
							n = n + warband
						end
						return n
					end
				end

				before_each(function()
					ns.db.global.item.itemCountTextEnabled = true
					ns.db.global.misc.showBagBankCounts = true
					ItemLoot.itemLootApi.GetItemInfo = function()
						return "Finkle's Lava Dredger"
					end
				end)

				local function count()
					return itemCount(makeItemInfo())
				end

				it("is off by default: the plain total", function()
					ns.db.global.misc.showBagBankCounts = false
					counts(12, 30, 0)
					assert.equals(42, count())
				end)

				it("shows bags and bank with icons instead of the total", function()
					counts(12, 30, 0)
					assert.equals(BAG .. " 12  " .. BANK .. " 30", count())
				end)

				it("leaves out the bank when it holds none", function()
					counts(12, 0, 0)
					assert.equals(BAG .. " 12", count())
				end)

				it("still shows the bags when they hold none", function()
					counts(0, 30, 0)
					assert.equals(BAG .. " 0  " .. BANK .. " 30", count())
				end)

				it("adds the warband bank with its atlas icon where the client has it", function()
					ItemLoot.itemLootApi.HasAtlas = function(atlas)
						return atlas == "warbands-icon"
					end
					counts(12, 30, 5)
					assert.equals(BAG .. " 12  " .. BANK .. " 30  [warbands-icon] 5", count())
				end)

				it("folds the warband bank into the bank number when the atlas is missing", function()
					counts(12, 30, 5)
					assert.equals(BAG .. " 12  " .. BANK .. " 35", count())
				end)

				it("keeps the plain rule of showing nothing for a single item", function()
					counts(1, 0, 0)
					assert.equals(1, count())
				end)

				it("sizes the icons from the frame's font size (font size + 4)", function()
					ns.DbAccessor.Styling = function()
						return { fontSize = 16 }
					end
					counts(3, 4, 0)
					assert.equals(
						"|TInterface/AddOns/RPGLootFeed/Icons/BagCount:20:20|t 3  |TInterface/AddOns/RPGLootFeed/Icons/BankCount:20:20|t 4",
						count()
					)
				end)

				it("keeps the item count color and wrap character", function()
					counts(12, 30, 0)
					local _, options = count()
					assert.is_table(options)
					assert.is_not_nil(options.color)
				end)
			end)

			it("returns nil when GetItemInfo returns nil name", function()
				ns.db.global.item.itemCountTextEnabled = true
				ItemLoot.itemLootApi.GetItemInfo = function()
					return nil
				end
				local info = makeItemInfo()
				local result = itemCount(info)

				assert.is_nil(result)
			end)
		end)

		describe("sellable item price display (secondaryText / secondaryCoins)", function()
			describe("grey equippable items", function()
				local function greyGear(overrides)
					local fields = {
						itemQuality = 0,
						sellPrice = 10000,
						itemEquipLoc = "INVTYPE_HEAD",
						IsEquippableItem = function()
							return true
						end,
						GetEquipmentTypeText = function()
							return " [Head]"
						end,
					}
					for k, v in pairs(overrides or {}) do
						fields[k] = v
					end
					return makeItemInfo(fields)
				end

				before_each(function()
					ns.db.global.item.pricesForSellableItems = "Vendor"
				end)

				it("shows the equipment type when the player can wear it and the slot is empty", function()
					local info = greyGear()
					local display = render(info, 1)

					assert.equals(" [Head]", display.secondaryText)
					assert.is_nil(display.secondaryCoins)
				end)

				it("shows the vendor value when something is already equipped in the slot", function()
					ItemLoot.itemLootApi.GetInventoryItemLink = function()
						return "|cffffffff|Hitem:1::::::::60:::::|h[Worn Hat]|h|r"
					end
					local info = greyGear()
					local display = render(info, 1)

					assert.equals(" ", display.secondaryText)
					local g = coins(display)
					assert.equals(1, g)
				end)

				it("shows the vendor value when the player cannot wear it", function()
					local info = greyGear({
						IsUnusableType = function()
							return true
						end,
					})
					local display = render(info, 1)

					assert.equals(" ", display.secondaryText)
					assert.equals(1, coins(display))
				end)

				it("keeps the equipment type for better quality gear even when the slot is full", function()
					ItemLoot.itemLootApi.GetInventoryItemLink = function()
						return "|cffffffff|Hitem:1::::::::60:::::|h[Worn Hat]|h|r"
					end
					local info = greyGear({ itemQuality = 1 })
					local display = render(info, 1)

					assert.equals(" [Head]", display.secondaryText)
					assert.is_nil(display.secondaryCoins)
				end)
			end)

			describe("plainTextPrices disabled (default)", function()
				it("Vendor mode: returns spacer text and real coin data", function()
					ns.db.global.item.pricesForSellableItems = "Vendor"
					local info = makeItemInfo({ sellPrice = 10000 })
					local display = render(info, 1)

					assert.equals(" ", display.secondaryText)
					local g, s, c = coins(display)
					assert.equals(1, g)
					assert.equals(0, s)
					assert.equals(0, c)
				end)

				it("AH mode: returns spacer text and real coin data", function()
					ns.db.global.item.pricesForSellableItems = "AH"
					ItemLoot.itemLootApi.GetAHPrice = function()
						return 250000
					end
					local info = makeItemInfo({ sellPrice = 0 })
					local display = render(info, 1)

					assert.equals(" ", display.secondaryText)
					local g, s, c = coins(display)
					assert.equals(25, g)
					assert.equals(0, s)
					assert.equals(0, c)
				end)

				it("Highest mode: returns spacer text and real coin data", function()
					ns.db.global.item.pricesForSellableItems = "Highest"
					ItemLoot.itemLootApi.GetAHPrice = function()
						return 50000
					end
					local info = makeItemInfo({ sellPrice = 10000 })
					local display = render(info, 1)

					assert.equals(" ", display.secondaryText)
					local g, s, c = coins(display)
					assert.equals(5, g)
					assert.equals(0, s)
					assert.equals(0, c)
				end)
			end)

			describe("plainTextPrices enabled", function()
				before_each(function()
					ns.db.global.item.plainTextPrices = true
				end)

				it("Vendor mode: returns plain price text and no coin data", function()
					ns.db.global.item.pricesForSellableItems = "Vendor"
					local info = makeItemInfo({ sellPrice = 10000 })
					local display = render(info, 1)

					assert.equals("[Interface/Icons/inv_misc_coin_01] 1g 0s 0c", display.secondaryText)
					assert.is_nil(display.secondaryCoins)
				end)

				it("AH mode: returns plain price text and no coin data", function()
					ns.db.global.item.pricesForSellableItems = "AH"
					ItemLoot.itemLootApi.GetAHPrice = function()
						return 250000
					end
					local info = makeItemInfo({ sellPrice = 0 })
					local display = render(info, 1)

					assert.equals("[Interface/Icons/inv_misc_coin_02] 25g 0s 0c", display.secondaryText)
					assert.is_nil(display.secondaryCoins)
				end)

				it("Highest mode: returns plain price text for the higher price and no coin data", function()
					ns.db.global.item.pricesForSellableItems = "Highest"
					ItemLoot.itemLootApi.GetAHPrice = function()
						return 50000
					end
					local info = makeItemInfo({ sellPrice = 10000 })
					local display = render(info, 1)

					assert.equals("[Interface/Icons/inv_misc_coin_02] 5g 0s 0c", display.secondaryText)
					assert.is_nil(display.secondaryCoins)
				end)
			end)

			-- The coin and plain-text paths of Highest mode
			-- branch each independently decide the tie-break ("vendor wins when
			-- vendor == auction"). They currently agree; lock that in so a future
			-- edit to one can't silently disagree with the other.
			describe("Highest mode tie-break (vendor == auction price)", function()
				it("coin-icon path (plainTextPrices off): picks vendor's icon on a tie", function()
					ns.db.global.item.plainTextPrices = false
					ns.db.global.item.pricesForSellableItems = "Highest"
					ItemLoot.itemLootApi.GetAHPrice = function()
						return 10000
					end
					local info = makeItemInfo({ sellPrice = 10000 })
					local display = render(info, 1)

					local _, _, _, icon = coins(display)
					assert.equals(ns.db.global.item.vendorIconTexture, icon)
				end)

				it("plain-text path (plainTextPrices on): resolves to a single price on a tie, not both", function()
					-- A tie formats identically regardless of which side wins, so
					-- this can't distinguish *which* side was picked the way the
					-- coin-icon test above does (that's what the tie-break formula
					-- comparison in the source establishes: both branches use
					-- `> ` not `>=`, so both fall through to vendor on equality).
					-- What this guards against is the multi-price code path
					-- accidentally being reached instead -- e.g. concatenating
					-- "1g 0s 0c    1g 0s 0c" -- since that bug would still "work"
					-- for the coin-icon path's distinct assertion above but not here.
					ns.db.global.item.plainTextPrices = true
					ns.db.global.item.pricesForSellableItems = "Highest"
					ItemLoot.itemLootApi.GetAHPrice = function()
						return 10000
					end
					local info = makeItemInfo({ sellPrice = 10000 })
					local display = render(info, 1)

					assert.equals("[Interface/Icons/inv_misc_coin_01] 1g 0s 0c", display.secondaryText)
				end)
			end)

			describe("dual-price modes are unaffected by plainTextPrices", function()
				it("VendorAH mode: plain text is identical whether the toggle is off or on", function()
					ns.db.global.item.pricesForSellableItems = "VendorAH"
					local info = makeItemInfo({ sellPrice = 10000 })

					ns.db.global.item.plainTextPrices = false
					local off = render(info, 1)
					local textOff = off.secondaryText

					ns.db.global.item.plainTextPrices = true
					local on = render(info, 1)
					local textOn = on.secondaryText

					assert.equals("1g 0s 0c", textOff)
					assert.equals(textOff, textOn)
					assert.is_nil(off.secondaryCoins)
					assert.is_nil(on.secondaryCoins)
				end)
			end)

			describe("combinedPriceIcons (issue #615)", function()
				local info

				before_each(function()
					info = makeItemInfo({ sellPrice = 10000 })
					ItemLoot.itemLootApi.GetAHPrice = function()
						return 20000
					end
				end)

				it("is off by default: combined prices carry no icons", function()
					ns.db.global.item.pricesForSellableItems = "VendorAH"
					local display = render(info, 1)
					assert.equals("1g 0s 0c    2g 0s 0c", display.secondaryText)
				end)

				it("puts the vendor icon, then the AH icon, in Vendor-then-AH mode", function()
					ns.db.global.item.pricesForSellableItems = "VendorAH"
					ns.db.global.item.combinedPriceIcons = true
					local display = render(info, 1)
					assert.equals(
						"[Interface/Icons/inv_misc_coin_01] 1g 0s 0c    [Interface/Icons/inv_misc_coin_02] 2g 0s 0c",
						display.secondaryText
					)
				end)

				it("puts the AH icon, then the vendor icon, in AH-then-Vendor mode", function()
					ns.db.global.item.pricesForSellableItems = "AHVendor"
					ns.db.global.item.combinedPriceIcons = true
					local display = render(info, 1)
					assert.equals(
						"[Interface/Icons/inv_misc_coin_02] 2g 0s 0c    [Interface/Icons/inv_misc_coin_01] 1g 0s 0c",
						display.secondaryText
					)
				end)

				it("only icons the price that exists when one source is missing", function()
					ns.db.global.item.pricesForSellableItems = "VendorAH"
					ns.db.global.item.combinedPriceIcons = true
					ItemLoot.itemLootApi.GetAHPrice = function()
						return nil
					end
					local display = render(info, 1)
					assert.equals("[Interface/Icons/inv_misc_coin_01] 1g 0s 0c", display.secondaryText)
				end)

				it("does not change single-source modes", function()
					ns.db.global.item.pricesForSellableItems = "Vendor"
					ns.db.global.item.plainTextPrices = true
					ns.db.global.item.combinedPriceIcons = true
					local display = render(info, 1)
					assert.equals("[Interface/Icons/inv_misc_coin_01] 1g 0s 0c", display.secondaryText)
				end)
			end)

			describe("plain-text price suffixes", function()
				-- Distinct, non-English stand-ins. If plainPrice() ever falls back
				-- to a hardcoded "g"/"s"/"c" literal instead of the adapter, this
				-- test's assertion on the mocked suffixes fails.
				before_each(function()
					ItemLoot.itemLootApi.GetGoldAmountSymbol = function()
						return "au"
					end
					ItemLoot.itemLootApi.GetSilverAmountSymbol = function()
						return "ag"
					end
					ItemLoot.itemLootApi.GetCopperAmountSymbol = function()
						return "cu"
					end
				end)

				it("uses the client-localized symbols in single-price plain text mode", function()
					ns.db.global.item.plainTextPrices = true
					ns.db.global.item.pricesForSellableItems = "Vendor"
					local info = makeItemInfo({ sellPrice = 10000 })

					local display = render(info, 1)

					assert.equals("[Interface/Icons/inv_misc_coin_01] 1au 0ag 0cu", display.secondaryText)
				end)

				it("uses the client-localized symbols in dual-price mode", function()
					ns.db.global.item.pricesForSellableItems = "VendorAH"
					local info = makeItemInfo({ sellPrice = 10000 })

					local display = render(info, 1)

					assert.equals("1au 0ag 0cu", display.secondaryText)
				end)
			end)
		end)
	end)
end)
