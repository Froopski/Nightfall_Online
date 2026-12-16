--[[
	CharacterService - Accessor
	===========================
	Read-only view of the Character save data. Nothing here writes, yields or
	waits.

	READS GO THROUGH ProfileService.Profiles[player] (NOT :GetProfile()), which
	is a plain table lookup: it is nil while the profile is loading and after the
	session ends. Every getter here therefore returns a safe DEFAULT instead of
	erroring, so callers on a hot path (combat, respawn, spawners) can never be
	stalled by a player whose data is still in flight.

	There are no classes: the equipped weapon's TYPE is the player's archetype.
	Stats are never stored - GetStatBlock recalculates them from the shared
	Calculator plus EquipmentBonuses (weapon item + armor + accessory), so this
	component can never disagree with the client.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Superbullet = require(ReplicatedStorage.Packages.Superbullet)

local ServerTypes = require(ServerScriptService.ServerSource.ServerTypes)

---- Shared
local XP = require(ReplicatedStorage.SharedSource.Utilities.Leveling.XP)
local Calculator = require(ReplicatedStorage.SharedSource.Utilities.Stats.Calculator)
local EquipmentBonuses = require(ReplicatedStorage.SharedSource.Utilities.Stats.EquipmentBonuses)

local module = {}

---- Datas

-- Returned while the profile is not readable.
local DEFAULT_WEAPON = ""
local DEFAULT_LEVEL = 1
local DEFAULT_XP = 0

---- Superbullet Services
local ProfileService: ServerTypes.ProfileService

---- Internal helpers -----------------------------------------------------

-- The loaded save table, or nil while the profile is loading / after it ends.
local function getData(player)
	if player == nil then
		return nil
	end

	-- Profiles[player] is set by ProfileService right before it fires
	-- ProfileLoaded, so this is a reliable "is the save ready" check.
	local profile = ProfileService.Profiles[player]
	if profile == nil then
		return nil
	end

	return profile.Data
end

---- Read API ------------------------------------------------------------

--[[ The raw save table, or nil while the profile is loading / after it ends.
	Exposed so other components (StarterLoadout, WeaponEquip) can read the
	inventory without going through ProfileService:GetProfile (which yields). ]]
function module.GetData(player)
	return getData(player)
end

-- The save's Equipment table, or nil while the profile is loading.
function module.GetEquipment(player)
	local data = getData(player)
	if data == nil then
		return nil
	end
	return data.Equipment
end

-- string: the equipped weapon item id (e.g. "RustyGreatsword"), "" if empty.
function module.GetWeaponItemId(player)
	local equipment = module.GetEquipment(player)
	if type(equipment) ~= "table" then
		return DEFAULT_WEAPON
	end
	return equipment.Weapon or DEFAULT_WEAPON
end

-- string: the archetype id of the equipped weapon (e.g. "Greatsword"), or ""
-- when the player is bare-handed / holding an unknown item.
function module.GetWeaponType(player)
	local equipment = module.GetEquipment(player)
	if type(equipment) ~= "table" then
		return ""
	end
	return EquipmentBonuses.GetWeaponTypeId(equipment)
end

-- boolean: true when a real weapon is equipped (so the player has an archetype).
function module.HasWeapon(player)
	return module.GetWeaponType(player) ~= ""
end

-- number: the player's level, 1 before any XP is earned.
function module.GetLevel(player)
	local data = getData(player)
	if data == nil then
		return DEFAULT_LEVEL
	end
	return data.Level or DEFAULT_LEVEL
end

-- number: XP earned towards the CURRENT level (not lifetime XP).
function module.GetXP(player)
	local data = getData(player)
	if data == nil then
		return DEFAULT_XP
	end
	return data.XP or DEFAULT_XP
end

--[[ The flat stat bonuses from the equipped weapon item + armor + accessory.
	`extraBonuses` is optional (buffs in later phases) and is merged on top. ]]
function module.GetEquipmentBonuses(player, extraBonuses)
	local equipment = module.GetEquipment(player)
	if type(equipment) ~= "table" then
		return {}
	end
	return EquipmentBonuses.Compute(equipment, extraBonuses)
end

--[[ { MaxHealth, MaxMana, Attack, Defense, Speed } or nil.

	Total = weapon type stats scaled by level + weapon item + armor + accessory.
	Returns nil when no weapon is equipped: there is no archetype to derive, so
	the Humanoid stays on Roblox defaults until a weapon is equipped.
	The numbers are RAW (fractional) - see Calculator.Calculate. ]]
function module.GetStatBlock(player, extraBonuses)
	local weaponType = module.GetWeaponType(player)
	if weaponType == "" then
		return nil
	end

	local bonuses = module.GetEquipmentBonuses(player, extraBonuses)

	return Calculator.Calculate(weaponType, module.GetLevel(player), bonuses)
end

--[[ { Current, Needed, Fraction } for the XP bar, or nil while the profile is
	not loaded (the caller genuinely does not know the progress yet). ]]
function module.GetXPProgress(player)
	if getData(player) == nil then
		return nil
	end

	return XP.GetProgress(module.GetXP(player), module.GetLevel(player))
end

-- number: the level cap, straight from the shared XP curve.
function module.GetMaxLevel()
	return XP.MAX_LEVEL
end

function module.Init()
	---- Superbullet Services
	ProfileService = Superbullet.GetService("ProfileService")
end

return module