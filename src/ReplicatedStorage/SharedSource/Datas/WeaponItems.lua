--[[
	Nightfall Online - Weapon Items
	===============================
	Concrete weapons that can be carried. A weapon item has:
		Type     -> which archetype it is (looked up in WeaponTypes)
		Rarity   -> Common / Uncommon / Rare / Epic / Legendary (colour + drop weight)
		Bonuses  -> flat stat additions on top of the type's levelled stat block

	The total stat block is therefore:

		type stats (scaled by level)  +  this item's Bonuses  (+ any other bonuses)

	Stats are always derived, never stored - the server and the client both run
	this same calculation through Calculator, so the numbers cannot drift.

	An item id is a string key into `WeaponItems.Items`. The player's save holds
	that id in `Equipment.Weapon` ("" = bare hands, no archetype).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RarityData = require(ReplicatedStorage.SharedSource.Datas.RarityData)

local WeaponItems = {}

-- Rarities live in RarityData so weapons, armor and accessories all share the
-- same names, colours and drop weights.
WeaponItems.Rarities = RarityData

--------------------------------------------------------------------------------
-- Items
--------------------------------------------------------------------------------
WeaponItems.Items = {
	----------------------------------------------------------------------------
	-- Common - the starter weapon for each archetype
	----------------------------------------------------------------------------
	RustyGreatsword = {
		Id = "RustyGreatsword", Name = "Rusty Greatsword", Type = "Greatsword", Rarity = "Common",
		Description = "Notched and heavy. It will have to do.",
		Bonuses = { Attack = 2 },
	},
	WatchmansBlade = {
		Id = "WatchmansBlade", Name = "Watchman's Blade & Board", Type = "SwordAndShield", Rarity = "Common",
		Description = "The town guard's issue sword and a dented shield.",
		Bonuses = { Defense = 3 },
	},
	ChippedKatana = {
		Id = "ChippedKatana", Name = "Chipped Katana", Type = "Katana", Rarity = "Common",
		Description = "Still sharp enough to draw first blood.",
		Bonuses = { Attack = 2, Speed = 1 },
	},
	TwinShivs = {
		Id = "TwinShivs", Name = "Twin Shivs", Type = "DualDaggers", Rarity = "Common",
		Description = "A pair of short, quiet blades.",
		Bonuses = { Attack = 1, Speed = 2 },
	},
	FarmhandsScythe = {
		Id = "FarmhandsScythe", Name = "Farmhand's Scythe", Type = "Scythe", Rarity = "Common",
		Description = "Made for wheat. It works on other things.",
		Bonuses = { Attack = 2 },
	},
	AcolyteStaff = {
		Id = "AcolyteStaff", Name = "Acolyte Staff", Type = "Staff", Rarity = "Common",
		Description = "Carried by the temple's novices. It hums when someone nearby is hurt.",
		Bonuses = { Attack = 1, Mana = 8 },
	},
	CrackedWand = {
		Id = "CrackedWand", Name = "Cracked Wand", Type = "Wand", Rarity = "Common",
		Description = "Split down the middle. It still sparks when you insist.",
		Bonuses = { Attack = 2, Mana = 5 },
	},
	HuntersShortbow = {
		Id = "HuntersShortbow", Name = "Hunter's Shortbow", Type = "Bow", Rarity = "Common",
		Description = "Light, quick, and unremarkable.",
		Bonuses = { Attack = 1, Speed = 1 },
	},

	----------------------------------------------------------------------------
	-- Rare - the first real upgrade, intended as a forest boss drop
	----------------------------------------------------------------------------
	DuskforgedClaymore = {
		Id = "DuskforgedClaymore", Name = "Duskforged Claymore", Type = "Greatsword", Rarity = "Rare",
		Description = "Forged under a new moon. Its edge drinks the light.",
		Bonuses = { Attack = 8, Defense = 3 },
	},
	DuskforgedBulwark = {
		Id = "DuskforgedBulwark", Name = "Duskforged Bulwark", Type = "SwordAndShield", Rarity = "Rare",
		Description = "A shield that shrugs off claws and curses alike.",
		Bonuses = { Defense = 8, Health = 25 },
	},
	MoonlitEdge = {
		Id = "MoonlitEdge", Name = "Moonlit Edge", Type = "Katana", Rarity = "Rare",
		Description = "The blade catches moonlight even in a windowless room.",
		Bonuses = { Attack = 7, Speed = 2 },
	},
	NightfangTwins = {
		Id = "NightfangTwins", Name = "Nightfang Twins", Type = "DualDaggers", Rarity = "Rare",
		Description = "Two fangs that hum when they taste blood.",
		Bonuses = { Attack = 6, Speed = 3 },
	},
	GravewardenScythe = {
		Id = "GravewardenScythe", Name = "Gravewarden Scythe", Type = "Scythe", Rarity = "Rare",
		Description = "Carried by whatever guarded the ruins before you came.",
		Bonuses = { Attack = 9 },
	},
	MoonlitSigilStaff = {
		Id = "MoonlitSigilStaff", Name = "Moonlit Sigil Staff", Type = "Staff", Rarity = "Rare",
		Description = "Its sigil rearranges itself when nobody is looking.",
		Bonuses = { Attack = 5, Mana = 30 },
	},
	StarlightWand = {
		Id = "StarlightWand", Name = "Starlight Wand", Type = "Wand", Rarity = "Rare",
		Description = "Its tip holds a single star that never moves.",
		Bonuses = { Attack = 9, Mana = 20 },
	},
	NightstalkerLongbow = {
		Id = "NightstalkerLongbow", Name = "Nightstalker Longbow", Type = "Bow", Rarity = "Rare",
		Description = "Drawn in near silence. Loosed in none.",
		Bonuses = { Attack = 7, Speed = 2 },
	},
}

--------------------------------------------------------------------------------
-- Starter weapon per archetype (granted when the player picks at join)
--------------------------------------------------------------------------------
WeaponItems.StarterByType = {
	Greatsword = "RustyGreatsword",
	SwordAndShield = "WatchmansBlade",
	Katana = "ChippedKatana",
	DualDaggers = "TwinShivs",
	Scythe = "FarmhandsScythe",
	Staff = "AcolyteStaff",
	Wand = "CrackedWand",
	Bow = "HuntersShortbow",
}

--[[ Returns the item definition for an id, or nil if it is unknown. ]]
function WeaponItems.GetItem(itemId)
	if type(itemId) ~= "string" then
		return nil
	end
	return WeaponItems.Items[itemId]
end

return WeaponItems