---@type string, table
local addonName, ns = ...

---@class G_RLF
local G_RLF = ns

---@class RLF_LootDisplayRow: BackdropTemplate, RLF_RowAnimationMixin, RLF_RowTooltipMixin, RLF_RowTextMixin, RLF_RowBackdropMixin, RLF_RowScriptedEffectsMixin, RLF_RowIconMixin, RLF_RowUnitPortraitMixin
---@field key string
---@field frameType G_RLF.Frames
---@field amount number
---@field icon string
---@field link string
---@field secondaryText string
---@field unit string
---@field type string
---@field highlight boolean
---@field highlightColor? number[]
---@field highlightStyle? string
---@field highlightIndicator? { atlas: string, corner: string }
---@field junkIndicator? { corner: string }
---@field isHistoryMode boolean
---@field pendingElement table
---@field updatePending boolean
---@field waiting boolean
---@field isClickThrough boolean
---@field isPinned boolean
---@field pinnedFrameOffset number
---@field ShiftAnimation RLF_RowShiftAnimationGroup
---@field _next RLF_LootDisplayRow
---@field _prev RLF_LootDisplayRow
---@field Background Texture
---@field HighlightBGOverlay Texture
---@field UnitPortrait RLF_RowTexture
---@field RLFUser RLF_RowTexture
---@field PrimaryText RLF_RowFontString
---@field SecondaryText RLF_RowFontString
---@field ItemCountText RLF_RowFontString
---@field TopBorder RLF_RowBorderTexture
---@field RightBorder RLF_RowBorderTexture
---@field BottomBorder RLF_RowBorderTexture
---@field LeftBorder RLF_RowBorderTexture
---@field ClickableButton Button
---@field Icon RLF_RowItemButton
---@field glowTexture table
---@field EnterAnimation RLF_RowEnterAnimationGroup
---@field ExitAnimation RLF_RowExitAnimationGroup
LootDisplayRowMixin = {}

local function enqueuePendingElement(self, element)
	if not self.pendingElements then
		self.pendingElements = {}
	end
	table.insert(self.pendingElements, element)
	self.pendingElement = self.pendingElements[1]
	self.updatePending = true
end

local defaultColor = { 1, 1, 1, 1 }
function LootDisplayRowMixin:Init()
	self.waiting = false
	if self:IsStaggeredEnter() then
		self.waiting = true
	end
	self.updatePending = false
	self.pendingElements = nil
	self.pendingElement = nil
	self.quality = nil

	self.ClickableButton:Hide()
	---@type ScriptRegion[]
	local textures = {
		self.ClickableButton:GetRegions() --[[@as ScriptRegion[] ]],
	}
	for _, region in ipairs(textures) do
		if region:GetObjectType() == "Texture" then
			region:Hide()
		end
	end

	self.ClickableButton:SetScript("OnEnter", nil)
	self.ClickableButton:SetScript("OnLeave", nil)
	self.ClickableButton:SetScript("OnMouseUp", nil)
	self.ClickableButton:SetScript("OnEvent", nil)
	self.PrimaryText:SetTextColor(unpack(defaultColor))
	self.SecondaryText:SetTextColor(unpack(defaultColor))

	-- Sample rows should never fade out
	if self.isSampleRow then
		self.showForSeconds = math.pow(2, 19) -- Never fade out
	else
		self.showForSeconds = G_RLF.DbAccessor:Animations(self.frameType).exit.fadeOutDelay
	end

	local sizingDb = G_RLF.DbAccessor:Sizing(self.frameType)

	-- Pixel-snap the row size.  Rows stack at a pitch of rowHeight + padding, so a
	-- fractional-pixel pitch drifts row edges off the pixel grid and 1px borders
	-- vanish on some rows.
	self:SetSize(G_RLF.PerfPixel.PScale(sizingDb.feedWidth), G_RLF.PerfPixel.PScale(sizingDb.rowHeight))
	self.RLFUser:SetTexture("Interface/AddOns/RPGLootFeed/Icons/logo.blp")
	self.RLFUser:SetDrawLayer("OVERLAY")
	self.RLFUser:Hide()
	self:CreateTopLeftText()
	self.Icon.topLeftText:Hide()
	self.Icon.IconBorder:SetVertexColor(G_RLF.noQualColor.r, G_RLF.noQualColor.g, G_RLF.noQualColor.b, 1)
	self:CreatePrimaryLineLayout()
	self:CreateSecondaryLineLayout()
	self:StyleBackground()
	self:StyleRowBackdrop()
	self:StyleExitAnimation()
	self:StyleEnterAnimation()
	self:StyleElementFadeIn()
	self:StyleHighlightBorder()
	self:StyleTimerBar()
	RunNextFrame(function()
		self:SetUpHoverEffect()
		-- Installing the row's hover scripts must not leave click capture on:
		-- reassert the interaction-derived mouse state afterwards.
		self:UpdateMouseState()
	end)
