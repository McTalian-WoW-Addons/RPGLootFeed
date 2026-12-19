local assert = require("luassert")
local busted = require("busted")
local after_each = busted.after_each
local before_each = busted.before_each
local describe = busted.describe
local it = busted.it

--- The parts of LibGameTest's step context the steps use, with the library's undo rules.
local function newContext()
	local t = { checks = {}, skips = {}, doneCount = 0, restores = {} }
	function t:check(actual, expected, name)
		self.checks[name] = actual == expected
	end
	function t:isTrue(value, name)
		self:check(value and true or false, true, name)
	end
	function t:skip(name, reason)
		self.skips[name] = reason
	end
	function t:note() end
	function t:done()
		self.doneCount = self.doneCount + 1
		self:restore()
	end
	function t:restore()
		for i = #self.restores, 1, -1 do
			self.restores[i]()
		end
		self.restores = {}
	end
	t.undo = {
		set = function(_, target, key, value)
			local previous = rawget(target, key)
			target[key] = value
			table.insert(t.restores, function()
				target[key] = previous
			end)
		end,
	}
	return t
end

describe("VerifyAll", function()
	local TestMode, ns, verify, steps, runs, notes, timers, oldTimer, oldBuildInfo, features, modules, rows

	--- Run the queued timers, including the ones they queue.
	local function flushTimers()
		while #timers > 0 do
			table.remove(timers, 1)()
		end
	end

	before_each(function()
		steps, runs, notes, timers, rows, modules = {}, {}, {}, {}, {}, {}
		oldTimer, oldBuildInfo = _G.C_Timer, _G.GetBuildInfo
		_G.C_Timer = {
			After = function(_, fn)
				table.insert(timers, fn)
			end,
		}
		_G.GetBuildInfo = function()
			return "1.15.9", "1", "date", 11509
		end

		verify = {
			steps = steps,
			started = true,
			store = {
				Note = function(_, _, text)
					table.insert(notes, text)
				end,
			},
		}
		function verify:Step(step)
			table.insert(steps, step)
		end
		function verify:Run(words)
			table.insert(runs, words)
			self.selection = { words = words, notRun = {} }
			return self.started
		end

		TestMode = {
			integrationTestReady = true,
			NewVerify = function()
				return verify
			end,
		}
		features = { money = { enabled = true }, partyLoot = { minQuality = 1 } }
		ns = {
			Frames = { MAIN = 1 },
			SupportModule = { TestMode = "TestMode" },
			FeatureModule = { Money = "Money", PartyLoot = "PartyLoot" },
			IconSkin = { SQUARE = "square", ELLESMERE = "ellesmere" },
			IconSkinResolver = {
				Resolve = function()
					return "none"
				end,
			},
			RLF = {
				GetModule = function(_, name)
					return name == "TestMode" and TestMode or modules[name]
				end,
			},
			db = { global = { frames = { { features = features } } } },
			LootDisplay = {
				HideLoot = function() end,
				GetFrame = function()
					return {
						GetRow = function(_, key)
							return rows[key]
						end,
						PassesPerFrameFilters = function(_, element)
							return element.filterItemQuality >= features.partyLoot.minQuality
						end,
					}
				end,
			},
			WoWAPI = {
				Summaries = {
					IsVendorAvailable = function()
						return false
					end,
				},
			},
			Print = function() end,
			IsForever = function()
				return false
			end,
		}
		assert(loadfile("RPGLootFeed/GameTesting/VerifyAll.lua"))("TestAddon", ns)
	end)

	after_each(function()
		_G.C_Timer, _G.GetBuildInfo = oldTimer, oldBuildInfo
	end)

	local function stepNamed(name)
		for _, step in ipairs(steps) do
			if step.name == name then
				return step
			end
		end
		error("no step " .. name)
	end

	describe("registration", function()
		it("registers every step once, core first", function()
			local seen = {}
			for _, step in ipairs(steps) do
				assert.is_nil(seen[step.name])
				seen[step.name] = true
				assert.is_true(#step.tags > 0)
			end
			assert.are.equal(45, #steps)
			assert.are.equal("Integration test", steps[1].name)
			assert.are.same({ "core" }, steps[1].tags)
		end)

		it("makes every step wait for done() except the two that finish at once", function()
			local sync = {}
			for _, step in ipairs(steps) do
				if not step.async then
					table.insert(sync, step.name)
				end
			end
			assert.are.same({ "Party Loot minimum quality", "Money sound controls" }, sync)
		end)
	end)

	describe("VerifyAll words", function()
		it("passes no words through, so the default tags apply", function()
			TestMode:VerifyAll("")
			assert.are.same({ {} }, runs)
		end)

		it("runs core beside named tags but records only what was typed", function()
			TestMode:VerifyAll(" Icons noreload")
			assert.are.same({ "icons", "noreload", "core" }, runs[1])
			assert.are.same({ "icons", "noreload" }, verify.selection.words)
		end)

		it("adds nothing to all", function()
			TestMode:VerifyAll("all noreload")
			assert.are.same({ "all", "noreload" }, runs[1])
		end)

		it("lists before the loot display is ready", function()
			TestMode.integrationTestReady = false
			TestMode:VerifyAll("list")
			assert.are.same({ { "list" } }, runs)
			assert.are.same({}, notes)
		end)

		it("does not start before the loot display is ready", function()
			TestMode.integrationTestReady = false
			TestMode:VerifyAll("all")
			assert.are.same({}, runs)
			assert.are.equal(1, #notes)
		end)

		it("notes the client only when a run started", function()
			verify.started = false
			TestMode:VerifyAll("bogus")
			assert.are.same({}, notes)

			verify.started = true
			TestMode:VerifyAll("all")
			assert.are.equal(1, #notes)
		end)
	end)

	describe("steps", function()
		it("skips an icon skin this client cannot show", function()
			local t = newContext()
			stepNamed("Icon skin EllesmereUI").run(t)
			assert.is_not_nil(t.skips["Icon skin ellesmere"])
			assert.are.equal(1, t.doneCount)
		end)

		it("skips Money events when Money is off", function()
			modules.Money = {
				IsEnabled = function()
					return false
				end,
			}
			local t = newContext()
			stepNamed("Money events").run(t)
			assert.is_not_nil(t.skips["Money events"])
			assert.are.equal(1, t.doneCount)
		end)

		--- Settings and a LootDisplay for the steps that add a temporary frame. `destroyed` lists
		--- the frames removed.
		local function twoFrameStage()
			local frames = ns.db.global.frames
			features.money.enabled = true
			frames[1].styling = {}
			frames[1].positioning = {}
			ns.db.global.misc = {}
			local destroyed = {}
			ns.LootDisplay.DestroyFrame = function(_, id)
				table.insert(destroyed, id)
				frames[id] = nil
			end
			ns.LootDisplay.InitFrame = function() end
			ns.LootDisplay.ShowSampleRows = function() end
			ns.LootDisplay.HideSampleRows = function() end
			return frames, destroyed
		end

		local function enabledModule()
			return {
				IsEnabled = function()
					return true
				end,
			}
		end

		it("removes only marked leftover frames, and its own frame when the step ends", function()
			modules.Money = enabledModule()
			local frames, destroyed = twoFrameStage()
			frames[2] = { name = "RLF Verify", features = {} }
			frames[9000] = { rlfVerifyTemporary = true, features = {} }

			local t = newContext()
			stepNamed("Money preview").run(t)
			assert.are.same({ 9000 }, destroyed)
			assert.is_true(frames[9000].rlfVerifyTemporary)
			flushTimers()
			assert.are.same({ 9000, 9000 }, destroyed)
			assert.is_nil(frames[9000])
			assert.is_not_nil(frames[2])
			assert.are.equal(1, t.doneCount)
		end)

		it("sounds the lower frame's override once and mutes for no hidden frame", function()
			local frames = twoFrameStage()
			features.money.moneyLootSound = "player's"
			ns.SoundService = {}
			local money = enabledModule()
			money.moneyApi = {
				GetMoney = function()
					return 0
				end,
			}
			money.PLAYER_MONEY = function()
				ns.SoundService:PlaySound(features.money.moneyLootSound)
			end
			money.LOOT_OPENED = function()
				for _, frame in pairs(frames) do
					local config = frame.features.money
					if config.enabled and config.overrideMoneyLootSound then
						ns.SoundService:BeginMoneyLootMute()
						return
					end
				end
			end
			modules.Money = money

			local t = newContext()
			stepNamed("Money sound with two overrides").run(t)
			flushTimers()
			assert.is_true(t.checks["Money sounds: one request with two overriding frames"])
			assert.is_true(t.checks["Money sounds: it is the lower-numbered frame's sound"])
			assert.is_true(t.checks["Money sounds: no mute when no frame showing Money has the override"])
			assert.are.equal("player's", features.money.moneyLootSound)
			assert.is_nil(features.money.overrideMoneyLootSound)
			assert.is_nil(frames[9000])
		end)

		it("previews two modules on both frames and Money on the main frame only", function()
			ns.FeatureModule.ItemLoot, ns.FeatureModule.Experience = "ItemLoot", "Experience"
			modules.Money, modules.ItemLoot, modules.Experience = enabledModule(), enabledModule(), enabledModule()
			local frames = twoFrameStage()
			features.itemLoot, features.experience = { enabled = false }, { enabled = true }
			local amounts = { sample_item_loot = 2, sample_xp = 1500, sample_money_loot = 12345 }
			local featureOf = { sample_item_loot = "itemLoot", sample_xp = "experience", sample_money_loot = "money" }
			local shown = {}
			ns.LootDisplay.ShowSampleRows = function()
				for id, frame in pairs(frames) do
					shown[id] = {}
					for key, feature in pairs(featureOf) do
						if frame.features[feature].enabled then
							shown[id][key] = { amount = amounts[key] }
						end
					end
				end
			end
			ns.LootDisplay.GetFrame = function(_, id)
				return {
					GetRow = function(_, key)
						return shown[id][key]
					end,
				}
			end

			local t = newContext()
			stepNamed("Preview rows stay on their own frame").run(t)
			flushTimers()
			local count = 0
			for name, passed in pairs(t.checks) do
				assert.is_true(passed, name)
				count = count + 1
			end
			assert.are.equal(6, count)
			assert.is_false(features.itemLoot.enabled)
			assert.is_nil(frames[9000])
		end)

		it("skips preview routing without a second module to compare", function()
			ns.FeatureModule.ItemLoot, ns.FeatureModule.Experience = "ItemLoot", "Experience"
			ns.FeatureModule.Currency = "Currency"
			modules.Money, modules.ItemLoot = enabledModule(), enabledModule()
			local t = newContext()
			stepNamed("Preview rows stay on their own frame").run(t)
			assert.is_not_nil(t.skips["Preview routing"])
			assert.are.equal(1, t.doneCount)
		end)

		it("changes Party Loot settings only through the step's undo", function()
			local t = newContext()
			stepNamed("Party Loot minimum quality").run(t)
			assert.is_true(t.checks["Party Loot filter: below the minimum is hidden"])
			assert.are.equal(3, features.partyLoot.minQuality)
			t:restore()
			assert.are.equal(1, features.partyLoot.minQuality)
		end)

		--- Money on, with a stand-in frame: spending merges into a row unless only income is on.
		--- `failFor` is a row key whose publish raises.
		local function runMoneyEvents(failFor)
			modules.Money = {
				IsEnabled = function()
					return true
				end,
				BuildEvent = function(_, copper)
					return { copper = copper }
				end,
			}
			ns.PublicStream = {
				Publish = function(_, event)
					if failFor and event.key == failFor.key and (event.copper < 0) == failFor.spend then
						error("publish failed")
					end
					local row = rows[event.key] or { amount = 0 }
					rows[event.key] = row
					if event.copper > 0 or not features.money.onlyIncome then
						row.amount = row.amount + event.copper
					end
					return true
				end,
			}
			local t = newContext()
			stepNamed("Money events").run(t)
			flushTimers()
			return t
		end

		local SPENDING = "Money events: spending merges into the row without only income"

		it("checks only income, then spending, and ends once with settings restored", function()
			local t = runMoneyEvents()
			assert.is_true(t.checks["Money events: only income keeps spending off the frame"])
			assert.is_true(t.checks[SPENDING])
			assert.are.equal(1, t.doneCount)
			assert.is_nil(features.money.onlyIncome)
		end)

		it("still checks spending when the only income setup errors", function()
			local t = runMoneyEvents({ key = "VERIFY_MONEY_INCOME", spend = false })
			assert.is_true(t.checks[SPENDING])
			assert.are.equal(1, t.doneCount)
			assert.is_nil(features.money.onlyIncome)
		end)

		it("still checks spending when an only income look errors", function()
			local t = runMoneyEvents({ key = "VERIFY_MONEY_INCOME", spend = true })
			assert.is_true(t.checks[SPENDING])
			assert.are.equal(1, t.doneCount)
		end)
	end)
end)
