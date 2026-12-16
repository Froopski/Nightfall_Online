--[[
	Nightfall Online - HUDController
	================================
	The glue between the two ScreenGuis and the Character system.

		ClassSelectGui  - the join-time archetype picker. Shown only while the
		                  player is still bare-handed, then gone for good.
		CharacterHudGui - the always-on HUD: level badge, weapon name, XP bar,
		                  health bar, mana bar.

	BOTH GUIS ARE ALREADY IN PlayerGui. Roblox copies StarterGui into every
	player's PlayerGui on join, so this controller never clones or builds UI -
	it looks the ScreenGuis up by name and refreshes their text and properties
	at runtime.

	AUTHORITY: the server owns everything. This controller only READS through
	CharacterController, plus the one action that changes state (EquipStarter).
	Every getter used here is synchronous and nil-safe, so a refresh can run on
	any frame - including mid-load, where the getters return their defaults and
	the HUD just shows a level 1, empty-handed state without erroring.

	DATA SOURCE: WeaponTypes is the single source of truth for the eight
	archetypes. The class cards ship with placeholder text baked into the GUI;
	refreshClassCards() overwrites every label from the data module, so tuning a
	number in WeaponTypes is enough - the GUI never has to be edited.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Superbullet = require(ReplicatedStorage.Packages.Superbullet)

local ClientTypes = require(ReplicatedStorage.ClientSource.ClientTypes)

---- Shared
local WeaponTypes = require(ReplicatedStorage.SharedSource.Datas.WeaponTypes)
local RarityData = require(ReplicatedStorage.SharedSource.Datas.RarityData)
local WeaponItems = require(ReplicatedStorage.SharedSource.Datas.WeaponItems)

local HUDController = Superbullet.CreateController({
	Name = "HUDController",
})

---- Knit Controllers
local CharacterController: ClientTypes.CharacterController

---- Constants -------------------------------------------------------------

-- The five stat rows drawn on every class card, in display order. These are
-- both the WeaponTypes.BaseStats keys and the TextLabel names inside each
-- card's Stats frame.
local CARD_STAT_NAMES = { "Health", "Mana", "Attack", "Defense", "Speed" }

-- How long the card buttons stay locked after a failed equip attempt.
local RETRY_DELAY = 1.5

-- A resource exists in PlayerGui the moment the player joins, so this only
-- ever waits for the GUI itself to appear - it is not player state.
local GUI_TIMEOUT = 5

---- Module state (filled on the client thread in :SuperbulletStart) --------

local player = nil           -- Players.LocalPlayer, cached once
local selectGui = nil        -- ScreenGui: the join-time archetype picker
local hudGui = nil           -- ScreenGui: the always-on HUD
local selectRefs = nil       -- cached instances inside selectGui
local hudRefs = nil          -- cached instances inside hudGui
local hotbarRefs = nil       -- cached weapon slots inside hudGui.Root.WeaponBar
local equipPending = false   -- true while a choose request is in flight
local healthConnection = nil -- Humanoid.HealthChanged for the current body

---- Small helpers --------------------------------------------------------

-- Every child fetched below belongs to a ScreenGui that Roblox has already
-- copied into PlayerGui. They are static UI resources (never player state), so
-- a 5 second timeout is plenty to prove they exist.
local function child(parent, name)
	if not parent then
		return nil
	end
	return parent:WaitForChild(name, GUI_TIMEOUT)
end

local function setText(label, text)
	if label then
		label.Text = text
	end
end

-- A bar is a Frame whose Fill child spans the bar's width: keep the height at
-- 1 and let the width alone carry the value.
local function setBar(fill, fraction)
	if not fill then
		return
	end
	fill.Size = UDim2.fromScale(math.clamp(fraction, 0, 1), 1)
end

-- The live Humanoid of the local player's current body, or nil. This is called
-- from refresh code (signal handlers), so it must never yield - hence
-- FindFirstChildOfClass rather than WaitForChild.
local function getHumanoid()
	local currentPlayer = player
	if not currentPlayer then
		return nil
	end
	local character = currentPlayer.Character
	if not character then
		return nil
	end
	return character:FindFirstChildOfClass("Humanoid")
end

---- HUD refresh ----------------------------------------------------------
-- Every function below is nil-safe: the getters return safe defaults while the
-- save is still loading, and the cached instance references are guarded, so a
-- refresh can fire on any frame without erroring.

-- Level badge: the level, and the equipped weapon's name tinted by rarity.
local function refreshBadge()
	if not hudRefs then
		return
	end

	setText(hudRefs.levelNumber, tostring(CharacterController:GetLevel()))

	-- The concrete item reads better than the archetype ("Rusty Greatsword"
	-- instead of "Greatsword"), so prefer its Name and fall back to the
	-- archetype's DisplayName. "" when bare-handed.
	local item = CharacterController:GetWeaponItem()
	local definition = CharacterController:GetWeaponTypeDefinition()

	local displayName = ""
	local rarityColor = nil

	if type(item) == "table" then
		displayName = item.Name or ""

		-- Rarity is a string key into RarityData (Common / Uncommon / ...).
		local rarityRow = item.Rarity and RarityData[item.Rarity]
		if type(rarityRow) == "table" then
			rarityColor = rarityRow.Color
		end
	end

	if displayName == "" and type(definition) == "table" then
		displayName = definition.DisplayName or ""
	end

	-- The label is TextScaled, so a long item name shrinks to fit the badge
	-- rather than overflowing it.
	setText(hudRefs.weaponName, displayName)

	if hudRefs.weaponName then
		-- Tint by rarity; fall back to the colour the label was authored with.
		hudRefs.weaponName.TextColor3 = rarityColor or hudRefs.weaponNameColor
	end
end

-- XP bar: { Current, Needed, Fraction } from CharacterController.
local function refreshXp()
	if not hudRefs then
		return
	end

	local progress = CharacterController:GetXPProgress() or {}
	local current = progress.Current or 0
	local needed = progress.Needed or 0

	if needed <= 0 then
		-- Level cap: there is nothing left to fill.
		setBar(hudRefs.xpFill, 1)
		setText(hudRefs.xpText, "MAX")
		return
	end

	setBar(hudRefs.xpFill, progress.Fraction or 0)
	setText(hudRefs.xpText, string.format("%d / %d XP", current, needed))
end

-- Health bar: read live from the current Humanoid (the real, changing value).
local function refreshHealth()
	if not hudRefs then
		return
	end

	local humanoid = getHumanoid()
	if not humanoid then
		-- No body yet (mid-respawn): draw well-formed zeros, never a divide
		-- by zero.
		setBar(hudRefs.healthFill, 0)
		setText(hudRefs.healthText, "0 / 0")
		return
	end

	local maxHealth = math.max(humanoid.MaxHealth, 1)
	setBar(hudRefs.healthFill, humanoid.Health / maxHealth)
	setText(
		hudRefs.healthText,
		string.format("%d / %d", math.floor(humanoid.Health), math.floor(humanoid.MaxHealth))
	)
end

-- Mana bar: there is no runtime mana value yet, so the pool is drawn full at
-- the archetype's MaxMana. GetStatValue returns nil when bare-handed.
local function refreshMana()
	if not hudRefs then
		return
	end

	local maxMana = CharacterController:GetStatValue("MaxMana") or 0
	local shown = math.floor(maxMana)

	-- No pool to show (bare-handed) -> leave the bar empty instead of
	-- implying a full bar of nothing.
	setBar(hudRefs.manaFill, shown > 0 and 1 or 0)
	setText(hudRefs.manaText, string.format("%d / %d", shown, shown))
end

-- [typeId] = true for every archetype whose starter weapon is in the backpack.
local function ownedArchetypes()
	local data = CharacterController:GetRawData()
	local owned = {}

	local inventory = type(data) == "table" and data.Inventory or nil
	local slots = type(inventory) == "table" and inventory.Slots or nil
	if type(slots) ~= "table" then
		return owned
	end

	for _, item in ipairs(slots) do
		if type(item) == "table" and (item.Qty or 0) > 0 then
			local definition = WeaponItems.GetItem(item.Id)
			if type(definition) == "table" and type(definition.Type) == "string" then
				owned[definition.Type] = true
			end
		end
	end

	return owned
end

--[[ The weapon hotbar: the equipped slot glows in its archetype colour, the
	rest stay dark. A slot the player does not own a weapon for is dimmed. ]]
local function refreshHotbar()
	if not hotbarRefs then
		return
	end

	local equipped = CharacterController:GetWeaponType()
	local owned = ownedArchetypes()

	for typeId, slot in pairs(hotbarRefs.slots) do
		local definition = WeaponTypes[typeId]
		local accent = (type(definition) == "table" and definition.Color) or Color3.fromRGB(140, 136, 200)
		local isEquipped = typeId == equipped
		local isOwned = owned[typeId] == true

		if slot.stroke then
			slot.stroke.Color = isEquipped and accent or Color3.fromRGB(72, 68, 110)
			slot.stroke.Thickness = isEquipped and 2.6 or 1.4
		end

		slot.button.BackgroundColor3 = isEquipped and Color3.fromRGB(46, 42, 84) or slot.baseColor

		-- Owned and equipped: solid. Owned but not equipped: slightly faded.
		-- No weapon of that archetype: heavily faded, so it reads as empty.
		if isEquipped then
			slot.button.BackgroundTransparency = 0
		elseif isOwned then
			slot.button.BackgroundTransparency = slot.baseTransparency
		else
			slot.button.BackgroundTransparency = 0.55
		end

		if slot.icon then
			slot.icon.ImageTransparency = isOwned and 0 or 0.65
		end
	end
end

local function refreshHud()
	refreshBadge()
	refreshXp()
	refreshHealth()
	refreshMana()
	refreshHotbar()
end

---- Health hook ---------------------------------------------------------

-- Hook the current body's Humanoid so damage and healing redraw the bar live.
-- Called once at start and again on every respawn, so the previous connection
-- is always dropped first.
local function hookCharacter(character)
	if healthConnection then
		healthConnection:Disconnect()
		healthConnection = nil
	end

	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		healthConnection = humanoid.HealthChanged:Connect(function()
			refreshHealth()
		end)
	end

	-- Draw the new body's health straight away (a respawn resets it to full).
	refreshHealth()
end

---- Class select screen -------------------------------------------------

--[[ There is no class pick any more: every player is handed one starter of
	each archetype and starts holding a default one (StarterLoadout on the
	server), so this screen is never shown. It is kept - and can still be brought
	up with ShowSelectScreen - but no join path reveals it.

	IMPORTANT: previously this showed while the player was bare-handed, which
	fired during the seconds before the save arrived and asked every new player
	to pick an archetype. Removing that trigger is the fix. ]]
local function updateSelectVisibility()
	if not selectGui or not selectGui.Parent then
		return
	end

	selectGui.Enabled = false
end

-- The GUI ships placeholder text, so every card is rebuilt from WeaponTypes:
--   Name  = DisplayName
--   Role  = Role
--   Stats = "Health  160", "Mana  60", ... (BaseStats)
local function refreshClassCards()
	if not selectRefs then
		return
	end

	for _, typeId in ipairs(WeaponTypes.Order) do
		local definition = WeaponTypes[typeId]
		local card = selectRefs.cards[typeId]

		if card and type(definition) == "table" then
			setText(card.name, definition.DisplayName or typeId)
			setText(card.role, definition.Role or "")

			local baseStats = definition.BaseStats
			if type(baseStats) == "table" then
				for _, statName in ipairs(CARD_STAT_NAMES) do
					local value = baseStats[statName]
					if value ~= nil then
						setText(card.stats[statName], statName .. "  " .. tostring(value))
					end
				end
			end
		end
	end
end

-- The small "why did that not work" line at the bottom of the picker.
local function clearStatus()
	if selectRefs and selectRefs.status then
		selectRefs.status.Visible = false
		selectRefs.status.Text = ""
	end
end

local function showStatus(message)
	if not selectRefs or not selectRefs.status then
		return
	end

	selectRefs.status.Text = message
	selectRefs.status.Visible = true
end

-- Lock / unlock every card button while a request is in flight. Active = false
-- stops the button reacting to input; equipPending is the hard guard, so even a
-- very fast double-click cannot queue two equip requests.
local function setChooseButtonsActive(active)
	if not selectRefs then
		return
	end

	for _, card in ipairs(selectRefs.cardOrder) do
		if card.button then
			card.button.Active = active
		end
	end
end

-- Choosing an archetype: ask the server (via CharacterController) to equip that
-- archetype's starter weapon, then react to the answer.
local function handleChoose(typeId)
	-- Defensive: only a real archetype id string may reach the server.
	if type(typeId) ~= "string" or typeId == "" then
		return
	end

	if equipPending then
		return -- a request is already in flight
	end

	clearStatus()

	local promise = CharacterController:EquipStarter(typeId)
	if not promise then
		-- EquipStarter returns (nil, "unknown archetype") when the type id has
		-- no starter weapon, so there is nothing to wait for.
		showStatus("Unknown archetype")
		return
	end

	-- Lock the cards until the server answers.
	equipPending = true
	setChooseButtonsActive(false)

	promise:andThen(function(ok, err)
		equipPending = false

		if ok then
			-- Equipped. The picker's job is done - hand the screen to the HUD.
			setChooseButtonsActive(true)
			clearStatus()
			if selectGui and selectGui.Parent then
				selectGui.Enabled = false
			end
			refreshHud()
		else
			-- Stay on the picker and say why, then let them try again shortly.
			showStatus(err or "Could not equip")
			task.delay(RETRY_DELAY, function()
				setChooseButtonsActive(true)
			end)
		end
	end):catch(function(...)
		-- The request itself failed (network / server error).
		equipPending = false
		showStatus("Could not equip")
		task.delay(RETRY_DELAY, function()
			setChooseButtonsActive(true)
		end)
	end)
end

---- Binding the GUIs ----------------------------------------------------

-- Cache the HUD instances once, so a refresh never searches the tree again.
local function bindHud(gui)
	local root = child(gui, "Root")
	local levelBadge = child(root, "LevelBadge")
	local xpBar = child(root, "XpBar")
	local healthBar = child(root, "HealthBar")
	local manaBar = child(root, "ManaBar")

	local weaponName = child(levelBadge, "WeaponName")

	return {
		levelNumber = child(levelBadge, "LevelNumber"),
		weaponName = weaponName,
		-- The colour the badge label was authored with: the fallback when the
		-- equipped weapon has no rarity colour.
		weaponNameColor = (weaponName and weaponName.TextColor3) or Color3.fromRGB(255, 255, 255),

		xpFill = child(xpBar, "Fill"),
		xpText = child(xpBar, "XpText"),

		healthFill = child(healthBar, "Fill"),
		healthText = child(healthBar, "HealthText"),

		manaFill = child(manaBar, "Fill"),
		manaText = child(manaBar, "ManaText"),
	}
end

-- Cache the picker instances and wire every card's ChooseButton. Cards are
-- addressed by archetype id - the card Frame's Name IS the type id, e.g.
-- Cards.Greatsword, Cards.SwordAndShield, ...
local function bindSelect(gui)
	local root = child(gui, "Root")
	local cardsFrame = child(root, "Cards")

	local refs = {
		root = root,
		status = child(root, "Status"),
		cards = {}, -- [typeId] = card refs
		cardOrder = {}, -- the same cards as a list, for locking all buttons
	}

	for _, typeId in ipairs(WeaponTypes.Order) do
		local frame = child(cardsFrame, typeId)
		if frame then
			local statsFrame = child(frame, "Stats")

			local card = {
				frame = frame,
				name = child(frame, "Name"),
				role = child(frame, "Role"),
				stats = {}, -- [statName] = TextLabel
				button = child(frame, "ChooseButton"),
			}

			if statsFrame then
				for _, statName in ipairs(CARD_STAT_NAMES) do
					card.stats[statName] = child(statsFrame, statName)
				end
			end

			if card.button then
				-- Activated also covers gamepad and touch, so it is preferred
				-- over MouseButton1Click.
				card.button.Activated:Connect(function()
					handleChoose(typeId)
				end)
			end

			refs.cards[typeId] = card
			refs.cardOrder[#refs.cardOrder + 1] = card
		end
	end

	return refs
end

--[[ Equips the starter weapon of an archetype (a click on the weapon hotbar).

	Server-authoritative: CharacterController:EquipStarter -> the EquipWeapon
	remote -> WeaponEquip.Equip, which checks ownership and applies the stats.
	`equipPending` is the guard so a fast double-click cannot queue two calls. ]]
local function requestEquip(typeId)
	if type(typeId) ~= "string" or typeId == "" or equipPending then
		return
	end

	-- Already holding this archetype: nothing to ask the server for.
	if CharacterController:GetWeaponType() == typeId then
		return
	end

	local promise = CharacterController:EquipStarter(typeId)
	if not promise then
		return -- unknown archetype (no starter weapon for it)
	end

	equipPending = true

	promise:andThen(function(ok, err)
		equipPending = false

		if ok then
			refreshHud()
		else
			-- Most often "weapon not owned": the player has no weapon of that
			-- archetype yet. Nothing changes and the slot stays dim.
			showStatus(tostring(err or ""))
			task.delay(RETRY_DELAY, clearStatus)
		end
	end):catch(function()
		equipPending = false
	end)
end

-- Caches the eight weapon slots and wires each one's click / tap.
-- The slots live in hudGui.Root.WeaponBar, named after their archetype id.
local function bindWeaponBar(gui)
	local root = child(gui, "Root")
	local bar = child(root, "WeaponBar")
	if not bar then
		return nil
	end

	local refs = {
		bar = bar,
		slots = {}, -- [typeId] = slot refs
		order = {},
	}

	for _, typeId in ipairs(WeaponTypes.Order) do
		local button = bar:FindFirstChild(typeId)
		if button and button:IsA("TextButton") then
			local slot = {
				button = button,
				icon = button:FindFirstChild("Icon"),
				stroke = button:FindFirstChild("Stroke"),
				baseColor = button.BackgroundColor3,
				baseTransparency = button.BackgroundTransparency,
			}

			-- Number labels from the first layout: the hotbar is click-driven now
			-- (1-8 belong to Roblox's tool bar), so drop any that are still there.
			local leftoverKey = button:FindFirstChild("Key")
			if leftoverKey then
				leftoverKey:Destroy()
			end

			if slot.icon then
				slot.icon.Size = UDim2.fromScale(0.92, 0.92)
			end

			-- Activated covers mouse, touch and gamepad.
			button.Activated:Connect(function()
				requestEquip(typeId)
			end)

			refs.slots[typeId] = slot
			refs.order[#refs.order + 1] = slot
		end
	end

	return refs
end

---- Public API ----------------------------------------------------------

-- The join-time archetype picker, or nil until it is found in PlayerGui.
function HUDController:GetSelectScreen()
	return selectGui
end

-- The always-on HUD ScreenGui, or nil until it is found in PlayerGui.
function HUDController:GetHud()
	return hudGui
end

-- Re-read WeaponTypes into the eight class cards.
function HUDController:RefreshClassCards()
	refreshClassCards()
end

-- Re-draw every HUD element (level, weapon, XP, health, mana). Safe to call
-- at any time: it never yields and never errors on missing data.
function HUDController:RefreshHud()
	refreshHud()
end

-- Bring the archetype picker back up (e.g. from a "change archetype" button).
function HUDController:ShowSelectScreen()
	if selectGui and selectGui.Parent then
		selectGui.Enabled = true
	end
end

function HUDController:HideSelectScreen()
	if selectGui and selectGui.Parent then
		selectGui.Enabled = false
	end
end

---- Lifecycle -----------------------------------------------------------

function HUDController:SuperbulletStart()
	-- WaitForChild yields, so everything below runs on its own thread and
	-- :SuperbulletStart() returns immediately.
	task.spawn(function()
		player = Players.LocalPlayer

		-- Player-specific container: never time out on it.
		local playerGui = player:WaitForChild("PlayerGui")

		-- Roblox already copied StarterGui into PlayerGui for this player, so
		-- the two ScreenGuis are here. Nothing is cloned - we only look them up.
		local foundSelect = playerGui:WaitForChild("ClassSelectGui", GUI_TIMEOUT)
		local foundHud = playerGui:WaitForChild("CharacterHudGui", GUI_TIMEOUT)

		if foundSelect and foundSelect:IsA("ScreenGui") then
			selectGui = foundSelect
		end
		if foundHud and foundHud:IsA("ScreenGui") then
			hudGui = foundHud
		end

		-- 1. Cache the instances once (and wire the card buttons).
		if selectGui then
			selectRefs = bindSelect(selectGui)
		end
		if hudGui then
			hudRefs = bindHud(hudGui)
			hotbarRefs = bindWeaponBar(hudGui)
		end

		-- 2. Fill the class cards from WeaponTypes - the GUI text is placeholder.
		refreshClassCards()

		-- 3. The picker only shows while the player has no weapon yet.
		--    The save is usually still loading at this moment, so start HIDDEN
		--    and let the first Changed (fired once the profile arrives) reveal
		--    it. A returning player never sees it flash.
		if selectGui then
			selectGui.Enabled = false
			updateSelectVisibility()
		end

		-- 4. One subscription drives the whole HUD: every weapon / level / XP /
		--    stat change fires Changed.
		CharacterController.Changed:Connect(function()
			refreshHud()
			updateSelectVisibility()
		end)

		-- 5. Live health for the current body, re-hooked on every respawn.
		player.CharacterAdded:Connect(function(character)
			hookCharacter(character)
		end)
		hookCharacter(player.Character)

		-- 6. Draw the first frame (all getters are safe even mid-load).
		refreshHud()

		-- Re-check once after the listener is in place: if the save arrived in
		-- the gap between step 3 and step 4 we would otherwise miss the Changed
		-- that fired for it, and a new player would never see the picker.
		updateSelectVisibility()
	end)
end

function HUDController:SuperbulletInit()
	---- Knit Controllers
	CharacterController = Superbullet.GetController("CharacterController")
end

return HUDController
