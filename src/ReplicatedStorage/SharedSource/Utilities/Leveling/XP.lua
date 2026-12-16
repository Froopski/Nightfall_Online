--[[
	Nightfall Online - XP Curve
	===========================
	The single source of truth for how much XP a level needs.

		XP to go from L -> L+1  =  floor(BASE * L^EXPONENT)
			L1 -> 100, L2 -> 282, L3 -> 519, L4 -> 800, ...

	Both client (XP bar) and server (level up loop) read this module, so the
	numbers can never drift apart.
]]

local XP = {}

XP.MAX_LEVEL = 50
XP.BASE = 100
XP.EXPONENT = 1.5

--[[ Returns the XP required to go from `level` to `level + 1`.
	Returns 0 for the max level. ]]
function XP.GetXPForLevel(level)
	level = math.max(1, math.floor(level))
	if level >= XP.MAX_LEVEL then
		return 0
	end
	return math.floor(XP.BASE * (level ^ XP.EXPONENT))
end

--[[ Total XP needed to REACH `level` from level 1 (level 1 = 0). ]]
function XP.GetTotalXPForLevel(level)
	level = math.max(1, math.floor(level))
	local total = 0
	for l = 1, level - 1 do
		total += XP.GetXPForLevel(l)
	end
	return total
end

--[[ Converts total lifetime XP into a level (capped at MAX_LEVEL). ]]
function XP.GetLevelFromTotalXP(totalXP)
	local level = 1
	local remaining = math.max(0, totalXP)
	while level < XP.MAX_LEVEL do
		local needed = XP.GetXPForLevel(level)
		if remaining < needed then
			break
		end
		remaining -= needed
		level += 1
	end
	return level, remaining
end

--[[ Progress inside the current level.
	Returns { Current, Needed, Fraction } - Fraction is 0..1 for the XP bar. ]]
function XP.GetProgress(xp, level)
	local needed = XP.GetXPForLevel(level)
	if needed <= 0 then
		-- Max level: full bar.
		return { Current = 0, Needed = 0, Fraction = 1 }
	end
	local current = math.clamp(xp, 0, needed)
	return {
		Current = current,
		Needed = needed,
		Fraction = current / needed,
	}
end

return XP
