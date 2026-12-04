local nsMocks = require("RPGLootFeed_spec._mocks.Internal.addonNamespace")
local assert = require("luassert")
local busted = require("busted")
local before_each = busted.before_each
local describe = busted.describe
local it = busted.it
local spy = busted.spy

describe("DiscoveryText module", function()
	local ns, override, calls, supported

	before_each(function()
		ns = nsMocks:unitLoadedAfter(nsMocks.LoadSections.All)
		ns.IsBisected = function()
			return false
		end
		ns.db.global.blizzOverrides.hideBlizzDiscoveryText = false
		calls, supported = {}, true
		ns.WoWAPI = ns.WoWAPI or {}
		ns.WoWAPI.UIErrors = {
			CanHideMessageType = function()
				return supported
			end,
			FindMessageTypes = function(wanted)
				assert.equal(true, wanted.ERR_ZONE_EXPLORED ~= nil)
				return { 412 }
			end,
			SetMessageTypeEnabled = function(messageType, enabled)
				calls[messageType] = enabled
			end,
		}
		ns.Discoveries = { MessageNames = { ERR_ZONE_EXPLORED = true } }
		assert(loadfile("RPGLootFeed/BlizzOverrides/InfoMessageHider.lua"))("TestAddon", ns)
		override = assert(loadfile("RPGLootFeed/BlizzOverrides/DiscoveryText.lua"))("TestAddon", ns)
		override.UnregisterEvent = spy.new(function() end)
	end)

	it("registers for login so the setting is applied once the frame exists", function()
		spy.on(override, "RegisterEvent")
		override:OnInitialize()
		assert.spy(override.RegisterEvent).was.called_with(override, "PLAYER_ENTERING_WORLD", "ApplySetting")
	end)

	it("makes no call into Blizzard's frame for a player who never turned the option on", function()
		override:ApplySetting()
		assert.same({}, calls)
	end)

	it("hides each discovery type while the option is on", function()
		ns.db.global.blizzOverrides.hideBlizzDiscoveryText = true
		override:ApplySetting()
		assert.same({ [412] = false }, calls)
	end)

	it("puts the types back when the option is turned off again", function()
		ns.db.global.blizzOverrides.hideBlizzDiscoveryText = true
		override:ApplySetting()
		ns.db.global.blizzOverrides.hideBlizzDiscoveryText = false
		override:ApplySetting()
		assert.same({ [412] = true }, calls)
	end)

	it("does nothing on a client that cannot hide a message type", function()
		supported = false
		ns.db.global.blizzOverrides.hideBlizzDiscoveryText = true
		override:ApplySetting()
		assert.same({}, calls)
		assert.is_false(override:IsSupported())
	end)

	it("does nothing under the overrides bisect switch", function()
		ns.IsBisected = function()
			return true
		end
		ns.db.global.blizzOverrides.hideBlizzDiscoveryText = true
		override:ApplySetting()
		assert.same({}, calls)
	end)

	it("stops listening for login once applied", function()
		override:ApplySetting()
		assert.spy(override.UnregisterEvent).was.called_with(override, "PLAYER_ENTERING_WORLD")
	end)
end)
