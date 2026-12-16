--[[
	CharacterService - PlayerSetup
	==============================
	Owns the "profile loaded -> hook character -> apply stats" lifecycle, and is
	the single place where the derived stat block reaches a Humanoid.

	TWO THINGS HAVE TO HAPPEN FOR EVERY PLAYER
	1. When the save profile finishes loading, start listening for characters
	   (Player.CharacterAdded) so every future spawn gets its stats.
	2. Whenever the equipped weapon or the level changes, re-apply stats to the
	   character that is alive right now (ApplyStats).

	BOTH paths end in ApplyStats(player), which is idempotent: safe to call from
	a spawn, a weapon swap and a level up in any order.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Superbullet = require(ReplicatedStorage.Packages.Superbullet)

local ServerTypes = require(ServerScriptService.ServerSource.ServerTypes)

local module = {}

---- Datas

-- [player] = true once that player's profile has been hooked.
-- Weak keys: entries disappear on their own when the Player is destroyed, and
-- the guard stops a repeated ProfileLoaded from hooking the same player twice.
local hookedPlayers = setmetatable({}, { __mode = "k" })

---- Superbullet Services
local CharacterService: ServerTypes.CharacterService
local ProfileService: ServerTypes.ProfileService

---- Components
local Accessor

---- Internal helpers -----------------------------------------------------

--[[ Pushes stats onto a character once its Humanoid exists.

	Task-spawned because waiting for the Humanoid would otherwise block whoever
	caused the spawn (Knit, the character loader, ...). The wait has no timeout:
	this is a player-specific instance and the client may take its time - a timed
	wait would just fail on a slow join. ]]
local function applyStatsWhenReady(player, character)
	task.spawn(function()
		local ok, err = pcall(function()
			character:WaitForChild("Humanoid")
		end)

		if not ok then
			warn("[CharacterService] could not wait for Humanoid:", err)
			return
		end

		module.ApplyStats(player)
	end)
end

---- Public API -----------------------------------------------------------

--[[ Applies the derived stat block to the player's current Humanoid.

	Never yields and never errors out: it simply does nothing when no weapon is
	equipped (Roblox defaults stay) or when there is no living character - the
	next spawn or weapon/level change will pick it up. ]]
function module.ApplyStats(player)
	if player == nil then
		return
	end

	-- No weapon equipped yet -> there is nothing to derive. Leave the Roblox
	-- defaults (100 health, 16 walk speed) untouched.
	local stats = Accessor.GetStatBlock(player, nil)
	if stats == nil then
		return
	end

	local character = player.Character
	if character == nil then
		return
	end

	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if humanoid == nil then
		-- Character is still streaming in; the CharacterAdded path will get it.
		return
	end

	-- Calculator.Calculate returns RAW values (growth is fractional, e.g.
	-- +0.15 speed per level), so round here: Humanoid.MaxHealth and WalkSpeed
	-- must be whole / sane numbers.
	humanoid.MaxHealth = math.floor(stats.MaxHealth)
	humanoid.WalkSpeed = math.floor(stats.Speed + 0.5)

	-- Heal to full. MaxHealth was just rewritten, so this also covers the case
	-- where the character was left above its new maximum.
	humanoid.Health = humanoid.MaxHealth
end

--[[ Called once per player when their save profile becomes available.

	Hooks CharacterAdded so every future spawn is covered, and applies stats to
	the character that may already be standing there. ]]
function module.OnProfileLoaded(player)
	if hookedPlayers[player] then
		return
	end
	hookedPlayers[player] = true

	-- A fresh spawn starts from Roblox defaults, so stats have to be re-applied
	-- on every CharacterAdded - not just the first one.
	player.CharacterAdded:Connect(function(character)
		applyStatsWhenReady(player, character)
	end)

	-- The player may already be alive (profile loaded after the character
	-- spawned, or after a respawn while loading).
	if player.Character ~= nil then
		applyStatsWhenReady(player, player.Character)
	end
end

---- Lifecycle -----------------------------------------------------------

function module.Start()
	-- 1. Hook the signal FIRST, then sweep. In the other order, a profile that
	--    finishes loading during the sweep would be missed by both.
	ProfileService.ProfileLoaded:Connect(function(player)
		module.OnProfileLoaded(player)
	end)

	-- 2. Players whose profile is already loaded (they joined before this
	--    component started, so ProfileLoaded has already fired for them).
	for _, player in ipairs(Players:GetPlayers()) do
		if ProfileService.Profiles[player] ~= nil then
			module.OnProfileLoaded(player)
		end
	end

	-- 3. Drop tracking when a player leaves. (The weak keys would clean up
	--    eventually anyway; this releases the entry immediately.)
	Players.PlayerRemoving:Connect(function(player)
		hookedPlayers[player] = nil
	end)
end

function module.Init()
	---- Superbullet Services
	-- Fetching our own service is the supported way for a component to reach
	-- the parent table (and its Accessor / Components).
	CharacterService = Superbullet.GetService("CharacterService")
	ProfileService = Superbullet.GetService("ProfileService")

	---- Components
	Accessor = CharacterService.Accessor
end

return module
