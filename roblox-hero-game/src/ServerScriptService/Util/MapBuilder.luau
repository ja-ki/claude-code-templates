-- Зоны карты: лобби, арены уровней, арены дуэлей, арена мирового босса.
-- Если зона уже построена вручную в Studio (workspace.Map.<Имя> с Part "Floor"),
-- используется она. Иначе строится заглушка: пол + полупрозрачные стены.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local World = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"):WaitForChild("World"))
local Fx = require(script.Parent.Fx)

local MapBuilder = {}

local rng = Random.new()
local lobbySpawn = nil
local levelArenaBusy = {}
local duelArenaBusy = {}
local wallParams = nil
local lobbyResolver = nil -- function(player) -> точка спавна (задаёт WorldService)

local function getMap()
	local map = workspace:FindFirstChild("Map")
	if not map then
		map = Instance.new("Folder")
		map.Name = "Map"
		map.Parent = workspace
	end
	return map
end

local function makePart(parent, props)
	local part = Instance.new("Part")
	part.Anchored = true
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	for key, value in pairs(props) do
		part[key] = value
	end
	part.Parent = parent
	return part
end

-- Заглушка арены: пол (верх пола = center.Y) и 4 стены
local function buildStubArena(name, center, size, color)
	local model = Instance.new("Model")
	model.Name = name

	local floor = makePart(model, {
		Name = "Floor",
		Size = Vector3.new(size.X, 1, size.Z),
		Position = center - Vector3.new(0, 0.5, 0),
		Color = color,
		Material = Enum.Material.SmoothPlastic,
	})
	model.PrimaryPart = floor

	local h = World.ARENA_WALL_HEIGHT
	local walls = {
		{ Vector3.new(size.X + 4, h, 2), Vector3.new(0, h / 2, size.Z / 2 + 1) },
		{ Vector3.new(size.X + 4, h, 2), Vector3.new(0, h / 2, -size.Z / 2 - 1) },
		{ Vector3.new(2, h, size.Z), Vector3.new(size.X / 2 + 1, h / 2, 0) },
		{ Vector3.new(2, h, size.Z), Vector3.new(-size.X / 2 - 1, h / 2, 0) },
	}
	for _, wall in ipairs(walls) do
		makePart(model, {
			Name = "Wall",
			Size = wall[1],
			Position = center + wall[2],
			Color = Color3.fromRGB(180, 200, 255),
			Transparency = 0.7,
			Material = Enum.Material.ForceField,
		})
	end

	model:SetAttribute("Stub", true) -- заглушка: WorldService может перекрасить пол
	model.Parent = getMap()
	return model
end

local function arenaFromModel(model)
	local floor = model:FindFirstChild("Floor", true)
	if floor and floor:IsA("BasePart") then
		return {
			model = model,
			center = floor.Position + Vector3.new(0, floor.Size.Y / 2, 0),
			size = floor.Size,
		}
	end
	local cf, size = model:GetBoundingBox()
	return { model = model, center = Vector3.new(cf.X, cf.Y - size.Y / 2, cf.Z), size = size }
end

local function getOrBuildArena(name, center, size, color)
	local existing = getMap():FindFirstChild(name)
	if existing and existing:IsA("Model") then
		return arenaFromModel(existing)
	end
	return arenaFromModel(buildStubArena(name, center, size, color))
end

-- ===== Лобби =====

function MapBuilder.ensureLobby()
	for _, descendant in ipairs(workspace:GetDescendants()) do
		if descendant:IsA("SpawnLocation") then
			lobbySpawn = descendant
			return
		end
	end

	local lobby = Instance.new("Model")
	lobby.Name = "Lobby"
	makePart(lobby, {
		Name = "Floor",
		Size = World.LOBBY_SIZE,
		Position = World.LOBBY_CENTER - Vector3.new(0, World.LOBBY_SIZE.Y / 2, 0),
		Color = Color3.fromRGB(90, 170, 90),
		Material = Enum.Material.Grass,
	})
	local spawn = Instance.new("SpawnLocation")
	spawn.Anchored = true
	spawn.Size = Vector3.new(12, 1, 12)
	spawn.Position = World.LOBBY_CENTER + Vector3.new(0, 0.5, 0)
	spawn.Duration = 0 -- без силового поля: в лобби урона нет и так
	spawn.Color = Color3.fromRGB(255, 220, 80)
	spawn.Parent = lobby
	lobby.Parent = getMap()
	lobbySpawn = spawn
end

-- WorldService сообщает, где спавнить игрока (хаб его текущего мира)
function MapBuilder.setLobbyResolver(resolver)
	lobbyResolver = resolver
end

