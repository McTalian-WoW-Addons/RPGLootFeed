---@type string, table
local addonName, ns = ...

---@class G_RLF
local G_RLF = ns

--- RLF SoundService — shared sound playback for all feature modules.
---
--- Encapsulates PlaySoundFile + logging so features don't repeat the
--- "willPlay check → LogWarn" pattern.  Registered in the DI container
--- so tests can inject a mock sound service.
---@class RLF_SoundService
G_RLF.SoundService = {}

--- Play a sound file and log failures.
---@param soundPath string  Path to the sound file (e.g. "Interface\\Sounds\\Custom.ogg")
---@return boolean true if the sound was queued successfully
function G_RLF.SoundService:PlaySound(soundPath)
	if not soundPath or soundPath == "" then
		return false
	end
	local willPlay, handle = PlaySoundFile(soundPath)
	if not willPlay then
		G_RLF:LogWarn("Failed to play sound " .. soundPath, addonName, "SoundService")
	end
	return willPlay
end

--- Mute or unmute the game's own money pickup sounds, so the override sound can replace them.
---@param muted boolean
function G_RLF.SoundService:SetMoneyLootGameSoundsMuted(muted)
	for _, soundFile in ipairs(G_RLF.MoneyLootGameSounds) do
		if muted then
			MuteSoundFile(soundFile)
		else
			UnmuteSoundFile(soundFile)
		end
	end
end

-- ── Muting the game's coin sounds only while looting ─────────────────────────
--
-- The coin sounds are shared: the auction house and the WoW Token confirmation play the same
-- file, and a muted file is muted for every caller. So the override mutes them only while a
-- loot window is open, and for a short tail after it closes, when money is taken. Everything
-- else that makes a coin sound keeps it.

--- How long after the loot window closes the coin sounds stay muted. The sound can lag the
--- window by a moment, and the money event can arrive just after it.
G_RLF.MONEY_LOOT_MUTE_TAIL_SECONDS = 1.0

local moneyMuted = false
local moneyMuteGeneration = 0

--- A loot window opened (or is about to): mute the coin sounds, and cancel a pending release.
function G_RLF.SoundService:BeginMoneyLootMute()
	moneyMuteGeneration = moneyMuteGeneration + 1
	if not moneyMuted then
		moneyMuted = true
		self:SetMoneyLootGameSoundsMuted(true)
	end
end

--- The loot window closed: keep the coin sounds muted for the tail, then release them,
--- unless another loot window has opened in the meantime.
function G_RLF.SoundService:EndMoneyLootMute()
	if not moneyMuted then
		return
	end
	local generation = moneyMuteGeneration
	C_Timer.After(G_RLF.MONEY_LOOT_MUTE_TAIL_SECONDS, function()
		if generation == moneyMuteGeneration then
			self:ReleaseMoneyLootMute()
		end
	end)
end

--- Unmute the coin sounds now, and forget any pending release. Also clears a mute left over
--- from an earlier version, which muted them for the whole session: a muted file stays muted
--- across /reload, so login always starts from unmuted.
function G_RLF.SoundService:ReleaseMoneyLootMute()
	moneyMuteGeneration = moneyMuteGeneration + 1
	moneyMuted = false
	self:SetMoneyLootGameSoundsMuted(false)
end

-- ── Self-register in DI container ─────────────────────────────────────────────
if G_RLF.DI then
	G_RLF.DI:Register("SoundService", G_RLF.SoundService)
end

return {}
