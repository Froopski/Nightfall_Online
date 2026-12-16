--[[
	Nightfall Online - Stat Calculator
	==================================
	Turns (weaponTypeId, level) into the final stat block.

		stat = type BaseStats[k] + type GrowthPerLevel[k] * (level - 1) + bonuses[k]

	There are no classes: the equipped weapon's TYPE is the archetype
	(see Datas/WeaponTypes). `bonuses` is the flat total from the equipped
	weapon item + armor + accessory (see Utilities/Stats/EquipmentBonuses).

	The client uses this for display; the server uses it for the real values,
	so the two always agree.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local WeaponTypes = require(ReplicatedStorage.SharedSource.Datas.WeaponTypes)

local Calculator = {}

-- The stat keys that exist on every stat block.
Calculator.STAT_KEYS = { "MaxHealth", "MaxMana", "Attack", "Defense", "Speed" }

-- Maps our stat names to the keys used in WeaponTypes.
local CLASS_KEY = {
	MaxHealth = "Health",
	MaxMana = "Mana",
	Attack = "Attack",
	Defense = "Defense",
	Speed = "Speed",
}

--[[ True when `weaponTypeId` names a real weapon type.
	Used by both the server (authority) and the client (UI) so the whitelist
	can never drift apart. `WeaponTypes.Order` is NOT a weapon type. ]]
function Calculator.IsValidWeaponType(weaponTypeId)
	if type(weaponTypeId) ~= "string" then
		return false
	end
	local definition = WeaponTypes[weaponTypeId]
	return type(definition) == "table" and definition.BaseStats ~= nil
end

-- Backwards-compatible alias: the old name from when archetypes were classes.
Calculator.IsValidClass = Calculator.IsValidWeaponType

--[[ Returns the final stat block for (weaponTypeId, level):
		{ MaxHealth, MaxMana, Attack, Defense, Speed }
	or nil when `weaponTypeId` is not a real weapon type.

	`bonuses` is the flat total from the equipped weapon item + armor +
	accessory (build it with EquipmentBonuses.Compute).

	Values are RAW (fractional) - callers that write them onto a Humanoid
	must floor/round them first. ]]
function Calculator.Calculate(weaponTypeId, level, bonuses)
	if not Calculator.IsValidWeaponType(weaponTypeId) then
		return nil
	end

	local definition = WeaponTypes[weaponTypeId]
	level = math.max(1, math.floor(level or 1))

	local statBlock = {}
	for _, statName in ipairs(Calculator.STAT_KEYS) do
		local key = CLASS_KEY[statName]
		local base = definition.BaseStats[key] or 0
		local growth = definition.GrowthPerLevel[key] or 0
		local bonus = 0

		if bonuses ~= nil then
			bonus = tonumber(bonuses[statName]) or 0
		end

		statBlock[statName] = base + growth * (level - 1) + bonus
	end

	return statBlock
end

return Calculator