end

--- Should this element's row stay until the player dismisses it? True when its feature is set to
--- keep rows (currency, experience and so on) and the frame lets the player right-click to dismiss.
---@param element table
---@return boolean
function LootDisplayRowMixin:KeepsUntilDismissed(element)
	local featureKey = G_RLF.FeatureKeyForType[element.type]
	if not featureKey then
		return false
	end
	local featureConfig = G_RLF.DbAccessor:Feature(self.frameType, featureKey)
	if not (featureConfig and featureConfig.keepUntilDismissed) then
		return false
	end
	return G_RLF.DbAccessor:InteractionAllowed(self.frameType, "rightClickDismiss") and true or false
end

function LootDisplayRowMixin:Reset()
	self:Hide()
	self:SetAlpha(1)
	self:ClearAllPoints()

	-- Reset row-specific data
	self.key = nil
	self.amount = nil
	self.quality = nil
	self.icon = nil
	self.link = nil
	self.secondaryText = nil
	self.unit = nil
	self.type = nil
	self.highlight = nil
	self.highlightColor = nil
	self.highlightStyle = nil
	self.highlightIndicator = nil
	self.junkIndicator = nil
	self.keepsUntilDismissed = nil
	self.isHistoryMode = false
	self.isSampleRow = false
	self.hasElementFadeOverride = false
	self.sampleTooltipText = nil
	self.pendingElement = nil
	self.pendingElements = nil
	self.updatePending = false
	self.waiting = false
	self.isCustomLink = false
	self.customBehavior = nil
	self.amountTextFn = nil
	self.itemCountFn = nil
	self.logFn = nil
	self.onReleased = nil
	self.isPinned = false
	self.pinnedFrameOffset = nil
	self.hasMouseOver = false

	-- Reset UI elements that were part of the template
	self.TopBorder:SetAlpha(0)
	self.RightBorder:SetAlpha(0)
	self.BottomBorder:SetAlpha(0)
	self.LeftBorder:SetAlpha(0)

	self:CreateTopLeftText()
	self.Icon:Reset()
	self.Icon.IconBorder:SetVertexColor(G_RLF.noQualColor.r, G_RLF.noQualColor.g, G_RLF.noQualColor.b, 1)
	self.Icon.NormalTexture:SetTexture(nil)
	self.Icon.HighlightTexture:SetTexture(nil)
	self.Icon.PushedTexture:SetTexture(nil)
	self.Icon.topLeftText:Hide()
	self.Icon:SetScript("OnEnter", nil)
	self.Icon:SetScript("OnLeave", nil)
	self.Icon:SetScript("OnMouseUp", nil)
	self.Icon:SetScript("OnEvent", nil)

	self:StopAllAnimations()

	self:HideCoinDisplay()
	self:HideSecondaryCoinDisplay()
	self._coinData = nil
	self._secondaryCoinData = nil

	if self.glowTexture then
		self.glowTexture:Hide()
		self.glowTexture:SetScale(1)
		self.glowTexture:SetAlpha(0.75)
	end
	self._glowWasPlaying = false
	self:ResetHighlightStyle()
	if self.HighlightBGOverlay then
		self.HighlightBGOverlay:SetAlpha(0)
	end
	if self.leftSideTexture then
		self.leftSideTexture:Hide()
	end
	if self.rightSideTexture then
		self.rightSideTexture:Hide()
	end

	self.UnitPortrait:SetTexture(nil)
	self.PrimaryText:SetText(nil)
	self.PrimaryText:SetTextColor(unpack(defaultColor))
	self._primaryR, self._primaryG, self._primaryB, self._primaryA = nil, nil, nil, nil
	self.SecondaryText:SetText(nil)
	self.SecondaryText:SetTextColor(unpack(defaultColor))
	self._secondaryR, self._secondaryG, self._secondaryB, self._secondaryA = nil, nil, nil, nil
	self.SecondaryText:Hide()
	self.SecondaryLineLayout:Hide()
	-- The next row to use this frame may want the secondary text somewhere else; forget
	-- how it was laid out so the layout is rebuilt rather than inherited.
	self.cachedSecondaryInline = nil
	self.AmountText:SetText(nil)
	self.AmountText:Hide()
	self.ItemCountText:SetText(nil)
	self.ItemCountText:Hide()
	self.ClickableButton:Hide()
	---@type ScriptRegion[]
	local textures = {
		self.ClickableButton:GetRegions() --[[@as ScriptRegion[] ]],
	}
	for _, region in ipairs(textures) do
		if region:GetObjectType() == "Texture" then
			region:Hide()
		end
	end

	self.ClickableButton:SetScript("OnEnter", nil)
	self.ClickableButton:SetScript("OnLeave", nil)
	self.ClickableButton:SetScript("OnMouseUp", nil)
	self.ClickableButton:SetScript("OnEvent", nil)
	self:CleanupLootRoll()
