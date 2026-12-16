--[[
	Nightfall Online - Weapon Types (the "class" system)
	=====================================================
	There are no fixed classes: the weapon you carry IS your archetype.
	Equipping a different weapon type swaps your stat profile and your moves.

	Shared by server and client.

	BaseStats      : stats at level 1
	GrowthPerLevel : added per level above 1 (fractional = averaged per level)
	Moves          : 4 per archetype (id, unlock level, cooldown, kind)

	Kind drives how the combat engine (Phase 2) plays the move:
		"Melee"     - hitbox in front of / around the caster
		"Ranged"    - spawns a projectile
		"Defense"   - a buff on the caster (block, guard, mark)
		"Mobility"  - moves the caster (dash, blink, charge)
		"Ultimate"  - big AoE on a long cooldown
		"Heal"      - restores health (self or ally) - Staff only

	Stat meaning:
		Health  -> MAX health
		Mana    -> MAX mana
		Attack  -> damage scaling
		Defense -> damage reduction
		Speed   -> character WalkSpeed (Roblox default is 16)

	NOTE: `Order` is NOT a weapon type - read types by id, or iterate Order.
]]

local WeaponTypes = {}

--------------------------------------------------------------------------------
-- Heavy Bruiser - slow, huge hits, wide arcs
--------------------------------------------------------------------------------
WeaponTypes.Greatsword = {
	Id = "Greatsword",
	DisplayName = "Greatsword",
	Role = "Heavy Bruiser",
	Tagline = "The blade that ends the argument",
	Description = "Slow, enormous two-handed swings that clear whole packs. "
		.. "High health and attack, low speed.",
	Color = Color3.fromRGB(196, 82, 82), -- ember red

	BaseStats = { Health = 160, Mana = 60, Attack = 20, Defense = 14, Speed = 14 },
	GrowthPerLevel = { Health = 20, Mana = 5, Attack = 2.3, Defense = 1.6, Speed = 0.14 },

	Moves = {
		{ Id = "Cleave", Name = "Cleave", UnlockLevel = 1, Cooldown = 4, Kind = "Melee",
			Description = "A wide horizontal sweep that hits every enemy in front of you." },
		{ Id = "OverheadSlam", Name = "Overhead Slam", UnlockLevel = 1, Cooldown = 7, Kind = "Melee",
			Description = "A slow, brutal smash on one target that knocks it down." },
		{ Id = "Whirlwind", Name = "Whirlwind", UnlockLevel = 4, Cooldown = 10, Kind = "Melee",
			Description = "Spin and strike everything around you twice." },
		{ Id = "IronGuard", Name = "Iron Guard", UnlockLevel = 8, Cooldown = 14, Kind = "Defense",
			Description = "Brace for a few seconds: incoming damage is reduced." },
	},
}

--------------------------------------------------------------------------------
-- Tank - the wall
--------------------------------------------------------------------------------
WeaponTypes.SwordAndShield = {
	Id = "SwordAndShield",
	DisplayName = "Sword & Shield",
	Role = "Tank",
	Tagline = "Hold the line",
	Description = "The sturdiest archetype. Highest defense and health, "
		.. "modest damage - built to survive and to protect.",
	Color = Color3.fromRGB(196, 168, 96), -- pale gold

	BaseStats = { Health = 175, Mana = 70, Attack = 15, Defense = 20, Speed = 14 },
	GrowthPerLevel = { Health = 22, Mana = 5, Attack = 1.7, Defense = 2.2, Speed = 0.12 },

	Moves = {
		{ Id = "ShieldBash", Name = "Shield Bash", UnlockLevel = 1, Cooldown = 5, Kind = "Melee",
			Description = "A short bash that briefly stuns the target." },
		{ Id = "ShieldWall", Name = "Shield Wall", UnlockLevel = 1, Cooldown = 14, Kind = "Defense",
			Description = "Raise the shield: blocks damage coming from the front." },
		{ Id = "Riposte", Name = "Riposte", UnlockLevel = 4, Cooldown = 6, Kind = "Melee",
			Description = "A fast counter-strike that hits harder just after you block." },
		{ Id = "ShieldCharge", Name = "Shield Charge", UnlockLevel = 8, Cooldown = 9, Kind = "Mobility",
			Description = "Charge forward behind the shield, knocking enemies back." },
	},
}

