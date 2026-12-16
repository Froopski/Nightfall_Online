--[[
	Nightfall Online - Armor Items
	==============================
	The Armor equipment slot. Armor adds flat stat bonuses on top of the weapon
	type's levelled stats (see Utilities/Stats/EquipmentBonuses).

	No archetype restrictions: any weapon type can wear any armor.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RarityData = require(ReplicatedStorage.SharedSource.Datas.RarityData)

local ArmorItems = {}

-- Kept for convenience so callers can colour a name without a second require.
ArmorItems.Rarities = RarityData

ArmorItems.Items = {
	----------------------------------------------------------------------------
	-- Common - starter / first drops
	----------------------------------------------------------------------------
	WornLeatherVest = {
		Id = "WornLeatherVest", Name = "Worn Leather Vest", Rarity = "Common",
		Description = "Cracked at the seams, but it turns a claw or two.",
		Bonuses = { Defense = 3 },
	},
	TravelersCloak = {
		Id = "TravelersCloak", Name = "Traveler's Cloak", Rarity = "Common",
		Description = "Light enough to run in. That is most of its value.",
		Bonuses = { Defense = 1, Speed = 1 },
	},

	----------------------------------------------------------------------------
	-- Uncommon
	----------------------------------------------------------------------------
	IronChainmail = {
		Id = "IronChainmail", Name = "Iron Chainmail", Rarity = "Uncommon",
		Description = "Town guard issue. Heavy, honest, and loud.",
		Bonuses = { Defense = 6, Health = 10 },
	},
	StalkersJerkin = {
		Id = "StalkersJerkin", Name = "Stalker's Jerkin", Rarity = "Uncommon",
		Description = "Dark cloth with quiet stitching - built for movement.",
		Bonuses = { Defense = 3, Speed = 2 },
	},

	----------------------------------------------------------------------------
	-- Rare
	----------------------------------------------------------------------------
	DuskforgedPlate = {
		Id = "DuskforgedPlate", Name = "Duskforged Plate", Rarity = "Rare",
		Description = "Blackened plate that drinks the moonlight.",
		Bonuses = { Defense = 10, Health = 30 },
	},
	MoonweaveRobe = {
		Id = "MoonweaveRobe", Name = "Moonweave Robe", Rarity = "Rare",
		Description = "Woven from something that was never quite thread.",
		Bonuses = { Defense = 4, Mana = 25, Attack = 2 },
	},
}

--[[ Returns the armor definition for an id, or nil if it is unknown. ]]
function ArmorItems.GetItem(itemId)
	if type(itemId) ~= "string" then
		return nil
	end
	return ArmorItems.Items[itemId]
end

return ArmorItems