end

--- Whether a per-frame mouse interaction is allowed on this row.
--- History rows ignore per-frame overrides (only the global settings apply).
--- @param key string One of the RLF_ConfigFrameInteractions keys
--- @return boolean
function LootDisplayRowMixin:IsInteractionAllowed(key)
	if self.isHistoryMode then
		return G_RLF.DbAccessor:GlobalInteractionAllowed(key)
	end
	return G_RLF.DbAccessor:InteractionAllowed(self.frameType, key)
end

--- Whether hover handling (highlight, exit-animation pause, tooltips, pin) runs on this row at all.
--- disableAllInteraction turns it off unless the row's frame overrides the global settings.
--- @return boolean
function LootDisplayRowMixin:IsRowHoverAllowed()
	if self.isHistoryMode then
		return not G_RLF.db.global.interactions.disableAllInteraction
	end
	return not G_RLF.DbAccessor:AllInteractionDisabled(self.frameType)
end

--- Apply the mouse-enable state for this row and its interactive children from
--- isClickThrough and the frame's interaction settings.  Does not touch visibility.
--- The row needs mouse *motion* for the hover highlight and pin.  It only keeps
--- click capture across its whole (transparent) feedWidth rectangle while Right
--- Click To Dismiss is on, since right-click works anywhere on the row; that also
--- means clicks and camera drag cannot pass through empty row space.  With it off
--- the row is motion-only and clicks pass through.  ClickableButton and Icon are
--- content-sized and keep full mouse when any interaction they serve is allowed.
function LootDisplayRowMixin:UpdateMouseState()
	local interactive = not self.isClickThrough
	local hoverDb = G_RLF.DbAccessor:Animations(self.frameType).hover
	local rowMotion = interactive
		and self:IsRowHoverAllowed()
		and ((hoverDb and hoverDb.enabled) or self:IsInteractionAllowed("pinOnHover"))
	local rowClick = interactive
		and not self.isHistoryMode
		and not self._isLootRollRow
		and self:IsInteractionAllowed("rightClickDismiss")
	local childMouse = interactive
		and (
			self:IsInteractionAllowed("tooltips")
			or self:IsInteractionAllowed("itemClicks")
			or self:IsInteractionAllowed("rightClickDismiss")
		)
	self:EnableMouse(rowMotion or rowClick)
	if rowClick then
		self:SetMouseClickEnabled(true)
		self:SetMouseMotionEnabled(rowMotion)
	elseif rowMotion then
		self:SetMouseClickEnabled(false)
	end
	self.ClickableButton:EnableMouse(childMouse)
	if self.Icon then
		self.Icon:EnableMouse(childMouse)
	end
