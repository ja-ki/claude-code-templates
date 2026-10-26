-- Строитель миров-хабов из Part'ов (заглушка вместо карты из Studio).
--
-- Схема хаба (вид сверху, север = +Z):
--
--              [ ВОРОТА В СЛЕДУЮЩИЙ МИР ]            z = +100
--   [Мир.босс]  [Ур.1]  [Ур.2]  [👑 Ур.3]            z = +55
--   [Дуэли]          ║ дорожка ║        [Награды]    z = +10
--   [Герои]          ║         ║        [Яйца]       z = -45
--                    [ СПАВН ]                       z = -85
--              [ ворота в прошлый мир ]              z = -108
--   по краям — декор мира (город / лёд / вулкан) и забор.
--
-- Если в workspace.Map есть модель World_<id>, построенная вручную, код
-- ничего не строит, а только «оживляет» Part'ы с именами:
--   SpawnPad, HeroShop, EggShop, DuelStation, RewardsBoard, WorldBossPortal,
--   LevelPortal_<номер уровня>, NextGate, PrevGate.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CollectionService = game:GetService("CollectionService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Worlds = require(Shared.Config.Worlds)
local Levels = require(Shared.Config.Levels)

local WorldBuilder = {}

local PROMPT_KEY = Enum.KeyCode.F -- E занята способностью

-- ===== Базовые помощники =====

local function part(parent, props)
	local p = Instance.new("Part")
	p.Anchored = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Material = Enum.Material.SmoothPlastic
	for key, value in pairs(props) do
		p[key] = value
	end
	p.Parent = parent
	return p
end

local function folder(parent, name)
	local f = Instance.new("Model")
	f.Name = name
	f.Parent = parent
	return f
end

-- Табличка-надпись над Part'ом (клиент может менять текст у себя)
local function sign(adornee, text, color, offsetY, width)
	local gui = adornee:FindFirstChild("Sign")
	if not gui then
		gui = Instance.new("BillboardGui")
		gui.Name = "Sign"
		gui.Size = UDim2.fromOffset(width or 220, 50)
		gui.StudsOffset = Vector3.new(0, offsetY or 4, 0)
		gui.MaxDistance = 160
		gui.Parent = adornee
		local label = Instance.new("TextLabel")
		label.Name = "Label"
		label.BackgroundTransparency = 1
		label.Size = UDim2.fromScale(1, 1)
		label.Font = Enum.Font.FredokaOne
		label.TextScaled = true
		label.TextStrokeTransparency = 0.2
		label.Parent = gui
	end
	gui.Label.Text = text
	gui.Label.TextColor3 = color or Color3.new(1, 1, 1)
	return gui
end

local function prompt(parent, actionText, objectText, onTriggered)
	local p = Instance.new("ProximityPrompt")
	p.Name = "Prompt"
	p.ActionText = actionText
	p.ObjectText = objectText
	p.HoldDuration = 0
	p.MaxActivationDistance = 14
	p.RequiresLineOfSight = false
	p.KeyboardKeyCode = PROMPT_KEY
	p.GamepadKeyCode = Enum.KeyCode.DPadUp
	p.Parent = parent
	p.Triggered:Connect(function(player)
		local ok, err = pcall(onTriggered, player)
		if not ok then
			warn("[WorldBuilder] Ошибка в обработчике «" .. actionText .. "»: " .. tostring(err))
		end
	end)
	return p
end

-- Арка-портал. Возвращает внутреннюю светящуюся «плёнку» (Part "Portal")
local function arch(parent, name, cframe, width, height, frameColor, portalColor)
	local model = folder(parent, name)
	for _, side in ipairs({ -1, 1 }) do
		part(model, {
			Name = "Pillar",
			Size = Vector3.new(2, height, 2),
			CFrame = cframe * CFrame.new(side * width / 2, height / 2, 0),
			Color = frameColor,
			Material = Enum.Material.Slate,
		})
	end
	part(model, {
		Name = "Top",
		Size = Vector3.new(width + 2, 2, 2.4),
		CFrame = cframe * CFrame.new(0, height + 1, 0),
		Color = frameColor,
		Material = Enum.Material.Slate,
	})
	local portal = part(model, {
		Name = "Portal",
		Size = Vector3.new(width - 2, height - 0.5, 0.4),
		CFrame = cframe * CFrame.new(0, height / 2, 0),
		Color = portalColor,
		Material = Enum.Material.Neon,
		Transparency = 0.35,
		CanCollide = false,
	})
	model.PrimaryPart = portal
	return portal, model
end

-- ===== Декор по темам =====

local function edgeSpot(rng, halfSize)
	-- Точка в полосе у края острова, не на центральной дорожке у ворот
	for _ = 1, 20 do
		local side = rng:NextInteger(1, 4)
		local along = rng:NextNumber(-halfSize + 8, halfSize - 8)
		local depth = rng:NextNumber(halfSize - 22, halfSize - 8)
		local x, z
		if side == 1 then
			x, z = along, depth
		elseif side == 2 then
			x, z = along, -depth
		elseif side == 3 then
			x, z = depth, along
		else
			x, z = -depth, along
		end
		if math.abs(x) > 26 or math.abs(z) < halfSize - 30 then
			return x, z
		end
	end
	return halfSize - 12, halfSize - 12
end

local function decorCity(parent, origin, rng, halfSize)
	local palette = {
		Color3.fromRGB(200, 200, 210),
		Color3.fromRGB(230, 200, 160),
		Color3.fromRGB(170, 190, 230),
		Color3.fromRGB(220, 170, 170),
	}
	for _ = 1, 16 do
		local x, z = edgeSpot(rng, halfSize)
		local size = Vector3.new(rng:NextNumber(12, 20), rng:NextNumber(20, 50), rng:NextNumber(12, 20))
		local base = origin + Vector3.new(x, 0, z)
		part(parent, {
			Name = "Building",
			Size = size,
			Position = base + Vector3.new(0, size.Y / 2, 0),
			Color = palette[rng:NextInteger(1, #palette)],
			Material = Enum.Material.Concrete,
		})
		-- Светящиеся «окна» полосками
		for floorY = 6, size.Y - 4, 8 do
			part(parent, {
				Name = "Windows",
				Size = Vector3.new(size.X + 0.2, 1.4, size.Z + 0.2),
				Position = base + Vector3.new(0, floorY, 0),
				Color = Color3.fromRGB(255, 240, 160),
				Material = Enum.Material.Neon,
				Transparency = 0.3,
				CanCollide = false,
			})
		end
	end
	for _ = 1, 14 do
		local x, z = edgeSpot(rng, halfSize)
		local base = origin + Vector3.new(x, 0, z)
		part(parent, { Name = "Trunk", Size = Vector3.new(1.5, 6, 1.5), Position = base + Vector3.new(0, 3, 0), Color = Color3.fromRGB(110, 75, 45), Material = Enum.Material.Wood })
		part(parent, {
			Name = "Leaves",
			Shape = Enum.PartType.Ball,
			Size = Vector3.one * rng:NextNumber(6, 9),
			Position = base + Vector3.new(0, 8, 0),
			Color = Color3.fromRGB(70, rng:NextInteger(150, 190), 70),
			Material = Enum.Material.Grass,
		})
	end
	-- Фонари вдоль дорожки
	for z = -60, 80, 35 do
		for _, side in ipairs({ -1, 1 }) do
			local base = origin + Vector3.new(side * 11, 0, z)
			part(parent, { Name = "LampPost", Size = Vector3.new(0.6, 9, 0.6), Position = base + Vector3.new(0, 4.5, 0), Color = Color3.fromRGB(60, 60, 70) })
			part(parent, {
				Name = "Lamp",
				Shape = Enum.PartType.Ball,
				Size = Vector3.one * 1.6,
				Position = base + Vector3.new(0, 9.5, 0),
				Color = Color3.fromRGB(255, 230, 150),
				Material = Enum.Material.Neon,
				CanCollide = false,
			})
		end
	end
end

local function decorIce(parent, origin, rng, halfSize)
	for _ = 1, 22 do
		local x, z = edgeSpot(rng, halfSize)
		local height = rng:NextNumber(15, 38)
		local width = rng:NextNumber(3, 6)
		part(parent, {
			Name = "IceSpike",
			Size = Vector3.new(width, height, width),
			CFrame = CFrame.new(origin + Vector3.new(x, height / 2 - 1, z))
				* CFrame.Angles(math.rad(rng:NextNumber(-12, 12)), math.rad(rng:NextNumber(0, 90)), math.rad(rng:NextNumber(-12, 12))),
			Color = Color3.fromRGB(150, 210, 255),
			Material = Enum.Material.Ice,
			Transparency = 0.15,
		})
	end
	for _ = 1, 12 do
		local x, z = edgeSpot(rng, halfSize)
		local base = origin + Vector3.new(x, 0, z)
		part(parent, { Name = "Trunk", Size = Vector3.new(1.4, 4, 1.4), Position = base + Vector3.new(0, 2, 0), Color = Color3.fromRGB(100, 70, 45), Material = Enum.Material.Wood })
		for i = 1, 3 do
			local w = 8 - i * 2
			part(parent, {
				Name = "PineLayer",
				Size = Vector3.new(w, 2.5, w),
				Position = base + Vector3.new(0, 3 + i * 2.4, 0),
				Color = i % 2 == 0 and Color3.fromRGB(240, 250, 255) or Color3.fromRGB(50, 120, 80),
				Material = i % 2 == 0 and Enum.Material.Snow or Enum.Material.Grass,
			})
		end
	end
	for _ = 1, 10 do
		local x, z = edgeSpot(rng, halfSize)
		local size = rng:NextNumber(8, 14)
		part(parent, {
			Name = "SnowMound",
			Shape = Enum.PartType.Ball,
			Size = Vector3.one * size,
			Position = origin + Vector3.new(x, -size * 0.3, z),
			Color = Color3.fromRGB(245, 250, 255),
			Material = Enum.Material.Snow,
		})
	end
end

local function decorVolcano(parent, origin, rng, halfSize)
	-- Большой вулкан в северо-восточном углу
	local corner = origin + Vector3.new(halfSize - 32, 0, halfSize - 32)
	local diameters = { 50, 40, 30, 20 }
	for i, d in ipairs(diameters) do
		part(parent, {
			Name = "VolcanoLayer",
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(9, d, d),
			CFrame = CFrame.new(corner + Vector3.new(0, (i - 0.5) * 9, 0)) * CFrame.Angles(0, 0, math.rad(90)),
			Color = Color3.fromRGB(60 + i * 6, 45, 40),
			Material = Enum.Material.Basalt,
		})
	end
	part(parent, {
		Name = "VolcanoLava",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(1, 14, 14),
		CFrame = CFrame.new(corner + Vector3.new(0, #diameters * 9 + 0.2, 0)) * CFrame.Angles(0, 0, math.rad(90)),
		Color = Color3.fromRGB(255, 110, 20),
		Material = Enum.Material.Neon,
	})
	for _ = 1, 22 do
		local x, z = edgeSpot(rng, halfSize)
		local size = Vector3.new(rng:NextNumber(4, 10), rng:NextNumber(3, 9), rng:NextNumber(4, 10))
		part(parent, {
			Name = "Rock",
			Size = size,
			CFrame = CFrame.new(origin + Vector3.new(x, size.Y / 2 - 0.5, z)) * CFrame.Angles(0, math.rad(rng:NextNumber(0, 90)), math.rad(rng:NextNumber(-10, 10))),
			Color = Color3.fromRGB(45, 35, 35),
			Material = Enum.Material.Basalt,
		})
	end
	-- Лавовые лужи — только декор, урона нет (контент для детей)
	for _ = 1, 8 do
		local x, z = edgeSpot(rng, halfSize)
		local d = rng:NextNumber(8, 16)
		part(parent, {
			Name = "LavaPool",
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(0.3, d, d),
			CFrame = CFrame.new(origin + Vector3.new(x, 0.1, z)) * CFrame.Angles(0, 0, math.rad(90)),
			Color = Color3.fromRGB(255, 120, 30),
			Material = Enum.Material.Neon,
			CanCollide = false,
		})
	end
end

local DECOR = { city = decorCity, ice = decorIce, volcano = decorVolcano }

-- ===== Станции =====

local function facing(pos, target)
	return CFrame.lookAt(pos, Vector3.new(target.X, pos.Y, target.Z))
end

local function buildHeroShop(parent, cf, accent)
	local model = folder(parent, "HeroShopStand")
	part(model, { Name = "Base", Size = Vector3.new(16, 1, 12), CFrame = cf * CFrame.new(0, 0.5, 0), Color = Color3.fromRGB(90, 70, 60), Material = Enum.Material.WoodPlanks })
	part(model, { Name = "BackWall", Size = Vector3.new(16, 10, 1), CFrame = cf * CFrame.new(0, 5.5, 5.5), Color = Color3.fromRGB(240, 240, 240) })
	part(model, { Name = "Roof", Size = Vector3.new(18, 1, 14), CFrame = cf * CFrame.new(0, 11, 0), Color = accent })
	return part(model, { Name = "HeroShop", Size = Vector3.new(12, 3.5, 2), CFrame = cf * CFrame.new(0, 2.75, -3), Color = accent, Material = Enum.Material.Neon })
end

local function buildEggShop(parent, cf, accent)
	local model = folder(parent, "EggShopStand")
	part(model, {
		Name = "Pedestal",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(3, 10, 10),
		CFrame = cf * CFrame.new(0, 1.5, 0) * CFrame.Angles(0, 0, math.rad(90)),
		Color = Color3.fromRGB(80, 80, 100),
		Material = Enum.Material.Marble,
	})
	local egg = part(model, {
		Name = "EggShop",
		Shape = Enum.PartType.Ball,
		Size = Vector3.one * 6,
		CFrame = cf * CFrame.new(0, 7, 0),
		Color = accent,
		Material = Enum.Material.Neon,
	})
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Sphere
	mesh.Scale = Vector3.new(1, 1.35, 1) -- форма яйца
	mesh.Parent = egg
	return egg
end

local function buildDuelStation(parent, cf)
	local model = folder(parent, "DuelStationStand")
	part(model, {
		Name = "Ring",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.6, 16, 16),
		CFrame = cf * CFrame.new(0, 0.3, 0) * CFrame.Angles(0, 0, math.rad(90)),
		Color = Color3.fromRGB(200, 60, 60),
	})
	for _, side in ipairs({ -1, 1 }) do
		part(model, { Name = "Pole", Size = Vector3.new(1, 8, 1), CFrame = cf * CFrame.new(side * 6, 4, 0), Color = Color3.fromRGB(240, 240, 240) })
	end
	return part(model, { Name = "DuelStation", Size = Vector3.new(13, 1.5, 1), CFrame = cf * CFrame.new(0, 8, 0), Color = Color3.fromRGB(230, 70, 70), Material = Enum.Material.Neon })
end

local function buildRewardsBoard(parent, cf)
	local model = folder(parent, "RewardsBoardStand")
	part(model, { Name = "Chest", Size = Vector3.new(6, 4, 4), CFrame = cf * CFrame.new(0, 2, 0), Color = Color3.fromRGB(160, 100, 40), Material = Enum.Material.Wood })
	part(model, { Name = "ChestLid", Size = Vector3.new(6.2, 1, 4.2), CFrame = cf * CFrame.new(0, 4.5, 0), Color = Color3.fromRGB(255, 200, 60), Material = Enum.Material.Neon })
	return part(model, { Name = "RewardsBoard", Size = Vector3.new(10, 6, 0.6), CFrame = cf * CFrame.new(0, 8, 2.5), Color = Color3.fromRGB(80, 60, 40), Material = Enum.Material.Wood })
end

-- ===== Подключение интерактивных Part'ов =====

local function wireStation(target, panel, title, color, handlers)
	sign(target, title, color, 6)
	prompt(target, "Открыть", title, function(player)
		handlers.onStation(player, panel)
	end)
end

local function wireLevelPortal(target, level, accent, handlers)
	local cfg = Levels.list[level]
	local isFinal = cfg.boss and cfg.boss.worldBoss
	target:SetAttribute("LevelIndex", level)
	target:SetAttribute("IsFinal", isFinal == true)
	CollectionService:AddTag(target, "LevelPortal")
	sign(target, string.format("%sУровень %d: %s", isFinal and "👑 " or "", level, cfg.name), isFinal and Color3.fromRGB(255, 90, 90) or accent, target.Size.Y / 2 + 3, 260)
	prompt(target, "Начать уровень", "Уровень " .. level, function(player)
		handlers.onLevelPortal(player, level)
	end)
end

local function wireGate(target, targetWorldId, requiredLevel, handlers)
	local targetWorld = Worlds.get(targetWorldId)
	target:SetAttribute("TargetWorld", targetWorldId)
	target:SetAttribute("RequiredLevel", requiredLevel)
	CollectionService:AddTag(target, "WorldGate")
	sign(target, string.format("🌍 Мир %d: %s", targetWorldId, targetWorld.name), targetWorld.theme.accent, target.Size.Y / 2 + 4, 300)
	prompt(target, "Перейти", "Мир " .. targetWorldId, function(player)
		handlers.onGate(player, targetWorldId)
	end)
end

local function wireWorldBossPortal(target, handlers)
	CollectionService:AddTag(target, "WorldBossPortal")
	sign(target, "🐉 Мировой босс", Color3.fromRGB(200, 120, 255), target.Size.Y / 2 + 3)
	prompt(target, "В бой", "Мировой босс", function(player)
		handlers.onWorldBoss(player)
	end)
end

-- Подключить всё интерактивное в модели мира (своей или построенной)
local function wireWorld(model, world, handlers)
	local accent = world.theme.accent
	local function find(name)
		local found = model:FindFirstChild(name, true)
		if found and found:IsA("BasePart") then
			return found
		end
		return nil
	end

	local stations = {
		{ "HeroShop", "heroes", "🦸 Герои" },
		{ "EggShop", "pets", "🥚 Яйца петов" },
		{ "DuelStation", "duel", "🥊 Дуэли" },
		{ "RewardsBoard", "rewards", "🎁 Награды" },
	}
	for _, station in ipairs(stations) do
		local target = find(station[1])
		if target then
			wireStation(target, station[2], station[3], accent, handlers)
		end
	end

	for _, level in ipairs(world.levels) do
		local target = find("LevelPortal_" .. level)
		if target then
			wireLevelPortal(target, level, accent, handlers)
		end
	end

	local bossPortal = find("WorldBossPortal")
	if bossPortal then
		wireWorldBossPortal(bossPortal, handlers)
	end

	local nextGate = find("NextGate")
	if nextGate and Worlds.get(world.id + 1) then
		wireGate(nextGate, world.id + 1, Worlds.lastLevel(world.id), handlers)
	end
	local prevGate = find("PrevGate")
	if prevGate and world.id > 1 then
		wireGate(prevGate, world.id - 1, 0, handlers)
	end

	local spawnPad = find("SpawnPad")
	if not spawnPad then
		warn(string.format("[WorldBuilder] В World_%d нет Part'а SpawnPad — игроки появятся в центре", world.id))
	end
	return spawnPad
end

-- ===== Постройка заглушки =====

local function buildStubWorld(world, mapFolder)
	local o = world.origin
	local theme = world.theme
	local size = Worlds.HUB_SIZE
	local half = size.X / 2
	local rng = Random.new(world.id * 7919) -- одинаковая раскладка при каждом запуске

	local model = Instance.new("Model")
	model.Name = "World_" .. world.id

	-- Летающий остров
	part(model, { Name = "Floor", Size = size, Position = o - Vector3.new(0, size.Y / 2, 0), Color = theme.floor, Material = theme.floorMaterial })
	part(model, {
		Name = "IslandBottom",
		Size = Vector3.new(size.X - 20, 30, size.Z - 20),
		Position = o - Vector3.new(0, size.Y + 15, 0),
		Color = theme.floor:Lerp(Color3.new(0, 0, 0), 0.5),
		Material = Enum.Material.Rock,
	})

	-- Забор: низкий видимый + высокий невидимый, чтобы не упасть с острова
	local fence = folder(model, "Fence")
	local sides = {
		{ Vector3.new(size.X, 0, 1), Vector3.new(0, 0, half) },
		{ Vector3.new(size.X, 0, 1), Vector3.new(0, 0, -half) },
		{ Vector3.new(1, 0, size.Z), Vector3.new(half, 0, 0) },
		{ Vector3.new(1, 0, size.Z), Vector3.new(-half, 0, 0) },
	}
	for _, s in ipairs(sides) do
		part(fence, { Name = "Fence", Size = s[1] + Vector3.new(0, 3, 0), Position = o + s[2] + Vector3.new(0, 1.5, 0), Color = theme.accent, Transparency = 0.3 })
		part(fence, { Name = "InvisibleWall", Size = s[1] + Vector3.new(0, 60, 0), Position = o + s[2] + Vector3.new(0, 30, 0), Transparency = 1 })
	end

	-- Дорожка от спавна к воротам
	part(model, { Name = "Path", Size = Vector3.new(14, 0.2, 200), Position = o + Vector3.new(0, 0.1, 5), Color = theme.path, CanCollide = false })

	-- Спавн. В первом мире это настоящий SpawnLocation (на случай пустого места)
	local spawnPad
	if world.id == 1 then
		spawnPad = Instance.new("SpawnLocation")
		spawnPad.Anchored = true
		spawnPad.Duration = 0
		spawnPad.Neutral = true
		spawnPad.TopSurface = Enum.SurfaceType.Smooth
		spawnPad.Size = Vector3.new(16, 1, 16)
		spawnPad.Position = o + Vector3.new(0, 0.5, -85)
		spawnPad.Color = theme.accent
		spawnPad.Material = Enum.Material.Neon
		spawnPad.Name = "SpawnPad"
		spawnPad.Parent = model
	else
		spawnPad = part(model, { Name = "SpawnPad", Size = Vector3.new(16, 1, 16), Position = o + Vector3.new(0, 0.5, -85), Color = theme.accent, Material = Enum.Material.Neon })
	end
	sign(spawnPad, string.format("🌍 Мир %d: %s", world.id, world.name), theme.accent, 8, 320)

	-- Станции
	local pathCenter = o + Vector3.new(0, 0, 0)
	local function stationCf(x, z)
		local pos = o + Vector3.new(x, 0, z)
		return facing(pos, Vector3.new(pathCenter.X, 0, pos.Z))
	end
	buildHeroShop(model, stationCf(-60, -45), theme.accent)
	buildEggShop(model, stationCf(60, -45), theme.accent)
	buildDuelStation(model, stationCf(-60, 10))
	buildRewardsBoard(model, stationCf(60, 10))

	-- Порталы уровней (смотрят на спавн)
	local count = #world.levels
	for index, level in ipairs(world.levels) do
		local cfg = Levels.list[level]
		local isFinal = cfg.boss and cfg.boss.worldBoss
		local x = (index - (count + 1) / 2) * 34
		local pos = o + Vector3.new(x, 0, 55)
		local cf = CFrame.lookAt(pos, pos - Vector3.new(0, 0, 1))
		local width = isFinal and 18 or 14
		local height = isFinal and 20 or 16
		local portal = arch(model, "LevelArch_" .. level, cf, width, height, isFinal and Color3.fromRGB(70, 30, 30) or Color3.fromRGB(70, 70, 85), isFinal and Color3.fromRGB(255, 70, 70) or theme.accent)
		portal.Name = "LevelPortal_" .. level
	end

	-- Портал мирового босса
	local bossPos = o + Vector3.new(-82, 0, 55)
	local bossPortal = arch(model, "WorldBossArch", CFrame.lookAt(bossPos, bossPos - Vector3.new(0, 0, 1)), 12, 14, Color3.fromRGB(50, 30, 70), Color3.fromRGB(170, 80, 255))
	bossPortal.Name = "WorldBossPortal"

	-- Ворота в следующий мир (на севере) и в предыдущий (за спавном)
	local nextWorld = Worlds.get(world.id + 1)
	if nextWorld then
		local pos = o + Vector3.new(0, 0, 100)
		local gate = arch(model, "NextGateArch", CFrame.lookAt(pos, pos - Vector3.new(0, 0, 1)), 30, 28, Color3.fromRGB(60, 60, 70), nextWorld.theme.accent)
		gate.Name = "NextGate"
	end
	if world.id > 1 then
		local prevWorld = Worlds.get(world.id - 1)
		local pos = o + Vector3.new(0, 0, -108)
		local gate = arch(model, "PrevGateArch", CFrame.lookAt(pos, pos + Vector3.new(0, 0, 1)), 16, 14, Color3.fromRGB(60, 60, 70), prevWorld.theme.accent)
		gate.Name = "PrevGate"
	end

	-- Декор
	local decor = folder(model, "Decor")
	local builder = DECOR[theme.decor]
	if builder then
		builder(decor, o, rng, half)
	end

	model.Parent = mapFolder
	return model
end

-- Построить (или подключить готовый) мир. Возвращает { model, spawnPad }
-- handlers: onStation(player, panel), onLevelPortal(player, level),
--           onGate(player, worldId), onWorldBoss(player)
function WorldBuilder.build(world, mapFolder, handlers)
	local model = mapFolder:FindFirstChild("World_" .. world.id)
	if not model then
		model = buildStubWorld(world, mapFolder)
	end
	local spawnPad = wireWorld(model, world, handlers)
	return { model = model, spawnPad = spawnPad, world = world }
end

return WorldBuilder
