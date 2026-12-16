--[[
	CharacterService - XPHandler
	============================
	The one place XP is ever awarded.

	Stored XP is always "towards the CURRENT level", so GrantXP keeps consuming
	the XP bar (level, xp) -> (level + 1, xp - needed) until the award runs out
	or the level cap is reached. Everything it needs about the curve comes from
	the shared XP utility, which the client's XP bar reads too.

	Nothing here yields: the reads come from the Accessor (plain table lookups),
	the writes from the Mutator, and the only side effects are a client signal
	plus re-applying the character's stats.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Superbullet = require(ReplicatedStorage.Packages.Superbullet)

local ServerTypes = require(ServerScriptService.ServerSource.ServerTypes)

---- Shared
local XP = require(ReplicatedStorage.SharedSource.Utilities.Leveling.XP)

local module = {}

---- Datas

-- Hard ceiling for a single award. One kill or one quest turn-in should never
-- move a player more than this, so a buggy or hostile caller cannot hand out a
-- whole game's worth of progression in one call.
local MAX_GRANT = 1_000_000

---- Superbullet Services
local CharacterService: ServerTypes.CharacterService

---- Components
local Accessor
local Mutator
local PlayerSetup

---- Internal helpers -----------------------------------------------------

--[[ Rejects anything that is not a usable positive number.

	NaN (0/0) and +/-inf would poison the level loop, so they are refused
	explicitly instead of being clamped into something that looks fine. ]]
local function isValidAmount(amount)
	if type(amount) ~= "number" then
		return false
	end
	if amount ~= amount then -- NaN
		return false
	end
	if amount == math.huge or amount == -math.huge then
		return false
	end
	return amount > 0
end

---- Awarding ------------------------------------------------------------

--[[ Awards `amount` XP to `player` and applies every level up that results.

	`reason` is only for logging/tuning (e.g. "MonsterKill", "QuestComplete").

	Returns the number of levels gained (0 = no level up, rejected, or capped).
	Safe to call repeatedly and never yields. ]]
function module.GrantXP(player, amount, reason)
	-- 1. Validate the award. XP decides progression, so a bad value is rejected
	--    loudly rather than silently turned into something plausible.
	if not isValidAmount(amount) then
		warn("[CharacterService] GrantXP ignored, bad amount:", tostring(amount), "reason:", tostring(reason))
		return 0
	end

	amount = math.min(math.floor(amount), MAX_GRANT)
	if amount <= 0 then
		return 0
	end

	-- 2. Snapshot the current progression (no yields - Accessor only reads).
	local level = Accessor.GetLevel(player)
	local xp = Accessor.GetXP(player)

	-- 3. Already capped: drop the award instead of banking dead XP that could
	--    never be spent.
	if level >= XP.MAX_LEVEL then
		return 0
	end

	-- The archetype id of the equipped weapon, carried by the LeveledUp signal
	-- (fire(player, newLevel, equippedType)). "" when the player is bare-handed.
	local equippedType = Accessor.GetWeaponType(player)
	local levelsGained = 0

	-- 4. Level-up loop. `xp` is always relative to the level being left, so
	--    each iteration subtracts exactly the cost of that level.
	xp += amount
	while level < XP.MAX_LEVEL do
		local needed = XP.GetXPForLevel(level)
		if needed <= 0 or xp < needed then
			-- needed <= 0 means the curve has no further levels (max level):
			-- stop instead of looping forever.
			break
		end

		xp -= needed
		level += 1
		levelsGained += 1
	end

	if level >= XP.MAX_LEVEL then
		-- At the cap, do not carry leftover XP: there is no level 51 to spend
		-- it on, and the XP bar shows a full bar at max level.
		xp = 0
	end

	-- 5. Persist level + XP as a pair, in one call.
	--    The write is the point of no return: if the profile is gone (the player
	--    left while the award was in flight) nothing was stored, so the caller
	--    must not be told XP was granted. Bail out BEFORE any side effect, so a
	--    level-up is never announced to a client for data that was not saved.
	if not Mutator.SetLevelAndXP(player, level, xp) then
		return 0
	end

	-- 6. Level up side effects: tell the client (HUD / XP bar) and re-apply the
	--    stat block so the new MaxHealth / WalkSpeed land on the living
	--    character immediately (and heal to full) instead of at the next
	--    respawn.
	if levelsGained > 0 then
		CharacterService.Client.LeveledUp:Fire(player, level, equippedType)
		PlayerSetup.ApplyStats(player)
	end

	return levelsGained
end

function module.Init()
	---- Superbullet Services
	CharacterService = Superbullet.GetService("CharacterService")

	---- Components
	-- The framework fills in Accessor / Mutator / Components before any
	-- component Init() runs, so these references are already available.
	Accessor = CharacterService.Accessor
	Mutator = CharacterService.Mutator
	PlayerSetup = CharacterService.Components["PlayerSetup"]
end

return module
