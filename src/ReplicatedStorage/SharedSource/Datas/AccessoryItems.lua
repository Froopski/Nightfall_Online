--[[
	Nightfall Online - Accessory Items
	==================================
	The Accessory equipment slot. Accessories are the smallest bonuses in the
	game - rings, charms, amulets - and are where you tune a build.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RarityData = require(ReplicatedStorage.SharedSource.Datas.RarityData)

local AccessoryItems = {}

AccessoryItems.Rarities = RarityData

AccessoryItems.Items = {
	----------------------------------------------------------------------------
	-- Common
	----------------------------------------------------------------------------
	CopperRing = {
		Id = "CopperRing", Name = "Copper Ring", Rarity = "Common",
		Description = "Turns your finger green. Doesn't matter at night.",
		Bonuses = { Attack = 1 },
	},
	BoneCharm = {
		Id = "BoneCharm", Name = "Bone Charm", Rarity = "Common",
		Description = "A small charm carved from something's rib.",
		Bonuses = { Health = 12 },
	},

	----------------------------------------------------------------------------
	-- Uncommon
	----------------------------------------------------------------------------
	HuntersPendant = {
		Id = "HuntersPendant", Name = "Hunter's Pendant", Rarity = "Uncommon",
		Description = "Whoever wore it last never came back. Good luck.",
		Bonuses = { Attack = 2, Speed = 1 },
	},
	RunedStones = {
		Id = "RunedStones", Name = "Runed Stones", Rarity = "Uncommon",
		Description = "Three stones in a leather pouch, each faintly warm.",
		Bonuses = { Mana = 15, Defense = 2 },
	},

	----------------------------------------------------------------------------
	-- Rare
	----------------------------------------------------------------------------
	MoonstoneAmulet = {
		Id = "MoonstoneAmulet", Name = "Moonstone Amulet", Rarity = "Rare",
		Description = "It glows brighter the darker the night gets.",
		Bonuses = { Mana = 20, Attack = 4 },
	},
	DuskforgedSignet = {
		Id = "DuskforgedSignet", Name = "Duskforged Signet", Rarity = "Rare",
		Description = "A heavy ring stamped with a moon that has no phase.",
		Bonuses = { Defense = 4, Health = 15 },
	},
}

--[[ Returns the accessory definition for an id, or nil if it is unknown. ]]
function AccessoryItems.GetItem(itemId)
	if type(itemId) ~= "string" then
		return nil
	end
	return AccessoryItems.Items[itemId]
end

return AccessoryItems
