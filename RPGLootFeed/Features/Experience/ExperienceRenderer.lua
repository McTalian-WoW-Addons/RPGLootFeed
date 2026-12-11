---@type string, table
local addonName, ns = ...

---@class G_RLF
local G_RLF = ns

local Xp = G_RLF.Experience

local DEFAULT_TEXT_COLOR = { 1, 0, 1, 0.8 }
local DEFAULT_LEVEL_COLOR = { 0.749, 0.737, 0.012, 1 }

--- How Experience events become rows: the amount gained and, on the second line, how far into
--- the level the player is. The player's level goes beside the amount.
---@class RLF_ExperienceRenderer: RLF_Renderer
local ExperienceRenderer = {}

--- Progress through the level as a percentage. Empty when the game gave no progress.
---@param event RLF_PublicLootEvent
---@return string
function ExperienceRenderer.FormatProgress(event)
	local xp = event.experience or {}
	if not xp.current or not xp.max or xp.max <= 0 then
		return ""
	end
	return string.format("%.2f", xp.current / xp.max * 100) .. "%"
end

--- Wrap text in a color, or leave it as it is without one or with no text.
---@param text string
---@param color number[]
---@return string
local function colored(text, color)
	if text == "" then
		return ""
	end
	return G_RLF:RGBAToHexFormat(unpack(color)) .. text .. "|r"
end

---@param event RLF_PublicLootEvent
---@param state RLF_RendererState
---@param frameConfig? RLF_FrameConfig The frame the row is for
---@return RLF_RendererDisplay
function ExperienceRenderer.Render(event, state, frameConfig)
	local config = Xp._settings:In(frameConfig)
	local color = config.experienceTextColor or DEFAULT_TEXT_COLOR
	local total = state.total + event.quantity
	local progress = ExperienceRenderer.FormatProgress(event)

	---@type RLF_RendererDisplay
	local display = {
		text = colored((total < 0 and "-" or "") .. math.abs(total) .. " " .. G_RLF.L["XP"], color),
		secondaryText = progress ~= "" and ("    " .. colored(progress, color)) or "",
		quality = G_RLF.ItemQualEnum.Epic,
	}

	if Xp._settings:ShowsIcon(config) then
		display.icon = G_RLF.DefaultIcons.XP
	end

	return display
end

--- The player's level beside the amount, with the frame's color and wrap character.
---@param event RLF_PublicLootEvent
---@param _ RLF_RendererState
---@param frameConfig? RLF_FrameConfig
---@return number?, RLF_ItemCountOptions?
function ExperienceRenderer.ItemCount(event, _, frameConfig)
	local config = Xp._settings:In(frameConfig)
	if not config.showCurrentLevel then
		return nil
	end
	local level = event.experience and event.experience.level
	return level,
		{
			color = G_RLF:RGBAToHexFormat(unpack(config.currentLevelColor or DEFAULT_LEVEL_COLOR)),
			wrapChar = config.currentLevelTextWrapChar,
		}
end

G_RLF.PublicAPI.RegisterRenderer(Xp.moduleName, ExperienceRenderer)

G_RLF.ExperienceRenderer = ExperienceRenderer

return ExperienceRenderer
