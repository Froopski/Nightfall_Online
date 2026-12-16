--[[
	Nightfall Online - Weapon Models
	================================
	Maps a weapon archetype to the Tool that gets shown in the player's hand.

	The Tools themselves live in ReplicatedStorage.Assets.Weapons, one per
	archetype (a Tool with a Handle part plus the welded weapon parts). This
	module only says WHICH Tool an archetype uses, so a later phase can give
	specific items their own model without touching any code.

		WeaponModels.Tools   archetype id -> Tool name in the Weapons folder
		WeaponModels.ByItem  weapon item id -> Tool name (overrides the above)

	Example of the override: when the Duskforged Claymore gets its own model,
	add

		DuskforgedClaymore = "DuskforgedClaymore",

	to ByItem and it will be shown instead of the shared Greatsword model.

	Shared by server and client (the client only reads it for display data;
	the actual equipping happens on the server in WeaponVisual).
]]

local WeaponModels = {}

-- Folder under ReplicatedStorage that holds the Tool templates.
WeaponModels.FOLDER_NAME = "Assets"

WeaponModels.Tools = {
	Greatsword = "Greatsword",
	SwordAndShield = "SwordAndShield",
	Katana = "Katana",
	DualDaggers = "DualDaggers",
	Scythe = "Scythe",
	Wand = "Wand",
	Staff = "Staff",
	Bow = "Bow",
}

-- Per-item model overrides. Empty for now: every weapon of an archetype shares
-- that archetype's model.
WeaponModels.ByItem = {}

--[[ Off-hand models: some archetypes hold a SECOND item in the other hand.

	The off-hand item cannot live inside the Tool: Roblox welds a Tool to ONE
	hand only, so anything else in it just floats beside the weapon in that same
	hand. WeaponVisual therefore welds the off-hand model to the character's
	left hand itself.

	archetype id -> model name in the Weapons folder ]]
WeaponModels.Offhand = {
	SwordAndShield = "Shield",
	Wand = "Tome",
}

--[[ Returns the name of the Tool to show, or nil when this archetype has no
	model yet.

	Order of preference:
	  1. a per-item model (ByItem)
	  2. the archetype's shared model (Tools)

	@param weaponItemId string? -- e.g. "RustyGreatsword"
	@param weaponTypeId string? -- e.g. "Greatsword"
	@return string? ]]
function WeaponModels.GetToolName(weaponItemId, weaponTypeId)
	if type(weaponItemId) == "string" and weaponItemId ~= "" then
		local byItem = WeaponModels.ByItem[weaponItemId]
		if byItem ~= nil then
			return byItem
		end
	end

	if type(weaponTypeId) == "string" and weaponTypeId ~= "" then
		local byType = WeaponModels.Tools[weaponTypeId]
		if byType ~= nil then
			return byType
		end
	end

	return nil
end

--[[ The model name of the off-hand item for `weaponTypeId` (e.g. the shield for
	SwordAndShield), or nil when that archetype has no off-hand item. ]]
function WeaponModels.GetOffhandName(weaponTypeId)
	if type(weaponTypeId) ~= "string" then
		return nil
	end
	return WeaponModels.Offhand[weaponTypeId]
end

return WeaponModels