end

--- Enable or disable mouse interaction on this row and its interactive children.
--- @param enabled boolean true = click-through (mouse disabled), false = interactive
function LootDisplayRowMixin:SetClickThrough(enabled)
	self.isClickThrough = enabled
	self:UpdateMouseState()
	if enabled then
		-- Only the link-click area is hidden.  The icon stays visible: UpdateMouseState
		-- above already took its mouse capture away, so it no longer blocks clicks.
		self.ClickableButton:Hide()
		-- Unpin before the hasMouseOver cleanup.  OnLeave will not fire
		-- when EnableMouse is toggled, so we must unpin explicitly.
		if self.isPinned then
			local frame = self:GetParent() --[[@as RLF_LootDisplayFrame]]
			if frame then
				frame:ReleasePin(self)
			end
		end
		-- Clean up hover state so ExitAnimation isn't left paused and
		-- tooltips don't stay visible after we disable the mouse.
		if self.hasMouseOver then
			self.hasMouseOver = false
			if self.HighlightFadeIn and self.HighlightFadeIn:IsPlaying() then
				self.HighlightFadeIn:Stop()
			end
			if self.HighlightFadeOut then
				self.HighlightFadeOut:Play()
			end
			if not self.isHistoryMode then
				self.ExitAnimation:Play()
				self:StartTimerBar()
			end
			GameTooltip:Hide()
		end
	else
		if self.link then
			self.ClickableButton:Show()
		end
		if self.icon then
			self.Icon:Show()
		end
	end
end

--- Lock this row where it is drawn right now so it is not moved by
--- Phase 2's FLIP repositioning when nearby rows exit.
--- @param frame RLF_LootDisplayFrame
function LootDisplayRowMixin:PinPosition(frame)
	G_RLF:LogDebug(
		"[PIN] PinPosition: key="
			.. tostring(self.key)
			.. " isPinned="
			.. tostring(self.isPinned)
			.. " pinOnHover="
			.. tostring(G_RLF.db.global.interactions.pinOnHover),
		addonName
	)
	if self.isPinned then
		return
	end
	if not self:IsInteractionAllowed("pinOnHover") then
		return
	end

	local frameEdgeY = (frame.vertDir == "BOTTOM") and frame:GetBottom() or frame:GetTop()
	-- Pin where the row is drawn, not where it is anchored: a row hovered while it is still
	-- gliding (or sliding in) is partway along a Translation that GetBottom/GetTop ignore.
	local edgeY = self:GetVisualEdgeY(frame.vertDir)

	-- A shift still running would finish by anchoring the row at its own destination and
	-- quietly undo the pin.  Stop it, and take it out of the frame's shift count: a stopped
	-- shift never fires OnFinished, so nothing else would.
	local stoppedShift = false
	if self:IsShifting() then
		self.ShiftAnimation:Stop()
		frame.shiftingRowCount = math.max(0, (frame.shiftingRowCount or 0) - 1)
		stoppedShift = true
	end
	-- Same for a vertical slide-in: the pin anchor already includes how far it has moved.
	self:AbsorbSlideIn()

	self.pinnedFrameOffset = edgeY - frameEdgeY
	self:PauseGlow()
	self:ClearAllPoints()
	self:SetPoint(frame.vertDir, frame, frame.vertDir, 0, self.pinnedFrameOffset)
	self:ReapplySlideStart()
	self:ResumeGlow()

	self.isPinned = true
	frame.hasPinnedRow = true
	if stoppedShift then
		-- The rows after this one were shifting toward a destination that assumed this row
		-- would finish its own shift; aim them at the new one instead of letting them snap.
		frame:RetargetShiftsAfter(self)
		-- If nothing is shifting any more, nothing else will restore the chain.  (Pinned
		-- rows are skipped, so this does not move the row just pinned.)
		if frame.shiftingRowCount == 0 then
			frame:RestoreRowChain()
		end
	end
	G_RLF:LogDebug(
		"[PIN] PinPosition: PINNED key=" .. tostring(self.key) .. " offset=" .. tostring(self.pinnedFrameOffset),
		addonName
	)
