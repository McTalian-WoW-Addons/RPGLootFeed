local nsMocks = require("RPGLootFeed_spec._mocks.Internal.addonNamespace")
local assert = require("luassert")
local busted = require("busted")
local before_each = busted.before_each
local describe = busted.describe
local it = busted.it

describe("ConfigCommon.CreateKeepUntilDismissedToggle (issue #400)", function()
	local ns, cfg, rightClick, toggle

	before_each(function()
		ns = nsMocks:unitLoadedAfter(nsMocks.LoadSections.ConfigFeaturePartyLoot)
		assert(loadfile("RPGLootFeed/config/common/common.lua"))("TestAddon", ns)
		cfg = { enabled = true, keepUntilDismissed = false }
		rightClick = true
		ns.db = { global = { frames = { [1] = { features = { currency = cfg } } } } }
		ns.DbAccessor = ns.DbAccessor or {}
		ns.DbAccessor.InteractionAllowed = function(_, frameId, key)
			assert.equal(1, frameId)
			assert.equal("rightClickDismiss", key)
			return rightClick
		end
		ns.L["KeepUntilDismissedDesc"] = "normal"
		ns.L["KeepUntilDismissedNeedsRightClick"] = "needs right click"
		toggle = ns.ConfigCommon.CreateKeepUntilDismissedToggle({ frameId = 1, featureKey = "currency", order = 3.5 })
	end)

	it("is a toggle at the order it is given", function()
		assert.equal("toggle", toggle.type)
		assert.equal(3.5, toggle.order)
	end)

	it("reads and writes the feature's setting", function()
		assert.is_false(toggle.get())
		toggle.set(nil, true)
		assert.is_true(cfg.keepUntilDismissed)
		assert.is_true(toggle.get())
	end)

	it("is available when the feature is on and right-click dismissal is on", function()
		assert.is_false(toggle.disabled())
	end)

	it("is greyed out when the feature is off", function()
		cfg.enabled = false
		assert.is_true(toggle.disabled())
	end)

	it("is greyed out when right-click dismissal is off, and says why", function()
		rightClick = false
		assert.is_true(toggle.disabled())
		assert.equal("needs right click", toggle.desc())
	end)

	it("describes itself normally when right-click dismissal is on", function()
		assert.equal("normal", toggle.desc())
	end)
end)
