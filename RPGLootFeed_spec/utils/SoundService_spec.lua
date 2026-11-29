local nsMocks = require("RPGLootFeed_spec._mocks.Internal.addonNamespace")
local assert = require("luassert")
local busted = require("busted")
local before_each = busted.before_each
local describe = busted.describe
local it = busted.it

describe("SoundService money loot sounds", function()
	local ns, muted, unmuted
	local originalMute, originalUnmute

	before_each(function()
		originalMute, originalUnmute = _G.MuteSoundFile, _G.UnmuteSoundFile
		muted, unmuted = {}, {}
		_G.MuteSoundFile = function(id)
			table.insert(muted, id)
		end
		_G.UnmuteSoundFile = function(id)
			table.insert(unmuted, id)
		end
		ns = nsMocks:unitLoadedAfter(nsMocks.LoadSections.All)
		assert(loadfile("RPGLootFeed/utils/SoundService.lua"))("TestAddon", ns)
	end)

	it("knows both game coin sounds: the small one and the large one for bigger amounts", function()
		assert.equal(567428, ns.GameSounds.LOOT_SMALL_COIN)
		assert.equal(567413, ns.GameSounds.LOOT_LARGE_COIN)
		assert.same({ 567428, 567413 }, ns.MoneyLootGameSounds)
	end)

	it("mutes every money pickup sound, not only the small coin", function()
		ns.SoundService:SetMoneyLootGameSoundsMuted(true)
		assert.same({ 567428, 567413 }, muted)
		assert.same({}, unmuted)
	end)

	it("unmutes every money pickup sound", function()
		ns.SoundService:SetMoneyLootGameSoundsMuted(false)
		assert.same({ 567428, 567413 }, unmuted)
		assert.same({}, muted)
	end)

	describe("muting only while looting", function()
		local timers, originalTimer

		before_each(function()
			originalTimer = _G.C_Timer
			timers = {}
			_G.C_Timer = {
				After = function(seconds, fn)
					table.insert(timers, { seconds = seconds, fn = fn })
				end,
			}
			-- Start every test from a released state, the way login does.
			ns.SoundService:ReleaseMoneyLootMute()
			muted, unmuted = {}, {}
		end)

		after_each(function()
			_G.C_Timer = originalTimer
		end)

		local function fireTimers()
			local pending = timers
			timers = {}
			for _, timer in ipairs(pending) do
				timer.fn()
			end
		end

		it("mutes when a loot window begins and not again while it stays open", function()
			ns.SoundService:BeginMoneyLootMute()
			ns.SoundService:BeginMoneyLootMute()
			assert.same({ 567428, 567413 }, muted)
		end)

		it("keeps the sounds muted for a short tail after the window closes, then releases them", function()
			ns.SoundService:BeginMoneyLootMute()
			ns.SoundService:EndMoneyLootMute()
			assert.equal(1, #timers)
			assert.equal(ns.MONEY_LOOT_MUTE_TAIL_SECONDS, timers[1].seconds)
			assert.same({}, unmuted)

			fireTimers()
			assert.same({ 567428, 567413 }, unmuted)
		end)

		it("does not release if another loot window opened during the tail", function()
			ns.SoundService:BeginMoneyLootMute()
			ns.SoundService:EndMoneyLootMute()
			ns.SoundService:BeginMoneyLootMute() -- looting the next corpse
			fireTimers()
			assert.same({}, unmuted)
		end)

		it("releases after the last of several quick loots", function()
			ns.SoundService:BeginMoneyLootMute()
			ns.SoundService:EndMoneyLootMute()
			ns.SoundService:BeginMoneyLootMute()
			ns.SoundService:EndMoneyLootMute()
			fireTimers()
			assert.same({ 567428, 567413 }, unmuted)
		end)

		it("ignores a close with no open loot window", function()
			ns.SoundService:EndMoneyLootMute()
			assert.equal(0, #timers)
		end)

		it("unmutes at once on release, and forgets a pending tail", function()
			ns.SoundService:BeginMoneyLootMute()
			ns.SoundService:EndMoneyLootMute()
			ns.SoundService:ReleaseMoneyLootMute()
			assert.same({ 567428, 567413 }, unmuted)
			unmuted = {}
			fireTimers()
			assert.same({}, unmuted)
		end)

		it("unmutes on release even when it never muted, to clear a mute from an earlier version", function()
			ns.SoundService:ReleaseMoneyLootMute()
			assert.same({ 567428, 567413 }, unmuted)
		end)
	end)
end)