--------------------------------------------------------------------------------
-- Duelist - precision and speed
--------------------------------------------------------------------------------
WeaponTypes.Katana = {
	Id = "Katana",
	DisplayName = "Katana",
	Role = "Duelist",
	Tagline = "One cut, before they blink",
	Description = "Fast, precise cuts with excellent mobility. Balanced stats "
		.. "and the quickest recovery of any two-handed weapon.",
	Color = Color3.fromRGB(166, 200, 232), -- steel blue

	BaseStats = { Health = 125, Mana = 80, Attack = 21, Defense = 10, Speed = 19 },
	GrowthPerLevel = { Health = 12, Mana = 7, Attack = 2.7, Defense = 1.1, Speed = 0.22 },

	Moves = {
		{ Id = "IaiSlash", Name = "Iai Slash", UnlockLevel = 1, Cooldown = 3, Kind = "Melee",
			Description = "An instant draw-cut on a single target. Very fast." },
		{ Id = "CrescentCut", Name = "Crescent Cut", UnlockLevel = 1, Cooldown = 6, Kind = "Melee",
			Description = "A wide arc that cuts up to three enemies at once." },
		{ Id = "FlashStep", Name = "Flash Step", UnlockLevel = 4, Cooldown = 8, Kind = "Mobility",
			Description = "Dash through your target, slashing everything along the path." },
		{ Id = "BladeDance", Name = "Blade Dance", UnlockLevel = 8, Cooldown = 12, Kind = "Melee",
			Description = "Lunge forward with three rapid strikes." },
	},
}

--------------------------------------------------------------------------------
-- Assassin - fastest, burst and bleeds
--------------------------------------------------------------------------------
WeaponTypes.DualDaggers = {
	Id = "DualDaggers",
	DisplayName = "Dual Daggers",
	Role = "Assassin",
	Tagline = "They never hear the first one",
	Description = "The fastest archetype with the lowest health. Wins by "
		.. "bleed, poison and striking from behind.",
	Color = Color3.fromRGB(150, 132, 176), -- dusk violet

	BaseStats = { Health = 105, Mana = 75, Attack = 19, Defense = 7, Speed = 22 },
	GrowthPerLevel = { Health = 9, Mana = 6, Attack = 2.4, Defense = 0.8, Speed = 0.28 },

	Moves = {
		{ Id = "TwinFang", Name = "Twin Fang", UnlockLevel = 1, Cooldown = 3, Kind = "Melee",
			Description = "Two quick stabs that make the target bleed." },
		{ Id = "Backstab", Name = "Backstab", UnlockLevel = 1, Cooldown = 6, Kind = "Melee",
			Description = "A heavy strike that deals bonus damage from behind." },
		{ Id = "SerratedEdge", Name = "Serrated Edge", UnlockLevel = 4, Cooldown = 10, Kind = "Defense",
			Description = "Coat both blades: your attacks poison the target for a while." },
		{ Id = "Shadowstep", Name = "Shadowstep", UnlockLevel = 8, Cooldown = 8, Kind = "Mobility",
			Description = "Blink behind your target, ready for a Backstab." },
	},
}

--------------------------------------------------------------------------------
-- Reaper - sustained damage and life drain
--------------------------------------------------------------------------------
WeaponTypes.Scythe = {
	Id = "Scythe",
	DisplayName = "Scythe",
	Role = "Reaper",
	Tagline = "The harvest is never over",
	Description = "Wide sweeping arcs that drain life back into you. "
		.. "Highest attack of the melee weapons.",
	Color = Color3.fromRGB(146, 108, 178), -- grave purple

	BaseStats = { Health = 135, Mana = 90, Attack = 23, Defense = 10, Speed = 15 },
	GrowthPerLevel = { Health = 13, Mana = 8, Attack = 2.9, Defense = 1.0, Speed = 0.15 },

	Moves = {
		{ Id = "ReapingSweep", Name = "Reaping Sweep", UnlockLevel = 1, Cooldown = 4, Kind = "Melee",
			Description = "A wide arc that heals you for part of the damage it deals." },
		{ Id = "SoulDrain", Name = "Soul Drain", UnlockLevel = 1, Cooldown = 8, Kind = "Melee",
			Description = "Sap life from every enemy in a cone, healing yourself." },
		{ Id = "GravePull", Name = "Grave Pull", UnlockLevel = 4, Cooldown = 10, Kind = "Mobility",
			Description = "Hook an enemy and drag it to you." },
		{ Id = "Harvest", Name = "Harvest", UnlockLevel = 8, Cooldown = 12, Kind = "Melee",
			Description = "A heavy execute. A killing blow heals you and refreshes this move." },
	},
}

