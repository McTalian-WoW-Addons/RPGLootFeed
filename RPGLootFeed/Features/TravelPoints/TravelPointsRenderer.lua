---@type string, table
local addonName, ns = ...

---@class G_RLF
local G_RLF = ns

local TravelPoints = G_RLF.TravelPoints

local DEFAULT_TEXT_COLOR = { 1, 0.988, 0.498, 1 }

--- How Traveler's Log events become rows: the points earned, and on the second line the
--- progress toward the month's goal. The frame's text color applies to both.
---@class RLF_TravelPointsRenderer: RLF_Renderer
local TravelPointsRenderer = {}

---@param event RLF_PublicLootEvent
---@param state RLF_RendererState
---@param frameConfig? RLF_FrameConfig The frame the row is for
---@return RLF_RendererDisplay
function TravelPointsRenderer.Render(event, state, frameConfig)
	local config = TravelPoints._settings:In(frameConfig)
	local color = config.textColor or DEFAULT_TEXT_COLOR
	local total = state.total + event.quantity
	local travel = event.travelPoints or {}

	local secondaryText = ""
	if travel.progress and travel.progressMax then
		secondaryText = "    "
			.. G_RLF:RGBAToHexFormat(unpack(color))
			.. travel.progress
			.. "/"
			.. travel.progressMax
			.. "|r"
	end

	---@type RLF_RendererDisplay
	local display = {
		text = TravelPoints.travelPointsApi.GetMonthlyActivitiesPointsLabel() .. " + " .. total,
		secondaryText = secondaryText,
		color = color,
		quality = G_RLF.ItemQualEnum.Common,
	}

	if TravelPoints._settings:ShowsIcon(config) then
		display.icon = G_RLF.DefaultIcons.TRAVELPOINTS
	end

	return display
end

G_RLF.PublicAPI.RegisterRenderer(TravelPoints.moduleName, TravelPointsRenderer)

G_RLF.TravelPointsRenderer = TravelPointsRenderer

return TravelPointsRenderer
