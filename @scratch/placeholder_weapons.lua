--[[
	Nightfall Online - placeholder weapon Tools
	===========================================
	RUN THIS IN EDIT MODE (not during a playtest) via run_lua_code.

	Builds one Tool per weapon archetype (blocky, from Parts) and places them in
	ReplicatedStorage.Assets.Weapons. These are PLACEHOLDERS so the weapon visuals
	can be seen and tested before real models exist.

	They are drop-in replaceable: WeaponVisual clones whatever Tool sits in that
	folder under the archetype's name, so replacing these with real models needs
	no code changes.

	Existing contents of the folder are cleared first, so this can be re-run.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local assets = ReplicatedStorage:FindFirstChild("Assets")
if not assets then
	assets = Instance.new("Folder")
	assets.Name = "Assets"
	assets.Parent = ReplicatedStorage
end

local weapons = assets:FindFirstChild("Weapons")
if not weapons then
	weapons = Instance.new("Folder")
	weapons.Name = "Weapons"
	weapons.Parent = assets
end

for _, child in ipairs(weapons:GetChildren()) do
	child:Destroy()
end

-- Palette
local STEEL = Color3.fromRGB(188, 194, 206)
local DARK_STEEL = Color3