end

function LootDisplayRowMixin:Styles()
	self:StyleBackground()
	self:StyleRowBackdrop()
	self:StyleIcon()
	RunNextFrame(function()
		self:StyleIconHighlight()
	end)
	self:StyleUnitPortrait()
	self:StyleText()
	self:StyleTimerBar()
	self:HandlerOnRightClick()
	-- Installing scripts can change the row's mouse flags; reassert them.
	self:UpdateMouseState()
end

--- Bootstrap a row from an RLF_LootElement
--- @param element RLF_LootElement
function LootDisplayRowMixin:BootstrapFromElement(element)
	local key = element.key
	local textFn = element.textFn
	local secondaryTextFn = element.secondaryTextFn or function()
		return ""
	end
	local icon = element.icon
	local quantity = element.quantity
	local quality = element.quality
	local r, g, b, a = element.r, element.g, element.b, element.a
	self.logFn = element.logFn
	local isLink = element.isLink
	local unit = element.unit
	local highlight = element.highlight
	self.isSampleRow = element.isSampleRow or false
	self.sampleTooltipText = element.sampleTooltipText or nil
	self.itemCount = element.itemCount
	self.itemCountFn = element.itemCountFn
	self.elementSecondaryText = element.secondaryText or nil
	---@type ColorMixin|nil
	self.elementSecondaryTextColor = element.secondaryTextColor or nil
	self.isCustomLink = element.isCustomLink or false
	self.customBehavior = element.customBehavior
	self.amountTextFn = element.amountTextFn
	local text
	-- Resolve the effective display duration for this element on this specific frame.
	-- element.showForSeconds (if set) takes highest priority; then the frame's
	-- per-item-type override (the more specific, deliberate one); then its
	-- per-quality override. Both only apply to itemLoot-style rows, and a duration
	-- of 0 means "no override" and falls through.
	local effectiveShowForSeconds = element.showForSeconds
	if not effectiveShowForSeconds and (element.filterItemClassId ~= nil or element.filterItemQuality ~= nil) then
		local frameConfig = G_RLF.db.global.frames[self.frameType]
		local featureCfg = frameConfig and frameConfig.features and frameConfig.features.itemLoot
		if featureCfg and element.filterItemClassId ~= nil then
			local typeSettings = (featureCfg.itemTypeSettings or {})[element.filterItemClassId]
			if typeSettings and typeSettings.duration and typeSettings.duration > 0 then
				effectiveShowForSeconds = typeSettings.duration
			end
		end
		if not effectiveShowForSeconds and element.filterItemQuality ~= nil then
			local qualSettings = featureCfg and (featureCfg.itemQualitySettings or {})[element.filterItemQuality]
			if qualSettings and qualSettings.duration > 0 then
				effectiveShowForSeconds = qualSettings.duration
			end
		end
	end
	-- A feature set to keep its rows until dismissed never fades them. (Not sample rows, which have
	-- their own rules, and only while right-click dismissal is on, or there would be no way to
	-- clear the row.)
	self.keepsUntilDismissed = not element.isSampleRow and self:KeepsUntilDismissed(element)
	if self.keepsUntilDismissed then
		effectiveShowForSeconds = math.pow(2, 19) -- Never fade out
	end
	if element.isSampleRow or (effectiveShowForSeconds ~= nil and effectiveShowForSeconds ~= self.showForSeconds) then
		self.showForSeconds = effectiveShowForSeconds
		self.hasElementFadeOverride = not element.isSampleRow
		self:StyleExitAnimation()
	end

	if unit then
		key = (element.unitKey or unit) .. "_" .. key
		self.unit = unit
	end

	self.key = key
	self.amount = quantity
	self.type = element.type
	self.quality = quality
	self.topLeftText = element.topLeftText
	self.topLeftColor = element.topLeftColor

	if isLink then
		-- Store the full untruncated link.  LayoutPrimaryLine() handles display
		-- truncation natively via PrimaryText:SetWidth() + SetWordWrap(false).
		self.link = textFn()
		text = textFn(0, self.link)
		self:SetupTooltip()
	else
		text = textFn()
	end

	if icon then
		self:StyleText()
		self:UpdateIcon(key, icon, quality)
	end

	-- Negative amounts always shown in red
	if self.amount ~= nil and self.amount < 0 then
		r, g, b, a = 1, 0, 0, 0.8
	end

	self:UpdateSecondaryText(secondaryTextFn)
	self:UpdateStyles()
	self:ShowText(text, r, g, b, a)
	local amountText = self.amountTextFn and self.amountTextFn(0) or ""
	self:ShowAmountText(amountText, r or 1, g or 1, b or 1, a or 1)

	-- Primary coin display (real Textures replacing |T| markup — no animation jank)
	if element.coinDataFn then
		local cg, cs, cc = element.coinDataFn(0)
		if cg or cs or cc then
			self:UpdateCoinDisplay(cg or 0, cs or 0, cc or 0)
			self:LayoutPrimaryLine()
		else
			self:HideCoinDisplay()
		end
	else
		self:HideCoinDisplay()
	end

	-- Secondary coin display (vendor/AH price or money total — real Textures)
	if element.secondaryCoinDataFn then
		local sg, ss, sc, satl, ssz, sgt = element.secondaryCoinDataFn(0)
		if sg or ss or sc or satl then
			self:UpdateSecondaryCoinDisplay(sg or 0, ss or 0, sc or 0, satl, ssz, sgt)
		else
			self:HideSecondaryCoinDisplay()
		end
	else
		self:HideSecondaryCoinDisplay()
	end

	self.highlight = highlight
	self.highlightColor = element.highlightColor
	self.highlightStyle = element.highlightStyle
	self.highlightIndicator = element.highlightIndicator
	self.junkIndicator = element.junkIndicator
	if self.junkIndicator then
		RunNextFrame(function()
			-- The row may have been recycled by now; only draw the coin on the row that asked.
			if self.junkIndicator then
				self:ApplyJunkIndicator(self.junkIndicator.corner)
			end
		end)
	end
	RunNextFrame(function()
		self:Enter()
		self:UpdateItemCount()
	end)
	self:LogRow(self.logFn, text, true)
	self:PostBootstrapFromElement(element)
