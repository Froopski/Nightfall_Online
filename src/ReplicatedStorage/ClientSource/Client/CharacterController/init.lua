--[[
	Nightfall Online - CharacterController
	======================================
	Client-side mirror of the Character system.

	THERE ARE NO CLASSES: the equipped weapon's TYPE is the player's archetype.
	This controller reads the already-replicated save and derives:
		GetWeaponItemId / GetWeaponItem / GetWeaponType / GetWeaponTypeDefinition
		GetLevel / GetXP / GetXPProgress
		GetStats  (type stats at level + weapon item + armor + accessory)
		GetMoves  (the archetype's four moves, each with an Unlocked flag)

	OWNERSHIP: the server owns the truth. Equipment, Level and XP live in the
	player's save profile and are only ever written by CharacterService. This
	controller never writes to the profile - it READS the replicated table and
	turns it into display values for UI.

	Because the profile table is replicated to the client, every getter here is
	synchronous and non-yielding, so UI can call them on any frame (including
	mid-load, where they return safe defaults).

	STATS ARE NEVER STORED. They are recalculated from (weapon type, level) plus
	the equipment bonuses on every request, so the client's numbers can never
	drift from the server's.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Superbullet = require(ReplicatedStorage.Packages.Superbullet)
local Signal = require(ReplicatedStorage.Packages.Signal)

local ClientTypes = require(ReplicatedStorage.ClientSource.ClientTypes)

---- Shared
local XP = require(ReplicatedStorage.SharedSource.Utilities.Leveling.XP)
local Calculator = require(ReplicatedStorage.SharedSource.Utilities.Stats.Calculator)
local EquipmentBonuses = require(ReplicatedStorage.SharedSource.Utilities.Stats.EquipmentBonuses)
local WeaponItems = require(ReplicatedStorage.SharedSource.Datas.WeaponItems)
local WeaponTypes = require(ReplicatedStorage.SharedSource.Datas.WeaponTypes)

local CharacterController = Superbullet.CreateController({
	Name = "CharacterController",
})

-- Fired whenever the local player's weapon / level / XP / stats change.
-- UI subscribes to this instead of polling the getters every frame.
CharacterController.Changed = Signal.new()

---- Knit Services
local ProfileService: ClientTypes.ProfileService
local CharacterService: ClientTypes.CharacterService

---- Knit Controllers
local DataController: ClientTypes.DataController

---- Internal helpers ----------------------------------------------------

-- The raw replicated save table, or nil until the profile has loaded.
function CharacterController:GetRawData()
	return DataController:GetPlayerData()
end

---- Public read API (all nil-safe, all non-yielding) ---------------------

-- The save's Equipment table, or nil while data is loading.
function CharacterController:GetEquipment()
	local data = self:GetRawData()
	if not data then
		return nil
	end
	return data.Equipment
end

-- string: the equipped weapon item id (e.g. "RustyGreatsword"), "" if empty.
function CharacterController:GetWeaponItemId()
	local equipment = self:GetEquipment()
	if type(equipment) ~= "table" then
		return ""
	end
	return equipment.Weapon or ""
end

-- The equipped weapon's item definition (a WeaponItems entry), or nil.
function CharacterController:GetWeaponItem()
	local itemId = self:GetWeaponItemId()
	if itemId == "" then
		return nil
	end
	return WeaponItems.GetItem(itemId)
end

-- string: the archetype id of the equipped weapon (e.g. "Greatsword"), or ""
-- when the player is bare-handed.
function CharacterController:GetWeaponType()
	local equipment = self:GetEquipment()
	if type(equipment) ~= "table" then
		return ""
	end
	return EquipmentBonuses.GetWeaponTypeId(equipment)
end

-- boolean: true when a real weapon is equipped (so an archetype applies).
function CharacterController:HasWeapon()
	return self:GetWeaponType() ~= ""
end

-- The archetype definition (a WeaponTypes entry: stats, moves, colour), or nil.
function CharacterController:GetWeaponTypeDefinition()
	local weaponType = self:GetWeaponType()
	if weaponType == "" then
		return nil
	end
	local definition = WeaponTypes[weaponType]
	if type(definition) ~= "table" then
		return nil
	end
	return definition
end

-- number: the player's level, defaulting to 1 while data is loading.
function CharacterController:GetLevel()
	local data = self:GetRawData()
	if not data then
		return 1
	end
	return data.Level or 1
end

-- number: XP earned towards the CURRENT level, defaulting to 0.
function CharacterController:GetXP()
	local data = self:GetRawData()
	if not data then
		return 0
	end
	return data.XP or 0
end

--[[ Stat block for the current weapon type + level + equipment, or nil when
	no weapon is equipped. Derived on demand - never read from the save.

	This is the same two-module calculation the server applies to the Humanoid
	(EquipmentBonuses.Compute -> Calculator.Calculate), so the HUD and the body
	can never disagree. ]]
function CharacterController:GetStats()
	local weaponType = self:GetWeaponType()
	if weaponType == "" then
		return nil
	end

	-- Buffs (later phases) plug in here: pass an extra flat table such as
	-- { Attack = 5 } as the second argument to EquipmentBonuses.Compute.
	local bonuses = EquipmentBonuses.Compute(self:GetEquipment())

	return Calculator.Calculate(weaponType, self:GetLevel(), bonuses)
end

-- Convenience accessor for UI, e.g. GetStatValue("MaxHealth") -> number?
function CharacterController:GetStatValue(statName)
	local stats = self:GetStats()
	if not stats then
		return nil
	end
	return stats[statName]
end

-- { Current, Needed, Fraction } - Fraction is 0..1 for the XP bar.
function CharacterController:GetXPProgress()
	return XP.GetProgress(self:GetXP(), self:GetLevel())
end

function CharacterController:GetMaxLevel()
	return XP.MAX_LEVEL
end

--[[ The equipped archetype's move list, or {} when bare-handed.

	Each entry is the shared WeaponTypes row plus an `Unlocked` flag so a move
	bar can grey out moves the player has not reached the level for yet. ]]
function CharacterController:GetMoves()
	local definition = self:GetWeaponTypeDefinition()
	if not definition or type(definition.Moves) ~= "table" then
		return {}
	end

	local level = self:GetLevel()
	local moves = {}
	for _, move in ipairs(definition.Moves) do
		moves[#moves + 1] = {
			Id = move.Id,
			Name = move.Name,
			Description = move.Description,
			Kind = move.Kind,
			Cooldown = move.Cooldown,
			UnlockLevel = move.UnlockLevel,
			Unlocked = level >= (move.UnlockLevel or 1),
		}
	end
	return moves
end

---- Public write API ----------------------------------------------------

--[[ Equip a weapon the player owns. Server-authoritative: the promise resolves
	to (ok: boolean, err: string?). ]]
function CharacterController:EquipWeapon(itemId)
	return CharacterService:EquipWeapon(itemId)
end

--[[ Convenience: equip the starter weapon of an archetype ("Greatsword", ...).
	Used by the join-time select screen; the same server path as EquipWeapon. ]]
function CharacterController:EquipStarter(weaponTypeId)
	local itemId = WeaponItems.StarterByType[weaponTypeId]
	if itemId == nil then
		return nil, "unknown archetype"
	end
	return CharacterService:EquipWeapon(itemId)
end

---- Lifecycle ----------------------------------------------------------

function CharacterController:SuperbulletStart()
	task.spawn(function()
		-- Nothing can be read (or connected) until the profile has arrived.
		DataController:WaitUntilProfileLoaded()

		-- 1. Profile field patches. Only the fields that feed this controller's
		--    getters matter here; everything else is ignored.
		ProfileService.UpdateSpecificData:Connect(function(redirectories, newValue)
			if type(redirectories) ~= "table" then
				return
			end

			local field = redirectories[1]
			if field == "Equipment" or field == "Inventory" or field == "Level" or field == "XP" then
				CharacterController.Changed:Fire()
			end
		end)

		-- 2. Server notifications: level up (stats + XP bar changed).
		CharacterService.LeveledUp:Connect(function(newLevel, weaponTypeId)
			CharacterController.Changed:Fire()
		end)

		-- 3. Server notifications: weapon swapped (archetype, stats and moves
		--    all changed at once).
		CharacterService.WeaponChanged:Connect(function(weaponItemId, weaponTypeId)
			CharacterController.Changed:Fire()
		end)

		-- 4. Push the initial state so any UI that subscribed before the load
		--    finished gets its first refresh.
		CharacterController.Changed:Fire()
	end)
end

function CharacterController:SuperbulletInit()
	---- Knit Services
	ProfileService = Superbullet.GetService("ProfileService")
	CharacterService = Superbullet.GetService("CharacterService")

	---- Knit Controllers
	DataController = Superbullet.GetController("DataController")
end

return CharacterController