function MapBuilder.getLobbyPoint(player)
	if player and lobbyResolver then
		local ok, point = pcall(lobbyResolver, player)
		if ok and point then
			return point
		end
	end
	if not lobbySpawn or not lobbySpawn.Parent then
		MapBuilder.ensureLobby()
	end
	return lobbySpawn.Position + Vector3.new(rng:NextNumber(-5, 5), lobbySpawn.Size.Y / 2, rng:NextNumber(-5, 5))
end

-- ===== Пулы арен =====

function MapBuilder.acquireLevelArena()
	for i = 1, World.MAX_LEVEL_ARENAS do
		if not levelArenaBusy[i] then
			levelArenaBusy[i] = true
			local center = World.LEVEL_ARENA_ORIGIN - Vector3.new(0, 0, (i - 1) * World.ARENA_SPACING)
			local arena = getOrBuildArena("LevelArena_" .. i, center, World.LEVEL_ARENA_SIZE, Color3.fromRGB(120, 120, 135))
			arena.slot = i
			return arena
		end
	end
	return nil
end

function MapBuilder.releaseLevelArena(arena)
	if arena and arena.slot then
		levelArenaBusy[arena.slot] = nil
	end
end

function MapBuilder.acquireDuelArena()
	for i = 1, World.MAX_DUEL_ARENAS do
		if not duelArenaBusy[i] then
			duelArenaBusy[i] = true
			local center = World.DUEL_ARENA_ORIGIN + Vector3.new((i - 1) * World.ARENA_SPACING, 0, 0)
			local arena = getOrBuildArena("DuelArena_" .. i, center, World.DUEL_ARENA_SIZE, Color3.fromRGB(200, 140, 90))
			arena.slot = i
			return arena
		end
	end
	return nil
end

function MapBuilder.releaseDuelArena(arena)
	if arena and arena.slot then
		duelArenaBusy[arena.slot] = nil
	end
end

function MapBuilder.getWorldBossArena()
	return getOrBuildArena("WorldBossArena", World.WORLD_BOSS_CENTER, World.WORLD_BOSS_SIZE, Color3.fromRGB(70, 60, 90))
end

-- ===== Точки и телепорт =====

function MapBuilder.randomPoint(arena, margin)
	margin = margin or 6
	local hx = math.max(1, arena.size.X / 2 - margin)
	local hz = math.max(1, arena.size.Z / 2 - margin)
	return arena.center + Vector3.new(rng:NextNumber(-hx, hx), 0, rng:NextNumber(-hz, hz))
end

-- side = -1 или 1: точка у края арены по оси Z
function MapBuilder.edgePoint(arena, side, margin)
	return arena.center + Vector3.new(0, 0, side * (arena.size.Z / 2 - (margin or 10)))
end

-- position — точка на полу; lookAt — куда смотреть (необязательно)
function MapBuilder.teleport(player, position, lookAt)
	local character = player.Character
	if not character then
		return
	end
	local standPos = position + Vector3.new(0, 3.5, 0)
	-- При StreamingEnabled сначала подгружаем место назначения, чтобы не упасть сквозь пол
	if workspace.StreamingEnabled then
		pcall(function()
			player:RequestStreamAroundAsync(standPos, 5)
		end)
		if player.Character ~= character or not character.Parent then
			return
		end
	end
	local cf
	if lookAt and (Vector3.new(lookAt.X, 0, lookAt.Z) - Vector3.new(position.X, 0, position.Z)).Magnitude > 0.1 then
		cf = CFrame.lookAt(standPos, Vector3.new(lookAt.X, standPos.Y, lookAt.Z))
	else
		cf = CFrame.new(standPos)
	end
	character:PivotTo(cf)
end

-- «Лобби» = хаб текущего мира игрока
function MapBuilder.teleportToLobby(player)
	MapBuilder.teleport(player, MapBuilder.getLobbyPoint(player))
end

-- Параметры луча для проверки стен (стены арен + ледяные стены)
function MapBuilder.getWallRaycastParams()
	if not wallParams then
		wallParams = RaycastParams.new()
		wallParams.FilterType = Enum.RaycastFilterType.Include
		wallParams.FilterDescendantsInstances = { getMap(), Fx.getWallsFolder() }
	end
	return wallParams
end

-- Высота пола под точкой (если пола нет — исходная Y минус 3)
function MapBuilder.groundAt(position)
	local hit = workspace:Raycast(position + Vector3.new(0, 4, 0), Vector3.new(0, -40, 0), MapBuilder.getWallRaycastParams())
	if hit then
		return Vector3.new(position.X, hit.Position.Y, position.Z)
	end
	return position - Vector3.new(0, 3, 0)
end

return MapBuilder