end

function LootDisplayRowMixin:LogRow(logFn, text, new)
	if logFn then
		RunNextFrame(function()
			logFn(text, self.amount, new)
		end)
	end
end

function LootDisplayRowMixin:UpdateStyles()
	self:Styles()
	if self.icon and G_RLF.iconGroup then
		G_RLF.iconGroup:ReSkin(self.Icon)
	end
end

function LootDisplayRowMixin:UpdateQuantity(element)
	local isProcessingPendingHead = self.pendingElements and self.pendingElements[1] == element
	if isProcessingPendingHead then
		table.remove(self.pendingElements, 1)
		self.pendingElement = self.pendingElements[1]
		self.updatePending = self.pendingElement ~= nil
	end

	local shouldDefer = false
	if self.amount == nil then
		shouldDefer = true
	elseif self.updatePending and not isProcessingPendingHead then
		shouldDefer = true
	elseif self.PrimaryText:GetAlpha() < 1 then
		shouldDefer = true
	elseif self.EnterAnimation and self.EnterAnimation:IsPlaying() then
		shouldDefer = true
	elseif self.ElementFadeInAnimation and self.ElementFadeInAnimation:IsPlaying() then
		shouldDefer = true
	end
	if shouldDefer then
		enqueuePendingElement(self, element)
		return
	end

	self.logFn = element.logFn
	-- Update existing entry
	-- A replacing element renders as if the row were empty, and its quantity
	-- becomes the total.
	local oldAmount = element.replacesTotal and 0 or self.amount
	local text = element.textFn(oldAmount, self.link)
	self.itemCount = element.itemCount
	local netAmount = oldAmount + element.quantity
	-- Wrap the incoming itemCountFn so it receives the *accumulated* netAmount
	-- rather than just the per-element delta captured in its closure.
	if element.itemCountFn then
		local baseFn = element.itemCountFn
		local net = netAmount
		self.itemCountFn = function()
			return baseFn(net)
		end
	else
		self.itemCountFn = self.itemCountFn
	end
	local r, g, b, a = element.r, element.g, element.b, element.a
	-- Allow the element to recompute color based on the net accumulated quantity
	if element.colorFn then
		r, g, b, a = element.colorFn(netAmount)
	end
	-- Allow the element to recompute the icon based on the accumulated total.
	-- Mirrors coinDataFn's convention (called with the OLD amount, resolves the
	-- new total internally) rather than colorFn's (called with netAmount), so
	-- Money can share one decomposition helper between the icon and the coin
	-- display and the two can never disagree.
	-- Early-out when the resolved icon is unchanged: UpdateIcon queues a
	-- RunNextFrame closure on every call, and a fast-accumulating row (e.g.
	-- money ticking up several times a second) would otherwise queue one
	-- redundant closure per update.
	if element.iconFn then
		local newIcon = element.iconFn(oldAmount)
		if newIcon ~= self.icon then
			self:UpdateIcon(self.key, newIcon, self.quality)
		end
	end
	-- Negative net amounts always shown in red
	if netAmount < 0 then
		r, g, b, a = 1, 0, 0, 0.8
	end
	self.amount = netAmount

	self:UpdateSecondaryText(element.secondaryTextFn)
	self:UpdateItemCount()
	self:ShowText(text, r, g, b, a)
	local amountText = element.amountTextFn and element.amountTextFn(oldAmount) or ""
	self:ShowAmountText(amountText, r or 1, g or 1, b or 1, a or 1)

	-- Primary coin display
	if element.coinDataFn then
		local cg, cs, cc = element.coinDataFn(oldAmount)
		if cg or cs or cc then
			self:UpdateCoinDisplay(cg or 0, cs or 0, cc or 0)
			self:LayoutPrimaryLine()
		else
			self:HideCoinDisplay()
		end
	else
		self:HideCoinDisplay()
	end

	-- Secondary coin display
	if element.secondaryCoinDataFn then
		local sg, ss, sc, satl, ssz, sgt = element.secondaryCoinDataFn(oldAmount)
		if sg or ss or sc or satl then
			self:UpdateSecondaryCoinDisplay(sg or 0, ss or 0, sc or 0, satl, ssz, sgt)
		else
			self:HideSecondaryCoinDisplay()
		end
	else
		self:HideSecondaryCoinDisplay()
	end

	if not G_RLF.DbAccessor:Animations(self.frameType).update.disableHighlight then
		self.HighlightAnimation:Stop()
		self.HighlightAnimation:Play()
	end
	-- Do not restart the exit animation while the row is pinned (user hovering).
	-- PinPosition stops the animation; it will be resumed when the mouse leaves.
	if not self.isPinned and self.ExitAnimation:IsPlaying() then
		self.ExitAnimation:Stop()
		self.ExitAnimation:Play()
		-- An active roll row's bar tracks the roll, not showForSeconds.
		if not self._isLootRollRow then
			self:StartTimerBar()
		end
	end

	self:LogRow(self.logFn, text, false)

	if self.pendingElement ~= nil then
		self:UpdateQuantity(self.pendingElement)
	end
