--[[
	Nightfall Online - Item Rarities
	================================
	Shared by every item table (weapons, armor, accessories).

	Weight is the relative drop chance used by the loot roller (Phase 3):
	a Common rolls 100 vs a Legendary's 1, so roughly 1 in 150 drops is legendary.

	Color is what UI uses for borders / names / card tints.
]]

local RarityData = {
	Common = { Name = "Common", Weight = 100, Color = Color3.fromRGB(154, 160, 172) },
	Uncommon = { Name = "Uncommon", Weight = 40, Color = Color3.fromRGB(76, 175, 80) },
	Rare = { Name = "Rare", Weight = 12, Color = Color3.fromRGB(63, 140, 255) },
	Epic = { Name = "Epic", Weight = 4, Color = Color3.fromRGB(164, 92, 255) },
	Legendary = { Name = "Legendary", Weight = 1, Color = Color3.fromRGB(255, 179, 0) },
}

-- Display order, worst to best.
RarityData.Order = { "Common", "Uncommon", "Rare", "Epic", "Legendary" }

return RarityData
