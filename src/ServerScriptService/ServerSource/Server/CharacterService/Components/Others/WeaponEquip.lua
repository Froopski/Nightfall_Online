--[[
	CharacterService - WeaponEquip
	==============================
	Equipping a weapon, end to end: validate -> persist -> apply stats -> notify
	the client.

	There is no permanent class choice any more: the weapon in your hand IS your
	archetype (its Type in Datas/WeaponTypes sets your stats and your moves), and
	a player may swap weapons as often as they like. The only rule is ownership -
	the weapon has to be in their Inventory.

	This is the single choke point for equipping, so the rules cannot be bypassed
	by another caller. Both the Knit remote (CharacterService.Client:EquipWeapon)
	and the server method CharacterService:EquipWeapon() land here.

	Returns (true) on success, or (false, reason) when nothing was written.
]]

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
local Mutator
local PlayerSetup

--[[ True when `itemId` sits in the player's inventory.

	The save keeps one entry per stack: { Id = string, Qty = number }.
	An empty / malformed inventory simply means "owns nothing". ]]
function module.OwnsWeapon(player, itemId)
	local data = Accessor.GetData(player)
	if data == nil then
		return false
	end

	local inventory = data.Inventory
	if type(inventory) ~= "table" or type(inventory.Slots) ~= "table" then
		return false
	end

	for _, slot in ipairs(inventory.Slots) do
		if type(slot) == "table" and slot.Id == itemId and (slot.Qty or 0) > 0 then
			return true
		end
	end

	return false
end

--[[ Equips `itemId` on `player`.

	Checks, in order:
	  1. usable player
	  2. the item exists and is a weapon (its Type is a real archetype)
	  3. the save profile is loaded
	  4. the player owns the weapon
	Only then is anything written. ]]
function module.Equip(player, itemId)
	-- 1. Every lookup below is keyed by the Player instance.
	if player == nil then
		return false, "invalid player"
	end

	-- 2. Real weapon? WeaponItems decides what exists; WeaponTypes decides
	--    whether its Type is a playable archetype.
	if type(itemId) ~= "string" then
		return false, "unknown weapon"
	end

	local item = WeaponItems.GetItem(itemId)
	if item == nil then
		return false, "unknown weapon"
	end

	local weaponType = WeaponTypes[item.Type]
	if type(weaponType) ~= "table" or weaponType.BaseStats == nil then
		return false, "unknown weapon"
	end

	-- 3. No profile yet (still loading). Reject instead of polling - the client
	--    can ask again once its data has arrived.
	if ProfileService.Profiles[player] == nil then
		return false, "profile not loaded"
	end

	-- 4. Ownership is server-side truth: the client may only equip what it
	--    actually holds.
	if not module.OwnsWeapon(player, itemId) then
		return false, "weapon not owned"
	end

	-- 5. Persist first, then bring the body in line with the new archetype.
	if not Mutator.SetWeapon(player, itemId) then
		return false, "could not save"
	end

	PlayerSetup.ApplyStats(player)

	-- 6. Tell the client so the HUD / move bar can refresh.
	CharacterService.Client.WeaponChanged:Fire(player, itemId, item.Type)

	return true
end

function module.Init()
	---- Superbullet Services
	CharacterService = Superbullet.GetService("CharacterService")
	ProfileService = Superbullet.GetService("ProfileService")

	---- Components
	Accessor = CharacterService.Accessor
	Mutator = CharacterService.Mutator
	PlayerSetup = CharacterService.Components["PlayerSetup"]
end

return module