end

--- Anchor this row directly after `prev` in the feed, or to the frame's edge when there is
--- no row before it (the first row sits at the edge the feed grows from).
--- @param frame RLF_LootDisplayFrame
--- @param prev RLF_LootDisplayRow|nil
function LootDisplayRowMixin:AnchorAfter(frame, prev)
	local vertDir, opposite, yOffset = frame.vertDir, frame.opposite, frame.yOffset
	self:PauseGlow()
	self:ClearAllPoints()
	if prev then
		self:SetPoint(vertDir, prev, opposite, 0, yOffset)
		self.anchorPoint = vertDir
		self.opposite = opposite
		self.yOffset = yOffset
		self.anchorTo = prev
		-- Use a gap of 10 levels per row so that a row's child frames
		-- (ItemButton, PrimaryLineLayout, etc.) never collide with an
		-- adjacent row's base level.  WoW auto-raises child frames
		-- above their parent, so with a gap of 1 the children of row N
		-- can overlap with row N-1's backdrop-border level.
		self:SetFrameLevel(prev:GetFrameLevel() - 10)
	else
		self:SetPoint(vertDir, frame, vertDir)
		self.anchorPoint = vertDir
		self.opposite = nil
		self.yOffset = nil
		self.anchorTo = frame
		self:SetFrameLevel(500)
	end
	-- Re-anchoring drops the extra anchor a playing slide-in starts from.
	self:ReapplySlideStart()
	self:ResumeGlow()