--------------------------------------------------------------------------------
-- Arcanist - fastest caster, glass cannon
--------------------------------------------------------------------------------
WeaponTypes.Wand = {
	Id = "Wand",
	DisplayName = "Wand",
	Role = "Arcanist",
	Tagline = "Quick, quiet, and far too fragile",
	Description = "The fastest-casting ranged archetype and the frailest. "
		.. "Lowest health in the game, but its bolts never stop coming.",
	Color = Color3.fromRGB(214, 122, 214), -- pale magenta

	BaseStats = { Health = 90, Mana = 140, Attack = 22, Defense = 4, Speed = 17 },
	GrowthPerLevel = { Health = 7, Mana = 13, Attack = 3.1, Defense = 0.5, Speed = 0.14 },

	Moves = {
		{ Id = "ArcaneSpark", Name = "Arcane Spark", UnlockLevel = 1, Cooldown = 2, Kind = "Ranged",
			Description = "A fast, cheap bolt. The wand's bread and butter." },
		{ Id = "Hex", Name = "Hex", UnlockLevel = 1, Cooldown = 7, Kind = "Defense",
			Description = "Curse a target: it takes extra damage from you while hexed." },
		{ Id = "Blink", Name = "Blink", UnlockLevel = 4, Cooldown = 8, Kind = "Mobility",
			Description = "Teleport a short distance in the direction you face." },
		{ Id = "Starfall", Name = "Starfall", UnlockLevel = 8, Cooldown = 16, Kind = "Ultimate",
			Description = "Shards of starlight rain down on the marked area." },
	},
}

--------------------------------------------------------------------------------
-- Healer - support: mends, wards and light
--------------------------------------------------------------------------------
WeaponTypes.Staff = {
	Id = "Staff",
	DisplayName = "Staff",
	Role = "Healer",
	Tagline = "The moon answers those who ask",
	Description = "The support archetype. Large mana pool, modest damage, "
		.. "and the only weapon that can restore health - to you or a party member.",
	Color = Color3.fromRGB(126, 200, 232), -- pale blue

	BaseStats = { Health = 110, Mana = 160, Attack = 16, Defense = 8, Speed = 15 },
	GrowthPerLevel = { Health = 10, Mana = 15, Attack = 1.8, Defense = 0.9, Speed = 0.12 },

	Moves = {
		{ Id = "Mend", Name = "Mend", UnlockLevel = 1, Cooldown = 4, Kind = "Heal",
			Description = "Restore health to yourself or the nearest party member." },
		{ Id = "MoonlightWard", Name = "Moonlight Ward", UnlockLevel = 1, Cooldown = 10, Kind = "Defense",
			Description = "Wrap an ally in light that absorbs incoming damage." },
		{ Id = "SearingLight", Name = "Searing Light", UnlockLevel = 4, Cooldown = 6, Kind = "Ranged",
			Description = "A lance of light that burns the first enemy it strikes." },
		{ Id = "Sanctum", Name = "Sanctum", UnlockLevel = 8, Cooldown = 18, Kind = "Ultimate",
			Description = "Consecrate the ground: mends everyone standing in it and burns enemies." },
	},
}

--------------------------------------------------------------------------------
-- Archer - ranged, mobile
--------------------------------------------------------------------------------
WeaponTypes.Bow = {
	Id = "Bow",
	DisplayName = "Bow",
	Role = "Archer",
	Tagline = "Dead before the arrow is heard",
	Description = "Ranged physical damage with the second-highest speed. "
		.. "Kite your target and never stop moving.",
	Color = Color3.fromRGB(96, 184, 124), -- forest green

	BaseStats = { Health = 115, Mana = 95, Attack = 20, Defense = 8, Speed = 20 },
	GrowthPerLevel = { Health = 11, Mana = 8, Attack = 2.6, Defense = 0.9, Speed = 0.22 },

	Moves = {
		{ Id = "PiercingShot", Name = "Piercing Shot", UnlockLevel = 1, Cooldown = 3, Kind = "Ranged",
			Description = "An arrow that pierces through every enemy in a line." },
		{ Id = "Multishot", Name = "Multishot", UnlockLevel = 1, Cooldown = 6, Kind = "Ranged",
			Description = "A fan of five arrows in a wide cone." },
		{ Id = "HuntersMark", Name = "Hunter's Mark", UnlockLevel = 4, Cooldown = 10, Kind = "Defense",
			Description = "Mark a target: it takes extra damage from you while marked." },
		{ Id = "EvasiveRoll", Name = "Evasive Roll", UnlockLevel = 8, Cooldown = 5, Kind = "Mobility",
			Description = "Roll away from danger and loose a quick shot." },
	},
}

-- Display / selection order. (Not a weapon type - never treat it as one.)
WeaponTypes.Order = {
	"Greatsword",
	"SwordAndShield",
	"Katana",
	"DualDaggers",
	"Scythe",
	"Wand",
	"Staff",
	"Bow",
}

return WeaponTypes
