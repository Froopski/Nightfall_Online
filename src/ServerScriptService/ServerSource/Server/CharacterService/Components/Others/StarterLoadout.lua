--[[
	CharacterService - StarterLoadout
	=================================
	Gives every new save one starter weapon of each archetype, exactly once.

	Why all eight: being able to swap archetypes freely is the whole point of a
	weapon-based class system - and a player who does not hold a weapon of some
	type can never try that type. So the starter set (WeaponItems.StarterByType)
	goes into the inventory on the first join, and the select screen simply equips
	one of them.

	There is no class pick: every player is handed one starter of each archetype
	and starts holding a default one (DEFAULT_TYPE). Swapping afterwards is just
	EquipWeapon with another owned weapon.

	The write replaces the whole Slots array with a fresh table: ChangeData only
	replicates a replaced reference, never an in-place table.insert.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Superbullet = require(ReplicatedStorage.Packages.Superbullet)

local ServerTypes = require(ServerScriptService.ServerSource.ServerTypes)

---- Shared
local WeaponItems = require(ReplicatedStorage.SharedSource.Datas.WeaponItems)
local WeaponTypes = require(ReplicatedStorage.SharedSource.Datas.WeaponTypes)

local module = {}

---- Superbullet Services
local CharacterService: ServerTypes.CharacterService
local ProfileService: ServerTypes.ProfileService

---- Components
local Accessor
local WeaponEquip

-- The weapon a new player starts HOLDING. There is no class pick any more:
-- everyone gets the same first weapon and swaps freely from there.
local DEFAULT_TYPE = WeaponTypes.Order[1]

-- Guard so a repeated ProfileLoaded for the same player does nothing twice.
-- Weak keys: the entry disappears when the Player instance is destroyed.
local grantedThisSession = setmetatable({}, { __mode = "k" })

-- True when `slots` already holds at least one of `itemId`.
local function hasItem(slots, itemId)
	for _, slot in ipairs(slots) do
		if type(slot) == "table" and slot.Id == itemId and (slot.Qty or 0) > 0 then
			return true
		end
	end
	return false
end

--[[ Equips the default starter when the player is holding nothing.

	Idempotent: returns false (and writes nothing) once a weapon is equipped.
	Runs through WeaponEquip.Equip, the one choke point for equipping, so the
	ownership check and stat application are the same as any other equip. ]]
local function equipDefaultStarter(player)
	local data = Accessor.GetData(player)
	if data == nil then
		return false
	end

	local equipment = data.Equipment
	if type(equipment) == "table" and type(equipment.Weapon) == "string" and equipment.Weapon ~= "" then
		return false -- already holding something
	end

	local itemId = WeaponItems.StarterByType[DEFAULT_TYPE]
	if itemId == nil then
		return false
	end

	local ok, err = WeaponEquip.Equip(player, itemId)
	if not ok then
		warn("[CharacterService] StarterLoadout: could not equip the default starter: " .. tostring(err))
		return false
	end

	return true
end

--[[ Adds the starter weapons to `player`'s inventory if they have never
	received them, then makes sure they are HOLDING a weapon.

	Returns the array of item ids that were actually added (may be empty when
	there was nothing to do). ]]
function module.Ensure(player)
	if player == nil then
		return {}
	end

	-- Already handled this session: only make sure the hand is not empty.
	if grantedThisSession[player] then
		equipDefaultStarter(player)
		return {}
	end

	local data = Accessor.GetData(player)
	if data == nil then
		return {}
	end

	-- Granted in an earlier session - nothing to add, but a save from before
	-- the default equip existed can still be bare-handed.
	if data.StarterKitGranted then
		grantedThisSession[player] = true
		equipDefaultStarter(player)
		return {}
	end

	local inventory = data.Inventory
	if type(inventory) ~= "table" or type(inventory.Slots) ~= "table" then
		return {}
	end

	local capacity = tonumber(inventory.Capacity) or 24

	-- A fresh table, so ChangeData replicates the whole array.
	local slots = table.clone(inventory.Slots)
	local added = {}

	for _, typeId in ipairs(WeaponTypes.Order) do
		local itemId = WeaponItems.StarterByType[typeId]
		if itemId ~= nil and not hasItem(slots, itemId) then
			if #slots >= capacity then
				warn("[CharacterService] StarterLoadout: inventory full, skipped", itemId)
			else
				table.insert(slots, { Id = itemId, Qty = 1 })
				table.insert(added, itemId)
			end
		end
	end

	ProfileService:ChangeData(player, { "Inventory", "Slots" }, slots)
	ProfileService:ChangeData(player, { "StarterKitGranted" }, true)

	grantedThisSession[player] = true

	-- Nobody starts bare-handed: put the default weapon in their hand so the
	-- join-time class picker never has a reason to appear.
	equipDefaultStarter(player)

	return added
end

---- Lifecycle -----------------------------------------------------------

function module.Start()
	-- Hook first, then sweep, so a profile that loads during the sweep is not
	-- missed by both.
	ProfileService.ProfileLoaded:Connect(function(player)
		module.Ensure(player)
	end)

	for _, player in ipairs(Players:GetPlayers()) do
		if ProfileService.Profiles[player] ~= nil then
			module.Ensure(player)
		end
	end

	Players.PlayerRemoving:Connect(function(player)
		grantedThisSession[player] = nil
	end)
end

function module.Init()
	---- Superbullet Services
	CharacterService = Superbullet.GetService("CharacterService")
	ProfileService = Superbullet.GetService("ProfileService")

	---- Components
	Accessor = CharacterService.Accessor
	WeaponEquip = CharacterService.Components.WeaponEquip
end

return module
