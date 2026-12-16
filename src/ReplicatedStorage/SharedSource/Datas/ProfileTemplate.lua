--[[
	Nightfall Online - Player Data Schema
	======================================
	This is the DEFAULT data every new player starts with. ProfileStore's
	`:Reconcile()` copies any missing field from here into an existing profile,
	so new fields added later will automatically appear for old saves.

	RULES:
	- Always write through ProfileService:ChangeData(player, {path}, value).
	- Nested tables MUST exist here, or ChangeData will error on that path.
	- Keep tables you modify (arrays) replaced with a fresh reference
	  (table.clone) so the client receives the update.
	- There is NO 'Class' field. The weapon in Equipment.Weapon is the
	  player's archetype: its Type in Datas/WeaponTypes sets the stats and
	  the moves, so swapping weapons swaps the archetype.
	- StarterKitGranted flips to true once the starter weapons have been added
	  to Inventory (see CharacterService/Components/Others/StarterLoadout).
]]

local ProfileTemplate = {
	-- Bump when the schema changes in a way that needs a migration.
	Version = 1,

	---- Character ----------------------------------------------------------
	Level = 1,
	XP = 0, -- XP earned towards the CURRENT level

	-- True once the starter weapons have entered the inventory (one-time).
	StarterKitGranted = false,

	---- Inventory / Equipment ------------------------------------------
	-- Slots hold one entry per stack: { Id = string, Qty = number }.
	Inventory = {
		Capacity = 24,
		-- Each entry: { Id = string, Qty = number }
		Slots = {},
	},

	Equipment = {
		-- The equipped weapon item id. Its Type (WeaponTypes) IS the player's
		-- archetype; "" means bare-handed (Roblox default stats, no moves).
		Weapon = "",
		Armor = "",
		Accessory = "",
	},

	---- Quests (used from Phase 5) -----------------------------------------
	Quests = {
		-- [questId] = { Progress = number, Step = number }
		Active = {},
		-- [questId] = true
		Completed = {},
	},

	---- World -------------------------------------------------------------
	-- [zoneId] = true - used by "explore" quests
	Explored = {},

	---- Lifetime statistics ------------------------------------------------
	Stats = {
		MonstersKilled = 0,
		Deaths = 0,
		PlayTime = 0, -- seconds
	},
}

return ProfileTemplate
