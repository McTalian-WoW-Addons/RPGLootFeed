---@diagnostic disable: undefined-field, need-check-nil
local assert = require("luassert")
local match = require("luassert.match")
local busted = require("busted")
local spy = busted.spy
local stub = busted.stub
local before_each = busted.before_each
local describe = busted.describe
local it = busted.it

local travelPointsModule = require("RPGLootFeed_spec._mocks.Internal.travelPointsModule")

describe("TravelPoints module", function()
	local _ = match._
	---@type table, RLF_TravelPoints, table
	local ns, TravelPoints, seen

	before_each(function()
		ns, TravelPoints, seen = travelPointsModule()
	end)

	describe("BuildEvent", function()
		it("builds the event for points earned", function()
			local event = TravelPoints:BuildEvent(25, 2)

			assert.equal("TravelPoints", event.type)
			assert.equal("TRAVELPOINTS", event.key)
			assert.equal(25, event.quantity)
			assert.is_true(event.isPlayer)
			assert.equal("PERKS_ACTIVITY_COMPLETED", event.source)
			assert.equal(2, event.travelPoints.activityId)
		end)

		it("has no progress before any activity has completed", function()
			local event = TravelPoints:BuildEvent(25)

			assert.is_nil(event.travelPoints.progress)
			assert.is_nil(event.travelPoints.progressMax)
		end)

		it("returns nil for a zero or missing amount", function()
			assert.is_nil(TravelPoints:BuildEvent(0))
			assert.is_nil(TravelPoints:BuildEvent(nil))
		end)
	end)

	describe("Module lifecycle", function()
		it("OnInitialize enables module when retail and any frame needs travelPoints", function()
			local enableSpy = spy.on(TravelPoints, "Enable")

			TravelPoints:OnInitialize()

			assert.spy(enableSpy).was.called(1)
		end)

		it("OnInitialize disables module when not retail", function()
			local isRetailStub = stub(ns, "IsRetail").returns(false)
			local disableSpy = spy.on(TravelPoints, "Disable")

			TravelPoints:OnInitialize()

			assert.spy(disableSpy).was.called(1)
			isRetailStub:revert()
		end)

		it("OnInitialize disables module when no frame needs travelPoints", function()
			ns.DbAccessor.IsFeatureNeededByAnyFrame = function()
				return false
			end
			local disableSpy = spy.on(TravelPoints, "Disable")

			TravelPoints:OnInitialize()

			assert.spy(disableSpy).was.called(1)
		end)

		it("OnInitialize disables module on WoW Forever", function()
			local isForeverStub = stub(ns, "IsForever").returns(true)
			local enableSpy = spy.on(TravelPoints, "Enable")
			local disableSpy = spy.on(TravelPoints, "Disable")

			TravelPoints:OnInitialize()

			assert.spy(enableSpy).was.not_called()
			assert.spy(disableSpy).was.called(1)
			isForeverStub:revert()
		end)

		it("OnEnable does nothing on WoW Forever", function()
			local isForeverStub = stub(ns, "IsForever").returns(true)
			local registerEventSpy = spy.on(TravelPoints, "RegisterEvent")

			TravelPoints:OnEnable()

			assert.spy(registerEventSpy).was.not_called()
			isForeverStub:revert()
		end)

		it("OnEnable registers PERKS_ACTIVITY_COMPLETED event when retail", function()
			local registerEventSpy = spy.on(TravelPoints, "RegisterEvent")

			TravelPoints:OnEnable()

			assert.spy(registerEventSpy).was.called_with(_, "PERKS_ACTIVITY_COMPLETED")
		end)

		it("OnEnable does nothing when not retail", function()
			local isRetailStub = stub(ns, "IsRetail").returns(false)
			local registerEventSpy = spy.on(TravelPoints, "RegisterEvent")

			TravelPoints:OnEnable()

			assert.spy(registerEventSpy).was.not_called()
			isRetailStub:revert()
		end)

		it("OnDisable unregisters PERKS_ACTIVITY_COMPLETED event when retail", function()
			local unregisterEventSpy = spy.on(TravelPoints, "UnregisterEvent")

			TravelPoints:OnDisable()

			assert.spy(unregisterEventSpy).was.called_with(_, "PERKS_ACTIVITY_COMPLETED")
		end)

		it("OnDisable does nothing when not retail", function()
			local isRetailStub = stub(ns, "IsRetail").returns(false)
			local unregisterEventSpy = spy.on(TravelPoints, "UnregisterEvent")

			TravelPoints:OnDisable()

			assert.spy(unregisterEventSpy).was.not_called()
			isRetailStub:revert()
		end)
	end)

	describe("PERKS_ACTIVITY_COMPLETED", function()
		it("publishes the points with the progress toward the goal", function()
			TravelPoints:PERKS_ACTIVITY_COMPLETED("PERKS_ACTIVITY_COMPLETED", 2)

			assert.equal(1, #seen.published)
			-- 10 for the completed activity and 20 for this one, of the highest threshold.
			assert.same({ activityId = 2, progress = 30, progressMax = 150 }, seen.published[1].travelPoints)
			assert.equal(20, seen.published[1].quantity)
		end)

		it("only counts the activity just completed once", function()
			TravelPoints.travelPointsApi.GetPerksActivitiesInfo = function()
				return {
					activities = {
						{ ID = 1, completed = true, thresholdContributionAmount = 10 },
						{ ID = 2, completed = false, thresholdContributionAmount = 20 },
						{ ID = 3, completed = false, thresholdContributionAmount = 15 },
					},
					thresholds = { { requiredContributionAmount = 100 } },
				}
			end

			TravelPoints:PERKS_ACTIVITY_COMPLETED("PERKS_ACTIVITY_COMPLETED", 2)

			assert.equal(30, seen.published[1].travelPoints.progress)
			assert.equal(100, seen.published[1].travelPoints.progressMax)
		end)

		it("logs a warning and publishes nothing when the activity info is missing", function()
			TravelPoints.travelPointsApi.GetPerksActivityInfo = function()
				return nil
			end

			TravelPoints:PERKS_ACTIVITY_COMPLETED("PERKS_ACTIVITY_COMPLETED", 2)

			assert.same({}, seen.published)
			assert.spy(ns.LogWarn).was.called()
		end)

		it("logs a warning and publishes nothing when the amount is not positive", function()
			TravelPoints.travelPointsApi.GetPerksActivityInfo = function()
				return { thresholdContributionAmount = 0 }
			end

			TravelPoints:PERKS_ACTIVITY_COMPLETED("PERKS_ACTIVITY_COMPLETED", 2)

			assert.same({}, seen.published)
			assert.spy(ns.LogWarn).was.called()
		end)

		it("warns about missing journey info but still publishes the points", function()
			TravelPoints.travelPointsApi.GetPerksActivitiesInfo = function()
				return nil
			end

			TravelPoints:PERKS_ACTIVITY_COMPLETED("PERKS_ACTIVITY_COMPLETED", 2)

			assert.spy(ns.LogWarn).was.called()
			assert.equal(1, #seen.published)
			assert.is_nil(seen.published[1].travelPoints.progress)
		end)
	end)

	it("publishes events to subscribers", function()
		assert.is_true(ns.FeatureRegistry.features.travelPoints.publishesEvents)
	end)
end)
