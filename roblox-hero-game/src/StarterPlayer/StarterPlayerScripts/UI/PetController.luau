-- Петы: окно яйца с ШАНСАМИ выпадения (требование Roblox), инвентарь,
-- экипировка, коллекция. Плюс отрисовка петов, которые летают за игроками
-- (по атрибуту EquippedPets; только визуал на клиенте).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Remotes = require(Shared.Remotes)
local Pets = require(Shared.Config.Pets)
local Rarities = require(Shared.Config.Rarities)
local Worlds = require(Shared.Config.Worlds)
local Widgets = require(script.Parent.Widgets)
local State = require(script.Parent.State)
local HudController = require(script.Parent.HudController)

local PetController = {}

local Colors = Widgets.Colors
local panel

-- ===== Окно =====

local function eggCard(egg, data, order)
	local lines = {}
	for _, entry in ipairs(egg.pool) do
		local pet = Pets.list[entry.id]
		local rarity = Rarities.get(pet.rarity)
		table.insert(lines, string.format("%s (%s) — %s%%  •  %s", pet.name, rarity.name, tostring(entry.chance), Pets.describeBoosts(pet.boosts)))
	end

	local card = Widgets.card(panel.content, 60 + #lines * 20, order)
	Widgets.label({
		Text = string.format("🥚 %s — %d 💎  (мир %d)", egg.name, egg.price, egg.world or 1),
		TextSize = 20,
		Size = UDim2.new(1, -150, 0, 24),
		Parent = card,
	})
	Widgets.label({
		Text = "Шансы выпадения:\n" .. table.concat(lines, "\n"),
		TextSize = 14,
		TextColor3 = Colors.muted,
		TextYAlignment = Enum.TextYAlignment.Top,
		Position = UDim2.fromOffset(0, 28),
		Size = UDim2.new(1, -150, 0, 24 + #lines * 20),
		Parent = card,
	})
	local eggWorld = egg.world or 1
	local worldOpen = Worlds.isUnlocked(eggWorld, data.highestLevelCleared)
	local canAfford = worldOpen and (egg.currency == "crystals" and data.crystals or data.coins) >= egg.price
	Widgets.button(worldOpen and "Открыть" or ("🔒 Мир " .. eggWorld), worldOpen and function()
		Remotes.get("OpenEgg"):FireServer(egg.id)
	end or nil, {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, 0, 0, 0),
		Size = UDim2.fromOffset(140, 44),
		BackgroundColor3 = canAfford and Colors.accent or Colors.disabled,
		TextColor3 = canAfford and Color3.new(0, 0, 0) or Colors.text,
		Parent = card,
	})
end

local function render()
	local data = State.data
	if not panel or not data then
		return
	end
	Widgets.clear(panel.content)
	local computed = data.computed or {}
	local boosts = computed.boosts or {}

	local order = 0
	local function nextOrder()
		order += 1
		return order
	end

	Widgets.label({
		Text = string.format(
			"Слоты: %d/%d  •  Бонусы: %s  (в дуэлях не работают)",
			#data.equippedPets,
			computed.petSlots or 1,
			Pets.describeBoosts(boosts)
		),
		TextSize = 15,
		TextColor3 = Colors.muted,
		Size = UDim2.new(1, 0, 0, 36),
		LayoutOrder = nextOrder(),
		Parent = panel.content,
	})

	Widgets.sectionTitle(panel.content, "Яйца", nextOrder())
	for _, eggId in ipairs(Pets.EGG_ORDER) do
		eggCard(Pets.Eggs[eggId], data, nextOrder())
	end

	Widgets.sectionTitle(panel.content, string.format("Мои петы (%d)", #data.ownedPets), nextOrder())
	if #data.ownedPets == 0 then
		Widgets.label({
			Text = "Пока нет петов. Кристаллы падают с мирового босса и из наград.",
			TextSize = 15,
			TextColor3 = Colors.muted,
			LayoutOrder = nextOrder(),
			Parent = panel.content,
		})
	end
	-- Сначала надетые, потом по редкости
	local sorted = table.clone(data.ownedPets)
	local rarityIndex = {}
	for i, rarity in ipairs(Rarities.ORDER) do
		rarityIndex[rarity] = i
	end
	table.sort(sorted, function(a, b)
		local ea = table.find(data.equippedPets, a.uid) ~= nil
		local eb = table.find(data.equippedPets, b.uid) ~= nil
		if ea ~= eb then
			return ea
		end
		local ra = Pets.list[a.id] and rarityIndex[Pets.list[a.id].rarity] or 0
		local rb = Pets.list[b.id] and rarityIndex[Pets.list[b.id].rarity] or 0
		if ra ~= rb then
			return ra > rb
		end
		return a.uid < b.uid
	end)

	for _, owned in ipairs(sorted) do
		local pet = Pets.list[owned.id]
		if pet then
			local equipped = table.find(data.equippedPets, owned.uid) ~= nil
			local rarity = Rarities.get(pet.rarity)
			local card = Widgets.card(panel.content, 52, nextOrder())
			Widgets.label({
				Text = string.format("%s  •  %s", pet.name, rarity.name),
				TextColor3 = rarity.color,
				TextSize = 17,
				Size = UDim2.new(1, -130, 0, 20),
				Parent = card,
			})
			Widgets.label({
				Text = Pets.describeBoosts(pet.boosts),
				TextSize = 14,
				TextColor3 = Colors.muted,
				Position = UDim2.fromOffset(0, 20),
				Size = UDim2.new(1, -130, 0, 18),
				Parent = card,
			})
			Widgets.button(equipped and "Снять" or "Надеть", function()
				Remotes.get(equipped and "UnequipPet" or "EquipPet"):FireServer(owned.uid)
			end, {
				AnchorPoint = Vector2.new(1, 0.5),
				Position = UDim2.new(1, 0, 0.5, 0),
				Size = UDim2.fromOffset(120, 34),
				BackgroundColor3 = equipped and Colors.disabled or Colors.good,
				Parent = card,
			})
		end
	end

	-- Книга коллекции
	local have = {}
	for _, owned in ipairs(data.ownedPets) do
		have[owned.id] = true
	end
	local collected = 0
	for _, petId in ipairs(Pets.ORDER) do
		if have[petId] then
			collected += 1
		end
	end
	Widgets.sectionTitle(panel.content, string.format("Коллекция (%d/%d)", collected, #Pets.ORDER), nextOrder())
	for _, petId in ipairs(Pets.ORDER) do
		local pet = Pets.list[petId]
		local rarity = Rarities.get(pet.rarity)
		Widgets.label({
			Text = string.format("%s %s — %s", have[petId] and "✅" or "❔", have[petId] and pet.name or "???", rarity.name),
			TextColor3 = have[petId] and rarity.color or Colors.muted,
			TextSize = 16,
			LayoutOrder = nextOrder(),
			Parent = panel.content,
		})
	end
end

-- ===== Петы, летающие за игроками =====

local followers = {} -- [player] = { parts }
local petsFolder

local function getPetsFolder()
	if not petsFolder or not petsFolder.Parent then
		petsFolder = Instance.new("Folder")
		petsFolder.Name = "LocalPets"
		petsFolder.Parent = workspace
	end
	return petsFolder
end

local function makePetModel(pet)
	local body = Instance.new("Part")
	body.Name = pet.id
	body.Shape = Enum.PartType.Ball
	body.Size = Vector3.one * (pet.size or 1.5)
	body.Color = pet.color
	body.Material = pet.glow and Enum.Material.Neon or Enum.Material.SmoothPlastic
	body.Anchored = true
	body.CanCollide = false
	body.CanQuery = false
	body.CanTouch = false
	body.CastShadow = false

	local tag = Instance.new("BillboardGui")
	tag.Size = UDim2.fromOffset(110, 20)
	tag.StudsOffset = Vector3.new(0, (pet.size or 1.5) / 2 + 0.8, 0)
	tag.MaxDistance = 50
	tag.Parent = body
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Font = Widgets.FONT
	label.TextScaled = true
	label.TextStrokeTransparency = 0.4
	label.TextColor3 = Rarities.get(pet.rarity).color
	label.Text = pet.name
	label.Parent = tag

	body.Parent = getPetsFolder()
	return body
end

local function rebuildFollowers(plr)
	local existing = followers[plr]
	if existing then
		for _, part in ipairs(existing.parts) do
			part:Destroy()
		end
	end
	local parts = {}
	local ids = plr:GetAttribute("EquippedPets") or ""
	for id in string.gmatch(ids, "[^,]+") do
		local pet = Pets.list[id]
		if pet then
			table.insert(parts, makePetModel(pet))
		end
	end
	followers[plr] = { parts = parts }
end

local function watchPlayer(plr)
	plr:GetAttributeChangedSignal("EquippedPets"):Connect(function()
		rebuildFollowers(plr)
	end)
	rebuildFollowers(plr)
end

local function updateFollowers(dt)
	local t = os.clock()
	for plr, entry in pairs(followers) do
		local character = plr.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		for index, part in ipairs(entry.parts) do
			if root then
				-- Петы держатся позади и чуть сбоку, покачиваясь
				local side = (index % 2 == 1) and 1 or -1
				local row = math.ceil(index / 2)
				local offset = CFrame.new(side * 2.8, 0.5 + math.sin(t * 3 + index) * 0.4, 2.5 + row * 1.5)
				local goal = root.CFrame * offset
				local current = part.CFrame
				if (current.Position - goal.Position).Magnitude > 40 then
					part.CFrame = goal -- телепортировался — догоняем мгновенно
				else
					part.CFrame = current:Lerp(goal, math.clamp(dt * 8, 0, 1))
				end
				part.Transparency = 0
			else
				part.Transparency = 1
			end
		end
	end
end

function PetController.init()
	panel = Widgets.createPanel("pets", "Петы")
	HudController.addMenuButton("🐾 Петы", 3, function()
		Widgets.togglePanel("pets")
	end)
	State.onChange(render)

	Remotes.get("EggResult").OnClientEvent:Connect(function(payload)
		if type(payload) ~= "table" then
			return
		end
		local pet = Pets.list[payload.petId]
		if pet then
			local rarity = Rarities.get(pet.rarity)
			HudController.showBanner(string.format("🥚 Выпал: %s!\n%s", pet.name, rarity.name), 3, rarity.color)
		end
	end)

	for _, plr in ipairs(Players:GetPlayers()) do
		watchPlayer(plr)
	end
	Players.PlayerAdded:Connect(watchPlayer)
	Players.PlayerRemoving:Connect(function(plr)
		local entry = followers[plr]
		if entry then
			for _, part in ipairs(entry.parts) do
				part:Destroy()
			end
		end
		followers[plr] = nil
	end)

	RunService.RenderStepped:Connect(updateFollowers)
end

return PetController
