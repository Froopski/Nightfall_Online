--[[
	Nightfall Online - CharacterService
	===================================
	Server-side authority for the Character system: the equipped weapon, the
	level, the XP, and the stats derived from them.

		weapon   -> swapped freely, must be owned     (Components/Others/WeaponEquip)
		starters -> one of each archetype, once       (Components/Others/StarterLoadout)
		XP       -> awarded + levelled up here        (Components/Others/XPHandler)
		reads    -> live save data, never yielding    (Components/Accessor)
		writes   -> persisted through ProfileService  (Components/Mutator)
		body     -> stats pushed onto the Humanoid    (Components/Others/PlayerSetup)

	THERE ARE NO CLASSES
	The weapon in the player's hand IS their archetype: its Type in
	Datas/WeaponTypes sets the stat profile and the move list. Equipping a
	different weapon swaps both. A player may swap as often as they like, as long
	as they own the weapon (it must be in their Inventory).

	STATS ARE NEVER SAVED
	MaxHealth / MaxMana / Attack / Defense / Speed are recalculated on demand
	from (weapon type, level) + (weapon item + armor + accessory bonuses). The
	client recomputes the same numbers with the same shared modules, so the two
	can never drift apart.

	THIS FILE IS THIN: reads live in Accessor, writes in Mutator, and all real
	behaviour in Components/Others/*. Nothing here may yield except the Knit
	remote itself.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Superbullet = require(ReplicatedStorage.Packages.Superbullet)

local CharacterService = Superbullet.CreateService({
	Name = "CharacterService",
	Instance = script, -- tells the framework to load Components/ (Accessor, Mutator, Others/*)
	Client = {
		-- Fire(player, newLevel, weaponTypeId) - HUD / XP bar refresh
		LeveledUp = Superbullet.CreateSignal(),
		-- Fire(player, weaponItemId, weaponTypeId) - HUD / move bar refresh
		WeaponChanged = Superbullet.CreateSignal(),
	},
})

---- Datas

-- Client input throttle: [player] = os.clock() of the last accepted request.
-- Weak keys, so entries disappear on their own once the Player is destroyed.
local lastEquipRequest = setmetatable({}, { __mode = "k" })

-- Minimum seconds between two EquipWeapon requests from the same player.
-- Swapping weapons is allowed at will, but a human does not need to do it ten
-- times a second; a spammer gets nothing but rejections.
local EQUIP_COOLDOWN = 0.5

---- Public read API ------------------------------------------------------
-- Every getter below is nil-safe and non-yielding: it returns a safe default
-- while the profile is still loading, so it is fine to call from hot paths
-- (combat, respawn, spawners). Never use ProfileService:GetProfile() here -
-- that one polls and yields.

-- string: the archetype of the equipped weapon ("Greatsword" | "Staff" | ...),
-- or "" when the player is bare-handed.
function CharacterService:GetWeaponType(player)
	return CharacterService.Accessor.GetWeaponType(player)
end

-- string: the equipped weapon item id (e.g. "RustyGreatsword"), "" if empty.
function CharacterService:GetWeaponItemId(player)
	return CharacterService.Accessor.GetWeaponItemId(player)
end

-- boolean: true when a real weapon is equipped (so the player has an archetype).
function CharacterService:HasWeapon(player)
	return CharacterService.Accessor.HasWeapon(player)
end

-- number: the player's level, defaulting to 1 while data is loading.
function CharacterService:GetLevel(player)
	return CharacterService.Accessor.GetLevel(player)
end

-- number: XP earned towards the CURRENT level, defaulting to 0.
function CharacterService:GetXP(player)
	return CharacterService.Accessor.GetXP(player)
end

--[[ { MaxHealth, MaxMana, Attack, Defense, Speed } for the equipped weapon type
	at the player's level, or nil when no weapon is equipped.

	Total = type stats scaled by level + weapon item + armor + accessory.
	`extraBonuses` is optional (buffs in later phases) and is merged on top.

	Values are RAW (fractional) as produced by Calculator.Calculate - callers
	that write them onto a Humanoid must floor/round them first. ]]
function CharacterService:GetStatBlock(player, extraBonuses)
	return CharacterService.Accessor.GetStatBlock(player, extraBonuses)
end

--[[ { Current, Needed, Fraction } for the XP bar, or nil while the profile is
	not loaded yet. ]]
function CharacterService:GetXPProgress(player)
	return CharacterService.Accessor.GetXPProgress(player)
end

---- Public write API ----------------------------------------------------

--[[ Awards XP and runs the level-up loop.
	Returns the number of levels gained (0 when the award did not level up, was
	rejected, or the player is already at the cap). ]]
function CharacterService:GrantXP(player, amount, reason)
	return CharacterService.Components.XPHandler.GrantXP(player, amount, reason)
end

--[[ Equips a weapon - freely, as often as the player likes, as long as they own
	it. Returns (ok: boolean, err: string?). This is the same path the client's
	EquipWeapon remote ends up calling. ]]
function CharacterService:EquipWeapon(player, itemId)
	return CharacterService.Components.WeaponEquip.Equip(player, itemId)
end

--[[ Re-applies the derived stat block to the player's current Humanoid.
	Safe to call at any time: it never yields and does nothing when no weapon is
	equipped or there is no living character. ]]
function CharacterService:ApplyStats(player)
	CharacterService.Components.PlayerSetup.ApplyStats(player)
end

---- Client API ----------------------------------------------------------

--[[ Client -> server: "equip this weapon".

	The client is untrusted, so the payload is checked here before anything
	touches the profile:
	  1. throttle - one request per EQUIP_COOLDOWN per player
	  2. type     - must be a string (a table would be used to probe lookups)
	  3. size     - must be a sane length (no empty or giant strings)
	The real rules (the item exists, is a weapon, and is owned) live in
	WeaponEquip.Equip, which is the single choke point.

	Returns (true) on success, or (false, reason) on failure. Nothing changes
	on failure. ]]
function CharacterService.Client:EquipWeapon(player, itemId)
	-- 1. Cheap throttle first: one table lookup, and a spammer never reaches
	--    the validation or the profile path.
	local now = os.clock()
	local last = lastEquipRequest[player]
	if last ~= nil and (now - last) < EQUIP_COOLDOWN then
		return false, "too fast"
	end
	lastEquipRequest[player] = now

	-- 2. Type + length before any indexing of client-supplied data.
	if type(itemId) ~= "string" then
		return false, "invalid weapon"
	end
	if #itemId == 0 or #itemId > 64 then
		return false, "invalid weapon"
	end

	-- 3. Delegate: validate -> persist -> apply stats -> notify.
	local ok, err = CharacterService.Components.WeaponEquip.Equip(player, itemId)
	if not ok then
		return false, err or "could not equip weapon"
	end

	return true
end

function CharacterService:SuperbulletInit()
	-- No services to resolve at the top level: Accessor, Mutator and the
	-- Others/ components each look up ProfileService in their own `.Init()`.
	-- Nothing here may yield - this runs during the synchronous Init phase.
end

return CharacterService