end

--- Anchor this row to its place in the chain (below the row before it, or the frame edge).
--- @param frame RLF_LootDisplayFrame
function LootDisplayRowMixin:UpdatePosition(frame)
	self:AnchorAfter(frame, self._prev)
end

--- Re-anchor the row after this one so it follows this row's predecessor instead, ahead of
--- this row leaving the chain.
--- @param frame RLF_LootDisplayFrame
function LootDisplayRowMixin:UpdateNeighborPositions(frame)
	local _next = self._next

	-- Do not disturb a pinned row's anchor.  It is visually fixed; it will
	-- re-anchor itself in ReleasePin → UpdatePosition when the hover ends.
	if _next and not _next.isPinned then
		_next:AnchorAfter(frame, self._prev)
	end
end

function LootDisplayRowMixin:IsFading()
	return self.ExitAnimation:IsPlaying() and not self.ExitAnimation.fadeOut:IsDelaying()
end

function LootDisplayRowMixin:Dump()
	local prevKey, nextKey
	if self._prev then
		prevKey = self._prev.key or "NONE"
	else
		prevKey = "prev nil"
	end

	if self._next then
		nextKey = self._next.key or "NONE"
	else
		nextKey = "next nil"
	end

	return format(
		"{name=%s, key=%s, amount=%s, PrimaryText=%s, _prev.key=%s, _next.key=%s}",
		self:GetDebugName(),
		self.key or "NONE",
		self.amount or "NONE",
		self.PrimaryText:GetText() or "NONE",
		prevKey,
		nextKey
	)
end

function LootDisplayRowMixin:UpdateWithHistoryData(data)
	self:Reset()
	self.isHistoryMode = true
	self.key = data.key
	self.amount = data.amount
	self.link = data.link
	self.quality = data.quality
	self.unit = data.unit

	-- Set secondary text before StyleText/ShowText so layout considers it
	---@type RLF_ConfigStyling
	local stylingDb = G_RLF.DbAccessor:Styling(self.frameType)
	if data.unit and data.secondaryText and stylingDb.enabledSecondaryRowText then
		self.secondaryText = data.secondaryText
	end

	-- Setup tooltip for linkable items (must happen before LayoutPrimaryLine
	-- sizes the ClickableButton, but after self.link is set)
	if data.link then
		self:SetupTooltip(true)
	end

	-- UpdateIcon sets self.icon, which StyleText needs for text positioning
	if data.icon then
		self:UpdateIcon(self.key, data.icon, self.quality)
	end

	self:UpdateStyles()

	-- ShowText sets rawPrimaryText, triggers LayoutPrimaryLine (which positions
	-- the ClickableButton over the text for tooltip interaction), and handles
	-- secondary text layout.
	self:ShowText(data.rowText, unpack(data.textColor))

	-- Restore coin display for money rows (primary coin textures).
	if data.coinData then
		self:UpdateCoinDisplay(data.coinData[1], data.coinData[2], data.coinData[3])
		self:LayoutPrimaryLine()
	end

	-- Restore secondary coin display (vendor/AH price, money total, paragon icon).
	if data.secondaryCoinData then
		self:UpdateSecondaryCoinDisplay(
			data.secondaryCoinData[1],
			data.secondaryCoinData[2],
			data.secondaryCoinData[3],
			data.secondaryCoinData[4],
			data.secondaryCoinData[5],
			data.secondaryCoinData[6]
		)
	end

	-- Apply secondary text color after ShowText (ShowText only shows/hides it)
	if data.unit and data.secondaryText and stylingDb.enabledSecondaryRowText then
		self.SecondaryText:SetTextColor(unpack(data.secondaryTextColor))
	end
end
