--[[
	Nightfall Online - Equipment Bonuses
	====================================
	Where a player's stat block actually comes from:

		stat = weapon-type stats (scaled by level)   <- Calculator.Calculate
		     + weapon item bonuses                  <- Equipment.Weapon
		     + armor bonuses                        <- Equipment.Armor
		     + accessory bonuses                    <- Equipment.Accessory

	This module produces that flat "bonuses" table. Calculator.Calculate then
	adds it to the levelled archetype stats.

	Shared by server and client: the server applies the result to the Humanoid,
	the client shows it in the HUD - same numbers, same module, no drift.

	Every entry is defensive about its input: unknown / empty / malformed ids are
	ignored rather than erroring, so a hand-edited save can never crash a join.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local WeaponItems = require(ReplicatedStorage.SharedSource.Datas.WeaponItems)
local ArmorItems = require(ReplicatedStorage.SharedSource.Datas.ArmorItems)
local AccessoryItems = require(ReplicatedStorage.SharedSource.Datas.AccessoryItems)

local EquipmentBonuses = {}

-- Each equipment slot maps to the item table that owns it.
local SLOT_TABLES = {
	Weapon = WeaponItems,
	Armor = ArmorItems,
	Accessory = AccessoryItems,
}

--[[ Sums the Bonuses of every equipped item into one flat table:
		{ MaxHealth?, MaxMana?, Attack?, Defense?, Speed? }
	Only stats that actually appear are present in the result.

	@param equipment table? -- the save's Equipment table, e.g.
		{ Weapon = "RustyGreatsword", Armor = "", Accessory = "CopperRing" }
	@param extra table? -- optional extra flat bonuses (buffs, later phases),
		e.g. { Attack = 5 }. Copied first, so the caller's table is untouched. ]]
function EquipmentBonuses.Compute(equipment, extra)
	local bonuses = {}

	-- Extra (buff) bonuses first, so equipment adds on top of them.
	if type(extra) == "table" then
		for statName, value in pairs(extra) do
			if type(value) == "number" then
				bonuses[statName] = value
			end
		end
	end

	if type(equipment) ~= "table" then
		return bonuses
	end

	for slot, items in pairs(SLOT_TABLES) do
		local itemId = equipment[slot]
		if type(itemId) == "string" and itemId ~= "" then
			local item = items.GetItem(itemId)
			if item and type(item.Bonuses) == "table" then
				for statName, value in pairs(item.Bonuses) do
					if type(value) == "number" then
						bonuses[statName] = (bonuses[statName] or 0) + value
					end
				end
			end
		end
	end

	return bonuses
end

--[[ The weapon TYPE currently equipped (e.g. "Greatsword"), or "" when the
	player is bare-handed / holding an unknown item.

	This is what replaced the old "class": the weapon in your hand IS your
	archetype. ]]
function EquipmentBonuses.GetWeaponTypeId(equipment)
	if type(equipment) ~= "table" then
		return ""
	end

	local itemId = equipment.Weapon
	if type(itemId) ~= "string" or itemId == "" then
		return ""
	end

	local item = WeaponItems.GetItem(itemId)
	if not item then
		return ""
	end

	return item.Type or ""
end

--[[ The equipped weapon item definition, or nil. Used for names and rarity. ]]
function EquipmentBonuses.GetWeaponItem(equipment)
	if type(equipment) ~= "table" then
		return nil
	end
	return WeaponItems.GetItem(equipment.Weapon)
end

return EquipmentBonuses
