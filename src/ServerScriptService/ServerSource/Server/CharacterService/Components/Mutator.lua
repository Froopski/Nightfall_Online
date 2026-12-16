--[[
	CharacterService - Mutator
	==========================
	The only place Character save data is written.

	Every write goes through ProfileService:ChangeData(player, {path}, value),
	which both stores the value in the profile and fires the replication signal
	the client's DataController listens to. Nothing here writes to
	profile.Data directly - that would skip replication.

	Only scalars (Weapon / Level / XP) are written here - never a nested table,
	so there is no risk of mutating one in place by accident.

	Each function returns true when the value was persisted and false when the
	profile was missing (the caller can then decide what to do).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Superbullet = require(ReplicatedStorage.Packages.Superbullet)

local ServerTypes = require(ServerScriptService.ServerSource.ServerTypes)

local module = {}

---- Superbullet Services
local ProfileService: ServerTypes.ProfileService

---- Internal helpers -----------------------------------------------------

--[[ A write is only safe once the profile exists.

	ProfileService:ChangeData internally calls :GetProfile(), which POLLS
	(task.wait loop) while the profile is missing - calling it before the save
	has loaded would silently yield our caller. Checking Profiles[player] first
	keeps this component fully non-yielding. ]]
local function hasProfile(player)
	if player == nil then
		return false
	end
	return ProfileService.Profiles[player] ~= nil
end

---- Write API -----------------------------------------------------------

--[[ Persists the equipped weapon item id (Equipment.Weapon).

	The "must be owned" rule lives in WeaponEquip, not here - this is the raw
	write. WeaponEquip re-applies the stat block after calling this, so the
	Humanoid follows the new archetype immediately. ]]
function module.SetWeapon(player, itemId)
	if not hasProfile(player) then
		warn("[CharacterService] SetWeapon: no profile loaded for", player)
		return false
	end

	-- Nested path: Equipment is a table in ProfileTemplate, so ChangeData can
	-- walk into it. The value itself is a plain string (a scalar).
	ProfileService:ChangeData(player, { "Equipment", "Weapon" }, itemId)
	return true
end

-- Persists the player's level.
function module.SetLevel(player, level)
	if not hasProfile(player) then
		warn("[CharacterService] SetLevel: no profile loaded for", player)
		return false
	end

	ProfileService:ChangeData(player, { "Level" }, level)
	return true
end

-- Persists the XP earned towards the current level.
function module.SetXP(player, xp)
	if not hasProfile(player) then
		warn("[CharacterService] SetXP: no profile loaded for", player)
		return false
	end

	ProfileService:ChangeData(player, { "XP" }, xp)
	return true
end

--[[ Persists level and XP together.

	A level up changes both values at once, so XPHandler saves them as a pair
	rather than leaving a frame where the new level is stored with the old XP
	(or the other way round). ]]
function module.SetLevelAndXP(player, level, xp)
	if not hasProfile(player) then
		warn("[CharacterService] SetLevelAndXP: no profile loaded for", player)
		return false
	end

	ProfileService:ChangeData(player, { "Level" }, level)
	ProfileService:ChangeData(player, { "XP" }, xp)
	return true
end

function module.Init()
	---- Superbullet Services
	ProfileService = Superbullet.GetService("ProfileService")
end

return module
