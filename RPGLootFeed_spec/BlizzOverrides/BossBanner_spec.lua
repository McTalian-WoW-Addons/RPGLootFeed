local nsMocks = require("RPGLootFeed_spec._mocks.Internal.addonNamespace")
local assert = require("luassert")
local match = require("luassert.match")
local busted = require("busted")
local before_each = busted.before_each
local after_each = busted.after_each
local describe = busted.describe
local it = busted.it
local mock = busted.mock
local spy = busted.spy
local stub = busted.stub

describe("BossBanner module", function()
	local ns, BossBannerOverride
	before_each(function()
		ns = nsMocks:unitLoadedAfter(nsMocks.LoadSections.All)

		BossBannerOverride = assert(loadfile("RPGLootFeed/BlizzOverrides/BossBanner.lua"))("TestAddon", ns)
	end)

	describe("OnInitialize", function()
		it("registers PLAYER_ENTERING_WORLD event", function()
			spy.on(BossBannerOverride, "RegisterEvent")
			BossBannerOverride:OnInitialize()
			assert
				.spy(BossBannerOverride.RegisterEvent).was
				.called_with(BossBannerOverride, "PLAYER_ENTERING_WORLD", "ApplyHookSetting")
		end)
	end)

	describe("ApplyHookSetting", function()
		local banner, realBanner
		before_each(function()
			realBanner = _G.BossBanner
			banner = { UnregisterEvent = spy.new(function() end), RegisterEvent = spy.new(function() end) }
			_G.BossBanner = banner
			BossBannerOverride.RawHookScript = spy.new(function() end)
			BossBannerOverride.Unhook = spy.new(function() end)
			BossBannerOverride.UnregisterEvent = spy.new(function() end)
			BossBannerOverride.removedEvents = nil
		end)

		after_each(function()
			_G.BossBanner = realBanner
		end)

		it("touches nothing for a player who never changed the option", function()
			ns.db.global.blizzOverrides.bossBannerConfig = ns.DisableBossBanner.ENABLED
			BossBannerOverride:ApplyHookSetting()
			assert.spy(banner.UnregisterEvent).was.not_called()
			assert.spy(BossBannerOverride.RawHookScript).was.not_called()
		end)

		it("stops the banner listening for everything when it is fully disabled, with no script replaced", function()
			ns.db.global.blizzOverrides.bossBannerConfig = ns.DisableBossBanner.FULLY_DISABLE
			BossBannerOverride:ApplyHookSetting()
			assert.spy(banner.UnregisterEvent).was.called_with(banner, "BOSS_KILL")
			assert.spy(banner.UnregisterEvent).was.called_with(banner, "ENCOUNTER_LOOT_RECEIVED")
			assert.spy(BossBannerOverride.RawHookScript).was.not_called()
		end)

		it("stops only the loot event when loot is disabled", function()
			ns.db.global.blizzOverrides.bossBannerConfig = ns.DisableBossBanner.DISABLE_LOOT
			BossBannerOverride:ApplyHookSetting()
			assert.spy(banner.UnregisterEvent).was.called(1)
			assert.spy(banner.UnregisterEvent).was.called_with(banner, "ENCOUNTER_LOOT_RECEIVED")
			assert.spy(BossBannerOverride.RawHookScript).was.not_called()
		end)

		for _, mode in ipairs({ "DISABLE_MY_LOOT", "DISABLE_GROUP_LOOT" }) do
			it("replaces the OnEvent script only for the per-player filter " .. mode, function()
				ns.db.global.blizzOverrides.bossBannerConfig = ns.DisableBossBanner[mode]
				BossBannerOverride:ApplyHookSetting()
				assert.spy(BossBannerOverride.RawHookScript).was.called(1)
				assert.spy(banner.UnregisterEvent).was.not_called()
			end)
		end

		it("puts back only the events it removed when the option is cleared", function()
			ns.db.global.blizzOverrides.bossBannerConfig = ns.DisableBossBanner.DISABLE_LOOT
			BossBannerOverride:ApplyHookSetting()
			ns.db.global.blizzOverrides.bossBannerConfig = ns.DisableBossBanner.ENABLED
			BossBannerOverride:ApplyHookSetting()
			assert.spy(banner.RegisterEvent).was.called(1)
			assert.spy(banner.RegisterEvent).was.called_with(banner, "ENCOUNTER_LOOT_RECEIVED")
		end)

		it("removes the script replacement when the filter is switched off", function()
			ns.db.global.blizzOverrides.bossBannerConfig = ns.DisableBossBanner.ENABLED
			BossBannerOverride.IsHooked = function()
				return true
			end
			BossBannerOverride:ApplyHookSetting()
			assert.spy(BossBannerOverride.Unhook).was.called_with(BossBannerOverride, banner, "OnEvent")
		end)

		it("does nothing under the overrides bisect switch", function()
			ns.IsBisected = function()
				return true
			end
			ns.db.global.blizzOverrides.bossBannerConfig = ns.DisableBossBanner.FULLY_DISABLE
			BossBannerOverride:ApplyHookSetting()
			assert.spy(banner.UnregisterEvent).was.not_called()
		end)
	end)

	it("hooks BossBanner OnEvent when available", function()
		spy.on(BossBannerOverride, "RawHookScript")
		BossBannerOverride:BossBannerHook()
		assert
			.spy(BossBannerOverride.RawHookScript).was
			.called_with(BossBannerOverride, BossBanner, "OnEvent", "InterceptBossBannerAlert")
	end)

	it("does not hook BossBanner OnEvent if already hooked", function()
		spy.on(BossBannerOverride, "IsHooked")
		spy.on(BossBannerOverride, "RawHookScript")
		BossBannerOverride.IsHooked = function()
			return true
		end
		BossBannerOverride:BossBannerHook()
		assert.spy(BossBannerOverride.RawHookScript).was.not_called()
	end)

	describe("InterceptBossBannerAlert", function()
		local spyOnEvent
		before_each(function()
			BossBannerOverride.hooks = { [BossBanner] = { OnEvent = function() end } }
			spyOnEvent = spy.on(BossBannerOverride.hooks[BossBanner], "OnEvent")
		end)

		it("completely skips BossBanner alert if fully disabled", function()
			local event = "ANYTHING"
			ns.db.global.blizzOverrides.bossBannerConfig = ns.DisableBossBanner.FULLY_DISABLE
			BossBannerOverride:InterceptBossBannerAlert(nil, event, nil, nil, nil, nil, nil, nil)
			assert.spy(spyOnEvent).was.not_called()
		end)

		it("does not show any loot if loot is disabled", function()
			local event = "ENCOUNTER_LOOT_RECEIVED"
			local myName = "MyPlayer"
			local playerName = "TestPlayer"
			ns.db.global.blizzOverrides.bossBannerConfig = ns.DisableBossBanner.DISABLE_LOOT
			BossBannerOverride:InterceptBossBannerAlert(nil, event, nil, nil, nil, nil, playerName, nil)
			BossBannerOverride:InterceptBossBannerAlert(nil, event, nil, nil, nil, nil, myName, nil)
			assert.spy(spyOnEvent).was.not_called()
		end)

		it("does not show my loot if my loot is disabled", function()
			local event = "ENCOUNTER_LOOT_RECEIVED"
			local myName = "MyPlayer"
			_G.GetNameAndServerNameFromGUID = function(s)
				return myName, nil
			end

			ns.db.global.blizzOverrides.bossBannerConfig = ns.DisableBossBanner.DISABLE_MY_LOOT
			BossBannerOverride:InterceptBossBannerAlert(nil, event, nil, nil, nil, nil, myName, nil)
			assert.spy(spyOnEvent).was.not_called()
		end)

		it("does not show group loot if group loot is disabled", function()
			local event = "ENCOUNTER_LOOT_RECEIVED"
			local playerName = "TestPlayer"
			local myName = "MyPlayer"
			_G.GetNameAndServerNameFromGUID = function()
				return myName, nil
			end

			ns.db.global.blizzOverrides.bossBannerConfig = ns.DisableBossBanner.DISABLE_GROUP_LOOT
			BossBannerOverride:InterceptBossBannerAlert(nil, event, nil, nil, nil, nil, playerName, nil)
			assert.spy(spyOnEvent).was.not_called()
			BossBannerOverride:InterceptBossBannerAlert(nil, event, nil, nil, nil, nil, myName, nil)
			assert.spy(spyOnEvent).was.called(1)
		end)
	end)
end)
