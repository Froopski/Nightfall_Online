--[[
	CharacterService - WeaponVisual
	===============================
	Puts the equipped weapon in the player's hand.

	Equipping a weapon changes the player's archetype, stats and moves - this
	component is the visual half: it makes sure the right Tool is actually
	held by the character.

	WHEN IT RUNS
	  1. when a character spawns            (player.CharacterAdded)
	  2. when the save finishes loading     (ProfileService.ProfileLoaded)
	  3. when the equipped weapon changes   (ProfileService.UpdateSpecificData)

	WHY THOSE THREE
	A character can spawn before the save has arrived, and a returning player's
	weapon is restored from the save without any EquipWeapon call - so a single
	hook would miss cases. Equip() is idempotent, so calling it more often than
	strictly needed is harmless.

	MISSING MODELS ARE FINE
	The Tool templates live in ReplicatedStorage.Assets.Weapons (see
	SharedSource/Datas/WeaponModels). If a model has not been added yet, Equip()
	simply does nothing - the game still works, the weapon is just invisible.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Superbullet = require(ReplicatedStorage.Packages.Superbullet)

local ServerTypes = require(ServerScriptService.ServerSource.ServerTypes)

---- Shared
local WeaponModels = require(ReplicatedStorage.SharedSource.Datas.WeaponModels)

local module = {}

---- Datas

-- Marks the Tools this component created, so clearing only ever removes our
-- own weapons and never a Tool the player is carrying for another reason.
local WEAPON_ATTRIBUTE = "NightfallWeapon"

-- Marks the extra parts welded to the off-hand (a shield, a tome). Roblox welds
-- a Tool to ONE hand only - anything else put inside the Tool would just float
-- beside the weapon in that same hand - so the off-hand item is built as loose
-- parts and welded to the OTHER hand by this component.
local OFFHAND_ATTRIBUTE = "NightfallOffhand"

-- Marks the parts that show the weapon ITSELF hanging on the character's hip
-- while the Tool is put away (the Tool itself is in the Backpack, invisible).
local SHEATH_ATTRIBUTE = "NightfallSheath"

-- [player] = true once CharacterAdded has been hooked. Weak keys, so entries
-- disappear on their own when the Player instance is destroyed.
local hookedPlayers = setmetatable({}, { __mode = "k" })

---- Superbullet Services
local CharacterService: ServerTypes.CharacterService
local ProfileService: ServerTypes.ProfileService

---- Components
local Accessor

---- Internal helpers -----------------------------------------------------

-- The folder that holds the weapon Tool templates, or nil when it is missing.
local function getWeaponsFolder()
	local assets = ReplicatedStorage:FindFirstChild("Assets")
	if assets == nil then
		return nil
	end
	return assets:FindFirstChild("Weapons")
end

--[[ Removes the weapons this component handed out, from both the character
	(the one being held) and the Backpack (the ones not held).

	Only Tools tagged with WEAPON_ATTRIBUTE are touched. ]]
local function removeWeaponTools(player)
	local character = player.Character
	if character ~= nil then
		for _, child in ipairs(character:GetChildren()) do
			if child:IsA("Tool") and child:GetAttribute(WEAPON_ATTRIBUTE) then
				child:Destroy()
			elseif child:IsA("BasePart") and (child:GetAttribute(OFFHAND_ATTRIBUTE) or child:GetAttribute(SHEATH_ATTRIBUTE)) then
				-- Off-hand and sheathed parts are parented to the character (not the
				-- hand), so they show up here and are cleaned up with the weapon.
				child:Destroy()
			end
		end
	end

	local backpack = player:FindFirstChildOfClass("Backpack")
	if backpack ~= nil then
		for _, child in ipairs(backpack:GetChildren()) do
			if child:IsA("Tool") and child:GetAttribute(WEAPON_ATTRIBUTE) then
				child:Destroy()
			end
		end
	end
end

---- Placeholder models ---------------------------------------------------
-- The real Tools live in ReplicatedStorage.Assets.Weapons. If that folder (or
-- the archetype's Tool in it) is missing - for example the place was never
-- saved with the models in it - a simple blocky Tool is built HERE, at runtime,
-- so a weapon is always visible. A real model that exists always wins: this
-- only fills in what is missing.

local PLACEHOLDER_COLORS = {
	Steel = Color3.fromRGB(188, 194, 206),
	DarkSteel = Color3.fromRGB(104, 110, 124),
	Wood = Color3.fromRGB(94, 64, 42),
	DarkWood = Color3.fromRGB(58, 40, 28),
	Iron = Color3.fromRGB(72, 74, 82),
	Gold = Color3.fromRGB(212, 170, 78),
	Violet = Color3.fromRGB(150, 120, 255),
	Aqua = Color3.fromRGB(130, 220, 240),
	White = Color3.fromRGB(220, 220, 220),
}

-- Archetype -> the parts that make up its placeholder Tool.
--   handle = the part Roblox welds into the hand
--   parts  = everything else, welded to the handle; `offset` is relative to it
-- A cylinder in Roblox runs along X, so the shaft cylinders are rotated to Y.
local PLACEHOLDER_SPECS = {
	Greatsword = {
		handle = { size = Vector3.new(0.26, 1.2, 0.26), color = "DarkWood", material = Enum.Material.Wood },
		parts = {
			{ name = "Pommel", size = Vector3.new(0.34, 0.34, 0.34), shape = Enum.PartType.Ball, offset = CFrame.new(0, -0.66, 0), color = "Iron" },
			{ name = "Crossguard", size = Vector3.new(1.3, 0.2, 0.3), offset = CFrame.new(0, 0.66, 0), color = "Iron" },
			{ name = "Blade", size = Vector3.new(0.52, 4.2, 0.13), offset = CFrame.new(0, 2.86, 0), color = "Steel" },
		},
	},
	SwordAndShield = {
		handle = { size = Vector3.new(0.2, 0.85, 0.2), color = "Wood", material = Enum.Material.Wood },
		parts = {
			{ name = "Pommel", size = Vector3.new(0.26, 0.26, 0.26), shape = Enum.PartType.Ball, offset = CFrame.new(0, -0.48, 0), color = "Gold" },
			{ name = "Crossguard", size = Vector3.new(0.78, 0.14, 0.24), offset = CFrame.new(0, 0.48, 0), color = "Gold" },
			{ name = "Blade", size = Vector3.new(0.3, 2.5, 0.11), offset = CFrame.new(0, 1.8, 0), color = "Steel" },
		},
	},
	Katana = {
		handle = { size = Vector3.new(0.15, 0.95, 0.15), color = "DarkWood", material = Enum.Material.Wood },
		parts = {
			{ name = "Tsuba", size = Vector3.new(0.06, 0.52, 0.52), shape = Enum.PartType.Cylinder, offset = CFrame.new(0, 0.55, 0) * CFrame.Angles(0, 0, math.rad(90)), color = "Iron" },
			{ name = "Blade", size = Vector3.new(0.13, 3.9, 0.055), offset = CFrame.new(0, 2.6, 0), color = "Steel" },
			{ name = "BladeTip", size = Vector3.new(0.13, 0.55, 0.055), offset = CFrame.new(0.09, 4.75, 0) * CFrame.Angles(0, 0, math.rad(-16)), color = "Steel" },
		},
	},
	DualDaggers = {
		handle = { size = Vector3.new(0.16, 0.7, 0.16), color = "DarkWood", material = Enum.Material.Wood },
		parts = {
			{ name = "BladeRight", size = Vector3.new(0.18, 1.45, 0.055), offset = CFrame.new(0.24, 1.15, 0), color = "Steel" },
			{ name = "GuardRight", size = Vector3.new(0.36, 0.1, 0.16), offset = CFrame.new(0.24, 0.62, 0), color = "Iron" },
			{ name = "BladeLeft", size = Vector3.new(0.18, 1.35, 0.055), offset = CFrame.new(-0.3, 1.0, -0.12) * CFrame.Angles(0, 0, math.rad(14)), color = "Steel" },
			{ name = "GuardLeft", size = Vector3.new(0.36, 0.1, 0.16), offset = CFrame.new(-0.3, 0.5, -0.12) * CFrame.Angles(0, 0, math.rad(14)), color = "Iron" },
		},
	},
	Scythe = {
		handle = { size = Vector3.new(0.17, 1.4, 0.17), color = "DarkWood", material = Enum.Material.Wood },
		parts = {
			{ name = "Shaft", size = Vector3.new(4.4, 0.14, 0.14), shape = Enum.PartType.Cylinder, offset = CFrame.new(0, 0.7, 0) * CFrame.Angles(0, 0, math.rad(90)), color = "DarkWood", material = Enum.Material.Wood },
			{ name = "Collar", size = Vector3.new(0.3, 0.3, 0.3), offset = CFrame.new(0, 2.9, 0), color = "Iron" },
			{ name = "BladeRoot", size = Vector3.new(1.5, 0.22, 0.07), offset = CFrame.new(0.75, 2.95, 0) * CFrame.Angles(0, 0, math.rad(-8)), color = "DarkSteel" },
			{ name = "BladeHook", size = Vector3.new(0.95, 0.2, 0.07), offset = CFrame.new(1.55, 2.6, 0) * CFrame.Angles(0, 0, math.rad(-42)), color = "DarkSteel" },
			{ name = "BladeTip", size = Vector3.new(0.6, 0.16, 0.07), offset = CFrame.new(1.95, 2.05, 0) * CFrame.Angles(0, 0, math.rad(-72)), color = "DarkSteel" },
		},
	},
	Wand = {
		handle = { size = Vector3.new(0.11, 0.75, 0.11), color = "DarkWood", material = Enum.Material.Wood },
		parts = {
			{ name = "Shaft", size = Vector3.new(0.07, 0.9, 0.07), offset = CFrame.new(0, 0.85, 0), color = "DarkWood", material = Enum.Material.Wood },
			{ name = "Orb", size = Vector3.new(0.26, 0.26, 0.26), shape = Enum.PartType.Ball, offset = CFrame.new(0, 1.42, 0), color = "Violet", material = Enum.Material.Neon },
		},
	},
	Staff = {
		handle = { size = Vector3.new(0.16, 1.5, 0.16), color = "DarkWood", material = Enum.Material.Wood },
		parts = {
			{ name = "Shaft", size = Vector3.new(5.0, 0.13, 0.13), shape = Enum.PartType.Cylinder, offset = CFrame.new(0, 0.9, 0) * CFrame.Angles(0, 0, math.rad(90)), color = "DarkWood", material = Enum.Material.Wood },
			{ name = "Collar", size = Vector3.new(0.26, 0.34, 0.26), offset = CFrame.new(0, 3.2, 0), color = "Iron" },
			{ name = "Orb", size = Vector3.new(0.48, 0.48, 0.48), shape = Enum.PartType.Ball, offset = CFrame.new(0, 3.6, 0), color = "Aqua", material = Enum.Material.Neon },
		},
	},
	Bow = {
		handle = { size = Vector3.new(0.14, 0.8, 0.14), color = "DarkWood", material = Enum.Material.Wood },
		parts = {
			{ name = "LimbUpper", size = Vector3.new(0.12, 1.7, 0.15), offset = CFrame.new(0, 1.15, -0.16) * CFrame.Angles(math.rad(-14), 0, 0), color = "Wood", material = Enum.Material.Wood },
			{ name = "LimbLower", size = Vector3.new(0.12, 1.7, 0.15), offset = CFrame.new(0, -1.15, -0.16) * CFrame.Angles(math.rad(14), 0, 0), color = "Wood", material = Enum.Material.Wood },
			{ name = "Grip", size = Vector3.new(0.16, 0.6, 0.2), offset = CFrame.new(0, 0, -0.16), color = "DarkWood", material = Enum.Material.Wood },
			{ name = "String", size = Vector3.new(0.03, 3.2, 0.03), offset = CFrame.new(0, 0, 0.06), color = "White", material = Enum.Material.SmoothPlastic },
		},
	},
}

-- Archetype off-hand item -> its parts, in the poses it can be shown in.
--
--   hand : held in the LEFT hand. Offsets are relative to a frame at that hand
--          facing the same way as the character (+Y up, -Z forward).
--   back : stowed on the character's BACK while the weapon is put away. Offsets
--          are relative to a frame at the BACK SURFACE of the torso, facing the
--          same way as the character, so +Z points away behind the body.
--   hip  : stowed on the LEFT hip while the weapon is put away (the tome).
--          Offsets are relative to the left hip anchor (see getStowAnchor).
--
-- `stowedPose` names the pose used while the weapon is put away - the shield
-- slings on the back, the tome hangs on the hip.
local OFFHAND_SPECS = {
	Shield = {
		stowedPose = "back",
		hand = {
			{ name = "Shield", size = Vector3.new(1.45, 1.75, 0.16), offset = CFrame.new(-0.05, 0.28, -0.35), color = "Wood", material = Enum.Material.WoodPlanks },
			-- The boss (steel ball) is mounted dead centre on the board's front
			-- face. Same X and Y as the board - only Z differs, so the ball sits
			-- proud of the face as a dome instead of floating beside it.
			{ name = "ShieldBoss", size = Vector3.new(0.42, 0.42, 0.42), shape = Enum.PartType.Ball, offset = CFrame.new(-0.05, 0.28, -0.44), color = "Iron" },
		},
		back = {
			{ name = "Shield", size = Vector3.new(1.45, 1.75, 0.16), offset = CFrame.new(0, -0.27, 0.12), color = "Wood", material = Enum.Material.WoodPlanks },
			{ name = "ShieldBoss", size = Vector3.new(0.42, 0.42, 0.42), shape = Enum.PartType.Ball, offset = CFrame.new(0, -0.27, 0.21), color = "Iron" },
		},
	},
	Tome = {
		stowedPose = "hip",
		hand = {
			{ name = "TomeCover", size = Vector3.new(0.74, 0.98, 0.20), offset = CFrame.new(0, 0.36, -0.16), color = "DarkWood", material = Enum.Material.Wood },
			{ name = "TomePages", size = Vector3.new(0.50, 0.62, 0.06), offset = CFrame.new(0, 0.36, -0.28), color = "White", material = Enum.Material.SmoothPlastic },
			{ name = "TomeSpine", size = Vector3.new(0.10, 1.00, 0.22), offset = CFrame.new(-0.37, 0.36, -0.16), color = "Gold" },
			{ name = "TomeRune", size = Vector3.new(0.20, 0.20, 0.20), shape = Enum.PartType.Ball, offset = CFrame.new(0, 0.36, -0.32), color = "Violet", material = Enum.Material.Neon },
		},
		-- Hanging flat on the left hip: the cover's thickness runs along X (out
		-- from the body) and its width along Z, so the book lies against the leg.
		hip = {
			{ name = "TomeCover", size = Vector3.new(0.22, 1.00, 0.74), offset = CFrame.new(-0.08, -0.05, 0), color = "DarkWood", material = Enum.Material.Wood },
			{ name = "TomePages", size = Vector3.new(0.06, 0.64, 0.50), offset = CFrame.new(-0.21, -0.05, 0), color = "White", material = Enum.Material.SmoothPlastic },
			{ name = "TomeSpine", size = Vector3.new(0.24, 1.02, 0.10), offset = CFrame.new(-0.08, -0.05, -0.38), color = "Gold" },
			{ name = "TomeRune", size = Vector3.new(0.20, 0.20, 0.20), shape = Enum.PartType.Ball, offset = CFrame.new(-0.24, -0.05, 0), color = "Violet", material = Enum.Material.Neon },
		},
	},
}

--[[ Weapon type -> how the weapon looks while it is put away.

	When a Tool is unequipped it goes into the Backpack and turns invisible, so a
	sheathed copy is built from the SAME parts as the held weapon.

		anchor : which point on the body the copy hangs from (see getStowAnchor):
		         "back"      - the flat of the back (swords, staves, the bow)
		         "lowerBack" - the small of the back, at hip height (the daggers)
		         "leftHip"   - the left hip, just outside the leg
		         "rightHip"  - the right hip, just outside the leg
		offset : CFrame from that anchor. The weapon's own +Y runs along the
		         blade, so an X rotation lays it down (a hip sheathe) and a Z
		         rotation tilts it sideways (diagonal across the back).
		scale  : overall size multiplier - a long weapon is shortened so its
		         tip still clears the ground.
		copies : build the weapon more than once, each with its own offset (the
		         dual daggers). `only` keeps just the parts whose name ends
		         with that word, so one copy is a single dagger.
		extras : parts that are not the weapon itself (the quiver). Each may
		         carry its own `anchor`.

	An archetype without an entry simply shows nothing while put away. ]]
local SHEATHE_SPECS = {
	-- Slung on the back, running from the right shoulder down to the left hip.
	Greatsword = {
		anchor = "back",
		offset = CFrame.new(0, 0, 0.1) * CFrame.Angles(0, 0, math.rad(-26)) * CFrame.new(0, -2.07, 0),
		scale = 0.85,
	},
	-- Left hip, blade down the leg, hilt up and forward.
	SwordAndShield = {
		anchor = "leftHip",
		offset = CFrame.new(0, 0.42, 0.02) * CFrame.Angles(math.rad(165), 0, 0),
		scale = 0.78,
	},
	-- Cross-draw: on the left hip, the hilt forward across the body so the
	-- right hand draws it. The X rotation lays it almost flat.
	Katana = {
		anchor = "leftHip",
		offset = CFrame.Angles(math.rad(100), 0, 0) * CFrame.new(0, -2.2, 0),
		scale = 0.8,
	},
	-- Two daggers behind the small of the back, one either side of the spine,
	-- pointing away from each other (down and out towards the hips).
	DualDaggers = {
		anchor = "lowerBack",
		scale = 0.95,
		copies = {
			{ offset = CFrame.new(0.3, -0.1, 0.18) * CFrame.Angles(0, 0, math.rad(-108)) * CFrame.new(0, -0.85, 0), only = "Right" },
			{ offset = CFrame.new(-0.3, -0.1, 0.18) * CFrame.Angles(0, 0, math.rad(108)) * CFrame.new(0, -0.85, 0), only = "Left" },
		},
	},
	-- On the back, the hook of the blade up over the shoulder.
	Scythe = {
		anchor = "back",
		offset = CFrame.new(0, 0, 0.14) * CFrame.Angles(0, 0, math.rad(28)) * CFrame.new(-1.0, -0.8, 0),
		scale = 0.85,
	},
	-- The right hip (the tome takes the left one).
	Wand = {
		anchor = "rightHip",
		offset = CFrame.new(0, 0.1, 0) * CFrame.Angles(0, 0, math.rad(-6)),
	},
	-- On the back, nearly upright with a slight lean.
	Staff = {
		anchor = "back",
		offset = CFrame.new(0, 0, 0.12) * CFrame.Angles(0, 0, math.rad(-12)) * CFrame.new(0, -1.1, 0),
		scale = 0.9,
	},
	-- On the back, with a quiver lying sideways across the small of the back.
	Bow = {
		anchor = "back",
		offset = CFrame.new(0, 0.05, 0.3) * CFrame.Angles(0, 0, math.rad(-18)),
		scale = 0.9,
		extras = {
			-- A cylinder runs along X, so this lies sideways already.
			{ anchor = "lowerBack", name = "Quiver", size = Vector3.new(1.45, 0.34, 0.34), shape = Enum.PartType.Cylinder, offset = CFrame.new(0, -0.05, 0.2), color = "DarkWood", material = Enum.Material.Wood },
			{ anchor = "lowerBack", name = "ArrowShaft1", size = Vector3.new(0.62, 0.07, 0.07), offset = CFrame.new(0.95, 0.02, 0.14), color = "Wood", material = Enum.Material.Wood },
			{ anchor = "lowerBack", name = "ArrowShaft2", size = Vector3.new(0.62, 0.07, 0.07), offset = CFrame.new(0.95, 0.06, 0.24), color = "Wood", material = Enum.Material.Wood },
			{ anchor = "lowerBack", name = "ArrowShaft3", size = Vector3.new(0.62, 0.07, 0.07), offset = CFrame.new(0.95, -0.04, 0.26), color = "Wood", material = Enum.Material.Wood },
			{ anchor = "lowerBack", name = "ArrowFletch1", size = Vector3.new(0.16, 0.16, 0.03), offset = CFrame.new(1.19, 0.02, 0.14), color = "White", material = Enum.Material.SmoothPlastic },
			{ anchor = "lowerBack", name = "ArrowFletch2", size = Vector3.new(0.16, 0.16, 0.03), offset = CFrame.new(1.19, 0.06, 0.24), color = "White", material = Enum.Material.SmoothPlastic },
			{ anchor = "lowerBack", name = "ArrowFletch3", size = Vector3.new(0.16, 0.16, 0.03), offset = CFrame.new(1.19, -0.04, 0.26), color = "White", material = Enum.Material.SmoothPlastic },
		},
	},
}

--[[ The character's LEFT hand part. R15 names it "LeftHand"; R6 names it
	"Left Arm". Returns nil if neither is there. ]]
local function getLeftHand(character)
	local hand = character:FindFirstChild("LeftHand")
	if hand ~= nil and hand:IsA("BasePart") then
		return hand
	end

	local arm = character:FindFirstChild("Left Arm")
	if arm ~= nil and arm:IsA("BasePart") then
		return arm
	end

	return nil
end

--[[ The torso part the off-hand is stowed against. R15 has "UpperTorso";
	R6 has "Torso". Returns nil if neither is there. ]]
local function getTorso(character)
	local torso = character:FindFirstChild("UpperTorso")
	if torso ~= nil and torso:IsA("BasePart") then
		return torso
	end

	torso = character:FindFirstChild("Torso")
	if torso ~= nil and torso:IsA("BasePart") then
		return torso
	end

	return nil
end

-- The way the character is facing, flattened to horizontal so an attached
-- item never leans when the character looks up or down.
local function getFlatLook(character)
	local look = character:GetPivot().LookVector
	look = Vector3.new(look.X, 0, look.Z)
	if look.Magnitude < 0.001 then
		return Vector3.new(0, 0, -1)
	end
	return look.Unit
end

-- Removes whatever off-hand parts are attached to the character right now.
local function clearOffhand(character)
	for _, child in ipairs(character:GetChildren()) do
		if child:IsA("BasePart") and child:GetAttribute(OFFHAND_ATTRIBUTE) then
			child:Destroy()
		end
	end
end

--[[ Where a stowed item hangs from. `torso` is the upper torso part and `body`
	is a CFrame at its centre facing the way the character faces, so in it +X is
	the character's right, +Y is up and +Z is behind the character.

		"back"      - flat on the back, between the shoulder blades
		"lowerBack" - the small of the back, at hip height
		"leftHip"   - just outside the left hip, clear of the leg
		"rightHip"  - just outside the right hip ]]
local function getStowAnchor(torso, body, anchorName)
	local halfX = torso.Size.X * 0.5
	local halfZ = torso.Size.Z * 0.5

	if anchorName == "lowerBack" then
		return body * CFrame.new(0, -(torso.Size.Y * 0.42), halfZ)
	elseif anchorName == "leftHip" then
		return body * CFrame.new(-(halfX + 0.26), -(torso.Size.Y * 0.42), 0.05)
	elseif anchorName == "rightHip" then
		return body * CFrame.new(halfX + 0.26, -(torso.Size.Y * 0.42), 0.05)
	end

	return body * CFrame.new(0, 0, halfZ)
end

--[[ Shows the off-hand item `modelName` in `pose`:

	"hand" - welded to the LEFT hand (the normal, weapon-out look).
	"back" - welded to the torso, slung on the character's back (used while the
	         weapon is put away). An item with no back pose is hidden instead.
	"hip"  - welded to the torso, hanging on the LEFT hip (the tome).

	The parts are positioned first and then held with a WeldConstraint, so they
	follow every animation from then on.

	Returns true when the item is showing. ]]
local function attachOffhand(character, modelName, pose)
	pose = pose or "hand"

	local spec = OFFHAND_SPECS[modelName]
	if spec == nil then
		return false
	end

	local partSpecs = spec[pose]
	if partSpecs == nil then
		-- Nothing to show in this pose: hide the item.
		clearOffhand(character)
		return false
	end

	local anchor
	local base

	if pose == "back" then
		anchor = getTorso(character)
		if anchor == nil then
			return false
		end

		-- Base at the torso's BACK SURFACE: the character faces along -Z, so
		-- the back is along +Z (opposite the facing direction).
		local look = getFlatLook(character)
		local backCenter = anchor.Position - look * (anchor.Size.Z * 0.5)
		base = CFrame.lookAt(backCenter, backCenter + look)
	elseif pose == "hip" then
		anchor = getTorso(character)
		if anchor == nil then
			return false
		end

		-- Same frame the sheathed weapon uses, on the LEFT hip.
		local look = getFlatLook(character)
		local body = CFrame.lookAt(anchor.Position, anchor.Position + look)
		base = getStowAnchor(anchor, body, "leftHip")
	else
		anchor = getLeftHand(character)
		if anchor == nil then
			return false
		end

		local look = getFlatLook(character)
		base = CFrame.lookAt(anchor.Position, anchor.Position + look)
	end

	-- Whatever is attached right now is replaced.
	clearOffhand(character)

	for _, partSpec in ipairs(partSpecs) do
		local part = Instance.new("Part")
		part.Name = partSpec.name
		part.Size = partSpec.size
		part.Color = PLACEHOLDER_COLORS[partSpec.color] or PLACEHOLDER_COLORS.Steel
		part.Material = partSpec.material or Enum.Material.Metal
		part.Shape = partSpec.shape or Enum.PartType.Block
		part.Anchored = false
		part.CanCollide = false
		part.CanTouch = false
		part.Massless = true
		part.TopSurface = Enum.SurfaceType.Smooth
		part.BottomSurface = Enum.SurfaceType.Smooth
		part.CFrame = base * partSpec.offset
		part:SetAttribute(OFFHAND_ATTRIBUTE, true)
		part.Parent = character

		local weld = Instance.new("WeldConstraint")
		weld.Part0 = anchor
		weld.Part1 = part
		weld.Parent = part
	end

	return true
end

-- Removes the sheathed weapon parts, if there are any.
local function clearSheathed(character)
	for _, child in ipairs(character:GetChildren()) do
		if child:IsA("BasePart") and child:GetAttribute(SHEATH_ATTRIBUTE) then
			child:Destroy()
		end
	end
end

-- Scales one of the weapon's part offsets for the smaller sheathed copy.
local function scaleOffset(offset, scale)
	local position = offset.Position * scale
	local rotationOnly = offset - offset.Position
	return CFrame.new(position) * rotationOnly
end

--[[ Builds a copy of `weaponType` where its sheathed pose says.

	Used while the Tool is put away. The parts come from PLACEHOLDER_SPECS (the
	same ones the held weapon uses) and are welded to the torso, so the copy
	follows the body exactly like the shield on the back does.

	Returns true when the copy was attached. ]]
local function attachSheathed(character, weaponType)
	local spec = SHEATHE_SPECS[weaponType]
	if spec == nil then
		-- This archetype has no sheathed pose: show nothing while put away.
		clearSheathed(character)
		return false
	end

	local weaponSpec = PLACEHOLDER_SPECS[weaponType]
	if weaponSpec == nil then
		return false
	end

	local torso = getTorso(character)
	if torso == nil then
		return false
	end

	clearSheathed(character)

	local look = getFlatLook(character)
	local body = CFrame.lookAt(torso.Position, torso.Position + look)

	local scale = spec.scale or 1

	local function addSheathedPart(name, size, cframe, colorName, material, shape)
		local part = Instance.new("Part")
		part.Name = name
		part.Size = size * scale
		part.CFrame = cframe
		part.Color = PLACEHOLDER_COLORS[colorName] or PLACEHOLDER_COLORS.Steel
		part.Material = material or Enum.Material.Metal
		part.Shape = shape or Enum.PartType.Block
		part.Anchored = false
		part.CanCollide = false
		part.CanTouch = false
		part.Massless = true
		part.TopSurface = Enum.SurfaceType.Smooth
		part.BottomSurface = Enum.SurfaceType.Smooth
		part:SetAttribute(SHEATH_ATTRIBUTE, true)
		part.Parent = character

		local weld = Instance.new("WeldConstraint")
		weld.Part0 = torso
		weld.Part1 = part
		weld.Parent = part
	end

	-- The weapon itself, once per copy (most archetypes have just the one).
	local copies = spec.copies or { { offset = spec.offset or CFrame.new() } }

	for _, copy in ipairs(copies) do
		local holder = getStowAnchor(torso, body, spec.anchor or "back") * copy.offset

		-- The grip (handle) and everything welded to it on the held weapon.
		addSheathedPart("Grip", weaponSpec.handle.size, holder, weaponSpec.handle.color, weaponSpec.handle.material or Enum.Material.Wood)

		for _, partSpec in ipairs(weaponSpec.parts) do
			-- `only` keeps one weapon out of a pair (a single dagger per copy).
			local keep = true
			if copy.only ~= nil then
				keep = string.sub(partSpec.name, -string.len(copy.only)) == copy.only
			end

			if keep then
				addSheathedPart(partSpec.name, partSpec.size, holder * scaleOffset(partSpec.offset, scale), partSpec.color, partSpec.material, partSpec.shape)
			end
		end
	end

	-- Anything that rides along with the weapon (the quiver).
	for _, extra in ipairs(spec.extras or {}) do
		local anchor = getStowAnchor(torso, body, extra.anchor or spec.anchor or "back")
		addSheathedPart(extra.name, extra.size, anchor * extra.offset, extra.color, extra.material, extra.shape)
	end

	return true
end

-- Builds one placeholder Tool and files it in the Weapons folder.
local function buildPlaceholder(folder, toolName)
	local spec = PLACEHOLDER_SPECS[toolName]
	if spec == nil then
		return nil
	end

	local tool = Instance.new("Tool")
	tool.Name = toolName
	tool.RequiresHandle = true
	tool.CanBeDropped = false
	tool.ToolTip = toolName
	tool.Grip = CFrame.new(0, 0, 0)

	local handle = Instance.new("Part")
	handle.Name = "Handle"
	handle.Size = spec.handle.size
	handle.Color = PLACEHOLDER_COLORS[spec.handle.color] or PLACEHOLDER_COLORS.Steel
	handle.Material = spec.handle.material or Enum.Material.Wood
	handle.Anchored = false
	handle.CanCollide = false
	handle.CanTouch = false
	handle.Massless = true
	handle.TopSurface = Enum.SurfaceType.Smooth
	handle.BottomSurface = Enum.SurfaceType.Smooth
	handle.CFrame = CFrame.new(0, 0, 0)
	handle.Parent = tool

	for _, partSpec in ipairs(spec.parts) do
		local part = Instance.new("Part")
		part.Name = partSpec.name
		part.Size = partSpec.size
		part.CFrame = partSpec.offset or CFrame.new(0, 0, 0)
		part.Color = PLACEHOLDER_COLORS[partSpec.color] or PLACEHOLDER_COLORS.Steel
		part.Material = partSpec.material or Enum.Material.Metal
		part.Shape = partSpec.shape or Enum.PartType.Block
		part.Anchored = false
		part.CanCollide = false
		part.CanTouch = false
		part.Massless = true
		part.TopSurface = Enum.SurfaceType.Smooth
		part.BottomSurface = Enum.SurfaceType.Smooth
		part.Parent = tool

		local weld = Instance.new("WeldConstraint")
		weld.Part0 = handle
		weld.Part1 = part
		weld.Parent = part
	end

	tool.Parent = folder
	return tool
end

--[[ The Tool template for `toolName`: the real model if the place has one,
	otherwise a placeholder built once and reused from then on.
	Returns nil when the archetype has neither. ]]
local function ensureTemplate(toolName)
	local folder = getWeaponsFolder()
	if folder == nil then
		-- Build ReplicatedStorage.Assets.Weapons so the placeholder has a home.
		local assets = ReplicatedStorage:FindFirstChild("Assets")
		if assets == nil then
			assets = Instance.new("Folder")
			assets.Name = "Assets"
			assets.Parent = ReplicatedStorage
		end

		folder = assets:FindFirstChild("Weapons")
		if folder == nil then
			folder = Instance.new("Folder")
			folder.Name = "Weapons"
			folder.Parent = assets
		end
	end

	local existing = folder:FindFirstChild(toolName)
	if existing ~= nil and existing:IsA("Tool") then
		return existing
	end

	return buildPlaceholder(folder, toolName)
end

---- Public API -----------------------------------------------------------

--[[ Makes the player's held weapon match their equipped weapon.

	Safe to call at any time and never yields:
	  - no character / no Humanoid  -> does nothing
	  - no weapon equipped          -> clears any old weapon, shows nothing
	  - no model for the archetype  -> shows nothing (the weapon still works)
	  - the stale check means it can be called repeatedly (it is). ]]
function module.Equip(player)
	if player == nil then
		return
	end

	local character = player.Character
	if character == nil then
		return
	end

	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if humanoid == nil then
		return
	end

	-- Clear first: a weapon swap must never leave the old Tool behind, and
	-- removing first means there is never more than one weapon in hand.
	removeWeaponTools(player)

	if Accessor == nil then
		return
	end

	local weaponType = Accessor.GetWeaponType(player)
	if weaponType == "" then
		-- Bare-handed: nothing to show.
		return
	end

	local toolName = WeaponModels.GetToolName(Accessor.GetWeaponItemId(player), weaponType)
	if toolName == nil then
		return
	end

	-- A real model that exists in the folder wins; otherwise a placeholder is
	-- built once and reused from then on.
	local template = ensureTemplate(toolName)
	if template == nil then
		return
	end

	local tool = template:Clone()
	tool:SetAttribute(WEAPON_ATTRIBUTE, true)
	tool.CanBeDropped = false

	-- Roblox requires the Tool to be in the Backpack (or the character) before
	-- EquipTool moves it into the hand.
	local backpack = player:FindFirstChildOfClass("Backpack")
	tool.Parent = backpack or character

	-- EquipTool can throw if the character is being destroyed at that instant.
	local ok, err = pcall(function()
		humanoid:EquipTool(tool)
	end)
	if not ok then
		warn("[CharacterService] WeaponVisual: could not equip " .. tostring(toolName) .. ": " .. tostring(err))
	end

	-- Off-hand: a second item held in the OTHER hand (a shield, a tome). The
	-- hand part differs by rig (R15 "LeftHand" / R6 "Left Arm"), so attachOffhand
	-- finds it itself and welds the item to it.
	local offhandName = WeaponModels.GetOffhandName(weaponType)
	if offhandName ~= nil then
		attachOffhand(character, offhandName, "hand")
	end

	--[[ Follow the Tool: putting the weapon away (hotbar key) stows everything -
	each piece goes to its own stowed pose (the off-hand's `stowedPose`, the
	weapon's SHEATHE_SPECS). Taking it out again puts both back. ]]
	local function refreshStowedPoses()
		-- A Tool with no parent is being destroyed (weapon swap, respawn):
		-- nothing to show, and removeWeaponTools handles the cleanup.
		if tool.Parent == nil then
			return
		end

		local held = tool.Parent == character

		-- While put away each off-hand item has its own stowed pose: the shield
		-- slings on the back, the tome hangs on the left hip.
		if offhandName ~= nil then
			local pose = "hand"
			if not held then
				local offhandSpec = OFFHAND_SPECS[offhandName]
				pose = (offhandSpec and offhandSpec.stowedPose) or "back"
			end
			attachOffhand(character, offhandName, pose)
		end

		if held then
			clearSheathed(character)
		else
			attachSheathed(character, weaponType)
		end
	end

	tool.Equipped:Connect(refreshStowedPoses)
	tool.Unequipped:Connect(refreshStowedPoses)
	-- Catches any other way the Tool can leave or re-enter the hand.
	tool.AncestryChanged:Connect(refreshStowedPoses)
end

---- Lifecycle -----------------------------------------------------------

-- A character spawns with no tools, so the weapon has to be equipped again on
-- every spawn - not just the first.
local function onCharacterAdded(player, character)
	task.spawn(function()
		-- Wait for the Humanoid (player-specific: no timeout).
		local ok = pcall(function()
			character:WaitForChild("Humanoid")
		end)
		if ok then
			module.Equip(player)
		end
	end)
end

local function hookPlayer(player)
	if hookedPlayers[player] then
		return
	end
	hookedPlayers[player] = true

	player.CharacterAdded:Connect(function(character)
		onCharacterAdded(player, character)
	end)

	-- The character may already exist when we get here.
	if player.Character ~= nil then
		onCharacterAdded(player, player.Character)
	end
end

function module.Start()
	-- 1. Profile field patches: a weapon change arrives as {"Equipment", ...}.
	--    This is the server-side signal, so it fires for every ChangeData call
	--    (the EquipWeapon remote, the starter pick, anything else).
	ProfileService.UpdateSpecificData:Connect(function(player, redirectories, newValue)
		if type(redirectories) ~= "table" then
			return
		end
		if redirectories[1] == "Equipment" then
			module.Equip(player)
		end
	end)

	-- 2. A returning player's weapon is restored from the save: the character
	--    may have spawned before the save arrived, so equip once it is here.
	ProfileService.ProfileLoaded:Connect(function(player)
		module.Equip(player)
	end)

	-- 3. Players already in the game.
	for _, player in ipairs(Players:GetPlayers()) do
		hookPlayer(player)
		if ProfileService.Profiles[player] ~= nil then
			module.Equip(player)
		end
	end

	Players.PlayerAdded:Connect(hookPlayer)

	Players.PlayerRemoving:Connect(function(player)
		hookedPlayers[player] = nil
	end)
end

function module.Init()
	---- Superbullet Services
	CharacterService = Superbullet.GetService("CharacterService")
	ProfileService = Superbullet.GetService("ProfileService")

	---- Components
	Accessor = CharacterService.Accessor
end

return module