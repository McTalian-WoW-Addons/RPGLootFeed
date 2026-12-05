local nsMocks = require("RPGLootFeed_spec._mocks.Internal.addonNamespace")
local assert = require("luassert")
local busted = require("busted")
local before_each = busted.before_each
local describe = busted.describe
local it = busted.it
local spy = busted.spy

describe("LootDisplay module", function()
	local LootDisplayModule, ns

	local function makeFrameWithRow()
		local row = {
			UpdateQuantity = spy.new(function() end),
			BootstrapFromElement = spy.new(function() end),
		}
		local frame = {
			Load = spy.new(function(self, id)
				self.frameType = id
			end),
			GetRow = spy.new(function()
				return row
			end),
			LeaseRow = spy.new(function()
				return nil
			end),
			UpdateQueueLabel = spy.new(function() end),
			-- Broker method: checks this frame's per-feature config
			IsFeatureEnabled = function(self, element)
				return LootDisplayFrameMixin.IsFeatureEnabled(self, element)
			end,
			-- Per-frame filter check (quality tiers, deny lists)
			PassesPerFrameFilters = function(self, element)
				return LootDisplayFrameMixin.PassesPerFrameFilters(self, element)
			end,
		}
		return frame, row
	end

	before_each(function()
		-- Define the global G_RLF
		ns = nsMocks:unitLoadedAfter(nsMocks.LoadSections.All)

		-- Load the LootDisplayFrame mixin so IsFeatureEnabled is available
		assert(loadfile("RPGLootFeed/LootDisplay/LootDisplayFrame/LootDisplayFrame.lua"))("TestAddon", ns)

		local mockQueue = {
			enqueue = spy.new(function() end),
			dequeue = spy.new(function() end),
			peek = spy.new(function() end),
			isEmpty = spy.new(function()
				return true
			end),
			size = spy.new(function()
				return 0
			end),
		}
		nsMocks.Queue.new.returns(mockQueue)

		-- Load the list module before each test
		LootDisplayModule = assert(loadfile("RPGLootFeed/LootDisplay/LootDisplay.lua"))("TestAddon", ns)
	end)

	it("creates the module", function()
		assert.is_not_nil(LootDisplayModule)
	end)

	describe("pixel metrics after the UI scale settles", function()
		local frame

		before_each(function()
			frame = makeFrameWithRow()
			frame.UpdateSize = spy.new(function() end)
			frame.UpdateRowPositions = spy.new(function() end)
			_G.CreateFrame = function()
				return frame
			end
			ns.db.global.frames = { [ns.Frames.MAIN] = { features = {} } }
			LootDisplayModule:InitFrame(ns.Frames.MAIN)
			LootDisplayModule.UpdatePosition = spy.new(function() end)
			LootDisplayModule.RefreshSampleRowsIfShown = function() end
		end)

		it("recomputes the frame size, position and row spacing on a UI scale change", function()
			LootDisplayModule:OnUIScaleChanged()

			assert.spy(frame.UpdateSize).was.called(1)
			assert.spy(LootDisplayModule.UpdatePosition).was.called(1)
			assert.spy(frame.UpdateRowPositions).was.called(1)
		end)

		it("recomputes them again once the world has loaded", function()
			LootDisplayModule:OnPlayerEnteringWorld()

			assert.spy(frame.UpdateSize).was.called(1)
			assert.spy(frame.UpdateRowPositions).was.called(1)
		end)
	end)

	it("UpdatePosition snaps the frame offsets to whole pixels", function()
		local setPoint = spy.new(function() end)
		local fakeFrame = {
			ClearAllPoints = function() end,
			SetPoint = setPoint,
		}
		LootDisplayModule.GetFrame = function()
			return fakeFrame
		end
		stub(ns.DbAccessor, "Positioning").returns({
			anchorPoint = "CENTER",
			relativePoint = "UIParent",
			xOffset = 10.3,
			yOffset = -20.7,
		})
		ns.PerfPixel.PScale = function(v)
			return math.floor(v + 0.5)
		end
		_G.UIParent = _G.UIParent or {}

		LootDisplayModule:UpdatePosition(ns.Frames.MAIN)

		assert.spy(setPoint).was.called_with(fakeFrame, "CENTER", _G.UIParent, 10, -21)
	end)

	it("GetFrame() with no id defaults to MAIN, and explicit id still resolves that frame", function()
		local frame1 = makeFrameWithRow()
		local frame2 = makeFrameWithRow()

		local createCount = 0
		_G.CreateFrame = function()
			createCount = createCount + 1
			if createCount == 1 then
				return frame1
			end
			return frame2
		end

		ns.db.global.frames = {
			[ns.Frames.MAIN] = { features = {} },
			[2] = { features = {} },
		}

		LootDisplayModule:InitFrame(ns.Frames.MAIN)
		LootDisplayModule:InitFrame(2)

		assert.equal(frame1, LootDisplayModule:GetFrame())
		assert.equal(frame1, LootDisplayModule:GetFrame(nil))
		assert.equal(frame1, LootDisplayModule:GetFrame(ns.Frames.MAIN))
		assert.equal(frame2, LootDisplayModule:GetFrame(2))
	end)

	it("routes OnLootReady rows only to frames subscribed to that feature", function()
		local frame1, row1 = makeFrameWithRow()
		local frame2, row2 = makeFrameWithRow()

		local createCount = 0
		_G.CreateFrame = function()
			createCount = createCount + 1
			if createCount == 1 then
				return frame1
			end
			return frame2
		end

		ns.db.global.frames = {
			[ns.Frames.MAIN] = {
				features = {
					itemLoot = { enabled = true },
					partyLoot = { enabled = false },
				},
			},
			[2] = {
				features = {
					itemLoot = { enabled = false },
					partyLoot = { enabled = true },
				},
			},
		}

		LootDisplayModule:InitFrame(ns.Frames.MAIN)
		LootDisplayModule:InitFrame(2)

		local element = {
			type = ns.FeatureModule.ItemLoot,
			key = "sample_item",
			IsEnabled = function()
				return true
			end,
		}

		LootDisplayModule:OnLootReady(nil, element)

		assert.spy(row1.UpdateQuantity).was.called(1)
		assert.spy(row2.UpdateQuantity).was.called(0)
	end)

	it("routes party loot through unified OnLootReady to subscribed frames", function()
		local frame1, row1 = makeFrameWithRow()
		local frame2, row2 = makeFrameWithRow()

		local createCount = 0
		_G.CreateFrame = function()
			createCount = createCount + 1
			if createCount == 1 then
				return frame1
			end
			return frame2
		end

		ns.db.global.frames = {
			[ns.Frames.MAIN] = {
				features = {
					itemLoot = { enabled = true },
					partyLoot = { enabled = true },
				},
			},
			[2] = {
				features = {
					itemLoot = { enabled = false },
					partyLoot = { enabled = true },
				},
			},
		}

		LootDisplayModule:InitFrame(ns.Frames.MAIN)
		LootDisplayModule:InitFrame(2)

		local element = {
			type = ns.FeatureModule.PartyLoot,
			key = "sample_party",
			IsEnabled = function()
				return true
			end,
		}

		LootDisplayModule:OnLootReady(nil, element)

		assert.spy(row1.UpdateQuantity).was.called(1)
		assert.spy(row2.UpdateQuantity).was.called(1)
	end)

	describe("per-frame elements", function()
		local rows, originalSecureCall

		before_each(function()
			originalSecureCall = _G.securecallfunction
			_G.securecallfunction = function(fn, ...)
				local ok, result = pcall(fn, ...)
				if ok then
					return result
				end
			end
			rows = {}
			local frames = {}
			for id = 1, 3 do
				frames[id], rows[id] = makeFrameWithRow()
			end
			local created = 0
			_G.CreateFrame = function()
				created = created + 1
				return frames[created]
			end
			ns.db.global.frames = {
				[1] = { features = { money = { enabled = true } } },
				[2] = { features = { money = { enabled = true, onlyIncome = true } } },
				[3] = { features = { money = { enabled = true } } },
			}
			for id = 1, 3 do
				LootDisplayModule:InitFrame(id)
			end
		end)

		after_each(function()
			_G.securecallfunction = originalSecureCall
		end)

		--- A money element that renders per frame, recording what it was asked for.
		local function perFrameElement(quantity, seen)
			return {
				type = ns.FeatureModule.Money,
				key = "money",
				quantity = quantity,
				IsEnabled = function()
					return true
				end,
				ForFrame = function(frameId)
					table.insert(seen.rendered, frameId)
					return {
						key = "money",
						frameId = frameId,
						IsEnabled = function()
							return true
						end,
					}
				end,
				onAccepted = function(rowElements)
					for _, rowElement in ipairs(rowElements) do
						table.insert(seen.accepted, rowElement.frameId)
					end
					seen.calls = seen.calls + 1
				end,
			}
		end

		local function newSeen()
			return { rendered = {}, accepted = {}, calls = 0 }
		end

		it("renders for each accepting frame only, and reports them once, in frame order", function()
			local seen = newSeen()

			LootDisplayModule:OnLootReady(nil, perFrameElement(-1, seen))

			assert.same({ 1, 3 }, seen.rendered)
			assert.same({ 1, 3 }, seen.accepted)
			assert.equal(1, seen.calls)
		end)

		it("gives each frame's row its own element", function()
			LootDisplayModule:OnLootReady(nil, perFrameElement(5, newSeen()))

			for id = 1, 3 do
				assert.equal(id, rows[id].UpdateQuantity.calls[1].vals[2].frameId)
			end
		end)

		it("gives the other frames their rows when one frame's rendering errors", function()
			local seen = newSeen()
			local element = perFrameElement(5, seen)
			local render = element.ForFrame
			element.ForFrame = function(frameId)
				assert(frameId ~= 1, "boom")
				return render(frameId)
			end

			LootDisplayModule:OnLootReady(nil, element)

			assert.same({ 2, 3 }, seen.accepted)
			assert.spy(rows[1].UpdateQuantity).was.called(0)
		end)

		it("reports nothing when no frame accepts", function()
			local seen = newSeen()
			for id = 1, 3 do
				ns.db.global.frames[id].features.money.enabled = false
			end

			LootDisplayModule:OnLootReady(nil, perFrameElement(5, seen))

			assert.same({}, seen.rendered)
			assert.equal(0, seen.calls)
		end)

		it("gives each frame one preview row, its own (#725)", function()
			assert(loadfile("RPGLootFeed/LootDisplay/SampleRows.lua"))("TestAddon", ns)
			ns._featureSampleRows = {
				money = function(frameId)
					-- A sample factory shows its row on the shared message bus.
					LootDisplayModule:OnLootReady(nil, {
						type = ns.FeatureModule.Money,
						key = "sample",
						targetFrame = frameId,
						IsEnabled = function()
							return true
						end,
					})
				end,
			}

			LootDisplayModule:ShowSampleRows()

			for id = 1, 3 do
				assert.spy(rows[id].UpdateQuantity).was.called(1)
			end
		end)

		it("shows an element meant for one frame on that frame alone", function()
			LootDisplayModule:OnLootReady(nil, {
				type = ns.FeatureModule.Money,
				key = "sample",
				targetFrame = 2,
				IsEnabled = function()
					return true
				end,
			})

			assert.spy(rows[1].UpdateQuantity).was.called(0)
			assert.spy(rows[2].UpdateQuantity).was.called(1)
			assert.spy(rows[3].UpdateQuantity).was.called(0)
		end)
	end)

	it("ignores unknown loot element types in OnLootReady", function()
		local frame1, row1 = makeFrameWithRow()

		_G.CreateFrame = function()
			return frame1
		end

		ns.db.global.frames = {
			[ns.Frames.MAIN] = {
				features = {
					itemLoot = { enabled = true },
					partyLoot = { enabled = true },
				},
			},
		}

		LootDisplayModule:InitFrame(ns.Frames.MAIN)

		local element = {
			type = "UNKNOWN_FEATURE",
			key = "sample_unknown",
			IsEnabled = function()
				return false
			end,
		}

		LootDisplayModule:OnLootReady(nil, element)

		assert.spy(row1.UpdateQuantity).was.called(0)
	end)

	it("processes queued rows only for frame IDs passed to OnRowReturn", function()
		local frame1, row1 = makeFrameWithRow()
		local frame2, row2 = makeFrameWithRow()

		local createCount = 0
		_G.CreateFrame = function()
			createCount = createCount + 1
			if createCount == 1 then
				return frame1
			end
			return frame2
		end

		local elementMain = {
			type = ns.FeatureModule.ItemLoot,
			key = "queued_main",
			IsEnabled = function()
				return true
			end,
		}
		local elementParty = {
			type = ns.FeatureModule.ItemLoot,
			key = "queued_party",
			IsEnabled = function()
				return true
			end,
		}

		local mainDequeueSpy = spy.new(function()
			return elementMain
		end)
		local partyDequeueSpy = spy.new(function()
			return elementParty
		end)

		local mainQueue = {
			enqueue = spy.new(function() end),
			dequeue = mainDequeueSpy,
			peek = spy.new(function() end),
			isEmpty = spy.new(function()
				return false
			end),
			size = spy.new(function()
				return 1
			end),
		}
		local partyQueue = {
			enqueue = spy.new(function() end),
			dequeue = partyDequeueSpy,
			peek = spy.new(function() end),
			isEmpty = spy.new(function()
				return false
			end),
			size = spy.new(function()
				return 1
			end),
		}
		ns.Queue.new = function(_, _)
			if not mainQueue._claimed then
				mainQueue._claimed = true
				return mainQueue
			end
			return partyQueue
		end

		ns.db.global.frames = {
			[ns.Frames.MAIN] = {
				features = {
					itemLoot = { enabled = true },
					partyLoot = { enabled = true },
				},
			},
			[2] = {
				features = {
					itemLoot = { enabled = true },
					partyLoot = { enabled = true },
				},
			},
		}

		LootDisplayModule:InitFrame(ns.Frames.MAIN)
		LootDisplayModule:InitFrame(2)

		LootDisplayModule:OnRowReturn({ [ns.Frames.MAIN] = 1 })

		assert.spy(mainDequeueSpy).was.called(1)
		assert.spy(partyDequeueSpy).was.called(0)
		assert.spy(row1.UpdateQuantity).was.called(1)
		assert.spy(row2.UpdateQuantity).was.called(0)
	end)

	-- ── processFromQueue shift animation guard ────────────────────────────

	describe("processFromQueue shift guard", function()
		it("blocks queue drain when frame has shiftingRowCount > 0", function()
			local frame1 = makeFrameWithRow()
			_G.CreateFrame = function()
				return frame1
			end

			local dequeueSpy = spy.new(function() end)
			local mockQueue = {
				enqueue = spy.new(function() end),
				dequeue = dequeueSpy,
				isEmpty = spy.new(function()
					return false
				end),
				size = spy.new(function()
					return 1
				end),
			}
			nsMocks.Queue.new.returns(mockQueue)

			ns.db.global.frames = {
				[ns.Frames.MAIN] = {
					features = { itemLoot = { enabled = true } },
				},
			}

			LootDisplayModule:InitFrame(ns.Frames.MAIN)
			-- Simulate that rows are currently shifting
			frame1.shiftingRowCount = 1

			LootDisplayModule:OnRowReturn({ [ns.Frames.MAIN] = 1 })

			-- Queue should NOT have been drained
			assert.spy(dequeueSpy).was_not.called()
		end)

		it("allows queue drain when shiftingRowCount is 0", function()
			local frame1 = makeFrameWithRow()
			_G.CreateFrame = function()
				return frame1
			end

			local element = {
				type = ns.FeatureModule.ItemLoot,
				key = "pending",
				IsEnabled = function()
					return true
				end,
			}
			local dequeueSpy = spy.new(function()
				return element
			end)
			local callCount = 0
			local mockQueue = {
				enqueue = spy.new(function() end),
				dequeue = dequeueSpy,
				isEmpty = spy.new(function()
					callCount = callCount + 1
					return callCount > 1
				end),
				size = spy.new(function()
					return 1
				end),
			}
			nsMocks.Queue.new.returns(mockQueue)

			ns.db.global.frames = {
				[ns.Frames.MAIN] = {
					features = { itemLoot = { enabled = true } },
				},
			}

			LootDisplayModule:InitFrame(ns.Frames.MAIN)
			frame1.shiftingRowCount = 0

			LootDisplayModule:OnRowReturn({ [ns.Frames.MAIN] = 1 })

			assert.spy(dequeueSpy).was.called(1)
		end)

		it("blocks queue drain when hasPinnedRow is true", function()
			local frame1 = makeFrameWithRow()
			_G.CreateFrame = function()
				return frame1
			end

			local dequeueSpy = spy.new(function() end)
			local mockQueue = {
				enqueue = spy.new(function() end),
				dequeue = dequeueSpy,
				isEmpty = spy.new(function()
					return false
				end),
				size = spy.new(function()
					return 1
				end),
			}
			nsMocks.Queue.new.returns(mockQueue)

			ns.db.global.frames = {
				[ns.Frames.MAIN] = {
					features = { itemLoot = { enabled = true } },
				},
			}

			LootDisplayModule:InitFrame(ns.Frames.MAIN)
			frame1.shiftingRowCount = 0
			frame1.hasPinnedRow = true

			LootDisplayModule:OnRowReturn({ [ns.Frames.MAIN] = 1 })

			assert.spy(dequeueSpy).was_not.called()
		end)
	end)

	-- ── processRow live-path pin gate ────────────────────────────────────
	-- When a new loot event arrives via OnLootReady (not from the queue),
	-- processRow must enqueue rather than lease when the frame is pinned or
	-- shifting, so rows don't pile on top of a pinned row off-screen.

	describe("processRow live-path pin gate", function()
		local function makeNewRowFrame(enqueueSpy)
			local frame = {
				Load = spy.new(function(self, id)
					self.frameType = id
				end),
				-- GetRow returns nil → forces the new-row path
				GetRow = spy.new(function()
					return nil
				end),
				LeaseRow = spy.new(function()
					return nil
				end),
				UpdateQueueLabel = spy.new(function() end),
				IsFeatureEnabled = function(self, element)
					return LootDisplayFrameMixin.IsFeatureEnabled(self, element)
				end,
				PassesPerFrameFilters = function(self, element)
					return LootDisplayFrameMixin.PassesPerFrameFilters(self, element)
				end,
			}
			return frame
		end

		local function makeElement()
			return {
				type = ns.FeatureModule.ItemLoot,
				key = "new_item",
				IsEnabled = function()
					return true
				end,
			}
		end

		it("enqueues a new element when hasPinnedRow is true (live event bypass)", function()
			local enqueueSpy = spy.new(function() end)
			local frame1 = makeNewRowFrame(enqueueSpy)
			_G.CreateFrame = function()
				return frame1
			end

			local mockQueue = {
				enqueue = enqueueSpy,
				dequeue = spy.new(function() end),
				isEmpty = spy.new(function()
					return true
				end),
				size = spy.new(function()
					return 0
				end),
			}
			nsMocks.Queue.new.returns(mockQueue)

			ns.db.global.frames = {
				[ns.Frames.MAIN] = {
					features = { itemLoot = { enabled = true } },
				},
			}

			LootDisplayModule:InitFrame(ns.Frames.MAIN)
			frame1.hasPinnedRow = true
			frame1.shiftingRowCount = 0

			LootDisplayModule:OnLootReady(nil, makeElement())

			assert.spy(enqueueSpy).was.called(1)
			assert.spy(frame1.LeaseRow).was_not.called()
		end)

		it("enqueues a new element when shiftingRowCount > 0 (live event bypass)", function()
			local enqueueSpy = spy.new(function() end)
			local frame1 = makeNewRowFrame(enqueueSpy)
			_G.CreateFrame = function()
				return frame1
			end

			local mockQueue = {
				enqueue = enqueueSpy,
				dequeue = spy.new(function() end),
				isEmpty = spy.new(function()
					return true
				end),
				size = spy.new(function()
					return 0
				end),
			}
			nsMocks.Queue.new.returns(mockQueue)

			ns.db.global.frames = {
				[ns.Frames.MAIN] = {
					features = { itemLoot = { enabled = true } },
				},
			}

			LootDisplayModule:InitFrame(ns.Frames.MAIN)
			frame1.hasPinnedRow = false
			frame1.shiftingRowCount = 2

			LootDisplayModule:OnLootReady(nil, makeElement())

			assert.spy(enqueueSpy).was.called(1)
			assert.spy(frame1.LeaseRow).was_not.called()
		end)

		it("leases immediately when neither pinned nor shifting", function()
			local leasedRow = {
				BootstrapFromElement = spy.new(function() end),
			}
			local leaseRowSpy = spy.new(function(self, k)
				return leasedRow
			end)
			local frame1 = makeNewRowFrame()
			frame1.LeaseRow = leaseRowSpy
			_G.CreateFrame = function()
				return frame1
			end

			-- Save spy to a local: initQueueForFrame wraps q.enqueue with
			-- updateQueueLabelsWrapper which replaces mockQueue.enqueue, so
			-- asserting on mockQueue.enqueue directly would fail.
			local enqueueSpy = spy.new(function() end)
			local mockQueue = {
				enqueue = enqueueSpy,
				dequeue = spy.new(function() end),
				isEmpty = spy.new(function()
					return true
				end),
				size = spy.new(function()
					return 0
				end),
			}
			nsMocks.Queue.new.returns(mockQueue)

			ns.db.global.frames = {
				[ns.Frames.MAIN] = {
					features = { itemLoot = { enabled = true } },
				},
			}

			LootDisplayModule:InitFrame(ns.Frames.MAIN)
			frame1.hasPinnedRow = false
			frame1.shiftingRowCount = 0

			LootDisplayModule:OnLootReady(nil, makeElement())

			assert.spy(leaseRowSpy).was.called(1)
			assert.spy(enqueueSpy).was_not.called()
		end)
	end)

	-- ── Optional fields of public-event elements ─────────────────────────

	describe("unit row keys and onAccepted", function()
		local frames, features

		local function addFrame(id, enabled)
			local frame = {
				Load = spy.new(function(self, frameId)
					self.frameType = frameId
				end),
				GetRow = spy.new(function()
					return nil
				end),
				LeaseRow = spy.new(function()
					return { BootstrapFromElement = function() end }
				end),
				UpdateQueueLabel = spy.new(function() end),
				IsFeatureEnabled = function(self, element)
					return LootDisplayFrameMixin.IsFeatureEnabled(self, element)
				end,
				PassesPerFrameFilters = function(self, element)
					return LootDisplayFrameMixin.PassesPerFrameFilters(self, element)
				end,
			}
			_G.CreateFrame = function()
				return frame
			end
			ns.db.global.frames[id] = { features = { itemLoot = { enabled = enabled } } }
			LootDisplayModule:InitFrame(id)
			frames[id] = frame
			return frame
		end

		local function element(fields)
			local e = {
				type = ns.FeatureModule.ItemLoot,
				key = "item",
				IsEnabled = function()
					return true
				end,
			}
			for k, v in pairs(fields or {}) do
				e[k] = v
			end
			return e
		end

		before_each(function()
			frames = {}
			ns.db.global.frames = {}
		end)

		it("prefixes a direct element's key with its unit token", function()
			local frame = addFrame(ns.Frames.MAIN, true)

			LootDisplayModule:OnLootReady(nil, element({ unit = "party1" }))

			assert.spy(frame.LeaseRow).was.called_with(frame, "party1_item")
		end)

		it("prefixes the key with unitKey when the element has one", function()
			local frame = addFrame(ns.Frames.MAIN, true)

			LootDisplayModule:OnLootReady(nil, element({ unit = "party1", unitKey = "Player-1-A" }))

			assert.spy(frame.LeaseRow).was.called_with(frame, "Player-1-A_item")
		end)

		it("filters spending per frame by each frame's only income", function()
			local incomeOnly = addFrame(ns.Frames.MAIN, true)
			local everything = addFrame(2, true)
			ns.db.global.frames[ns.Frames.MAIN].features.money = { enabled = true, onlyIncome = true }
			ns.db.global.frames[2].features.money = { enabled = true, onlyIncome = false }

			LootDisplayModule:OnLootReady(nil, element({ type = ns.FeatureModule.Money, quantity = -50 }))

			assert.spy(incomeOnly.LeaseRow).was_not.called()
			assert.spy(everything.LeaseRow).was.called(1)

			LootDisplayModule:OnLootReady(nil, element({ type = ns.FeatureModule.Money, quantity = 50 }))

			assert.spy(incomeOnly.LeaseRow).was.called(1)
		end)

		it("shows a direct element that has no onAccepted", function()
			local frame = addFrame(ns.Frames.MAIN, true)

			LootDisplayModule:OnLootReady(nil, element())

			assert.spy(frame.LeaseRow).was.called(1)
		end)

		it("calls onAccepted once however many frames accept", function()
			addFrame(ns.Frames.MAIN, true)
			addFrame(2, true)
			local accepted = spy.new(function() end)

			LootDisplayModule:OnLootReady(nil, element({ onAccepted = accepted }))

			assert.spy(accepted).was.called(1)
		end)

		it("calls onAccepted when the element is only queued", function()
			local frame = addFrame(ns.Frames.MAIN, true)
			frame.hasPinnedRow = true
			local accepted = spy.new(function() end)

			LootDisplayModule:OnLootReady(nil, element({ onAccepted = accepted }))

			assert.spy(frame.LeaseRow).was_not.called()
			assert.spy(accepted).was.called(1)
		end)

		it("does not call onAccepted when every frame filters the element out", function()
			addFrame(ns.Frames.MAIN, false)
			addFrame(2, false)
			local accepted = spy.new(function() end)

			LootDisplayModule:OnLootReady(nil, element({ onAccepted = accepted }))

			assert.spy(accepted).was_not.called()
		end)

		it("does not call onAccepted for a disabled element", function()
			addFrame(ns.Frames.MAIN, true)
			local accepted = spy.new(function() end)

			LootDisplayModule:OnLootReady(
				nil,
				element({
					onAccepted = accepted,
					IsEnabled = function()
						return false
					end,
				})
			)

			assert.spy(accepted).was_not.called()
		end)
	end)
end)
