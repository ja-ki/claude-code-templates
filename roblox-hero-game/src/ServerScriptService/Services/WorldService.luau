-- Миры-хабы: постройка карты, текущий мир игрока, переходы через ворота,
-- порталы уровней и стойки (герои, яйца, дуэли, награды).
-- Мир N+1 открывается, когда пройден последний уровень мира N (с главным боссом).
-- Игрок всегда появляется в хабе своего текущего мира (data.currentWorld).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Worlds = require(Shared.Config.Worlds)
local Net = require(script.Parent.Parent.Util.Net)
local Validate = require(script.Parent.Parent.Util.Validate)
local RateLimiter = require(script.Parent.Parent.Util.RateLimiter)
local PlayerState = require(script.Parent.Parent.Util.PlayerState)
local MapBuilder = require(script.Parent.Parent.Util.MapBuilder)
local WorldBuilder = require(script.Parent.Parent.Util.WorldBuilder)
local DataService = require(script.Parent.DataService)

local WorldService = {}

local S
local hubs = {} -- [worldId] = { model, spawnPad, world }
local rng = Random.new()

local PANELS = { heroes = true, pets = true, duel = true, rewards = true }

local function getMapFolder()
	local map = workspace:FindFirstChild("Map")
	if not map then
		map = Instance.new("Folder")
		map.Name = "Map"
		map.Parent = workspace
	end
	return map
end

function WorldService.getMaxWorld(player)
	local data = DataService.get(player)
	return Worlds.maxUnlocked(data and data.highestLevelCleared or 0)
end

function WorldService.isWorldUnlocked(player, worldId)
	local data = DataService.get(player)
	return data ~= nil and Worlds.isUnlocked(worldId, data.highestLevelCleared)
end

function WorldService.getCurrentWorld(player)
	local data = DataService.get(player)
	local worldId = data and tonumber(data.currentWorld) or 1
	if not Worlds.get(worldId) or not WorldService.isWorldUnlocked(player, worldId) then
		return 1
	end
	return worldId
end

-- Точка появления в хабе текущего мира (используется MapBuilder.teleportToLobby)
function WorldService.getSpawnPoint(player)
	local hub = hubs[WorldService.getCurrentWorld(player)] or hubs[1]
	if not hub then
		return nil
	end
	if hub.spawnPad then
		local pad = hub.spawnPad
		return pad.Position + Vector3.new(rng:NextNumber(-5, 5), pad.Size.Y / 2, rng:NextNumber(-5, 5))
	end
	return hub.world.origin
end

-- Перекрасить арену-заглушку в цвета мира уровня
function WorldService.themeArena(arena, worldId)
	local world = Worlds.get(worldId)
	if not world or not arena or not arena.model or not arena.model:GetAttribute("Stub") then
		return
	end
	local floor = arena.model:FindFirstChild("Floor")
	if floor and floor:IsA("BasePart") then
		floor.Color = world.theme.arenaFloor
		floor.Material = world.theme.floorMaterial
	end
end

function WorldService.travel(player, worldId)
	if not Validate.integer(worldId, 1, #Worlds.list) then
		return
	end
	local world = Worlds.get(worldId)
	local data = DataService.get(player)
	if not data then
		return
	end
	if not WorldService.isWorldUnlocked(player, worldId) then
		Net.notify(
			player,
			string.format("Мир «%s» закрыт. Победи главного босса уровня %d!", world.name, Worlds.lastLevel(worldId - 1)),
			"error"
		)
		return
	end
	if not PlayerState.isFree(player) then
		Net.notify(player, "Сначала закончи бой", "error")
		return
	end
	data.currentWorld = worldId
	DataService.update(player)
	MapBuilder.teleportToLobby(player)
	Net.notify(player, string.format("Добро пожаловать в мир %d: %s!", worldId, world.name), "success")
end

-- Обработчики интерактивных объектов на карте (ProximityPrompt)
local function guarded(fn)
	return function(player, ...)
		if not DataService.get(player) or not RateLimiter.check(player, "MapPrompt", 2, 4) then
			return
		end
		fn(player, ...)
	end
end

local handlers = {
	onStation = guarded(function(player, panel)
		if PANELS[panel] then
			Net.fire("OpenPanel", player, panel)
		end
	end),
	onLevelPortal = guarded(function(player, level)
		S.LevelService.startLevel(player, level)
	end),
	onGate = guarded(function(player, worldId)
		WorldService.travel(player, worldId)
	end),
	onWorldBoss = guarded(function(player)
		S.WorldBossService.join(player)
	end),
}

-- Новый персонаж появился где угодно (SpawnLocation) — переносим в хаб его мира
local function onCharacterAdded(player, character)
	task.spawn(function()
		local root = character:WaitForChild("HumanoidRootPart", 10)
		if not root then
			return
		end
		task.wait(0.1)
		if player.Character == character and PlayerState.get(player) == "Lobby" then
			MapBuilder.teleportToLobby(player)
		end
	end)
end

function WorldService.init(services)
	S = services
	MapBuilder.setLobbyResolver(WorldService.getSpawnPoint)

	DataService.Loaded:Connect(function(player, data)
		data.currentWorld = WorldService.getCurrentWorld(player)
		-- Данные загрузились после спавна: переносим в сохранённый мир
		if PlayerState.isFree(player) then
			MapBuilder.teleportToLobby(player)
		end
	end)

	DataService.registerComputed(function(player)
		return {
			currentWorld = WorldService.getCurrentWorld(player),
			maxWorld = WorldService.getMaxWorld(player),
		}
	end)
end

function WorldService.start()
	local map = getMapFolder()
	for _, world in ipairs(Worlds.list) do
		local ok, result = pcall(WorldBuilder.build, world, map, handlers)
		if ok then
			hubs[world.id] = result
		else
			warn(string.format("[WorldService] Не удалось построить мир %d: %s", world.id, tostring(result)))
		end
	end

	Net.on("TravelToWorld", WorldService.travel)

	local function onPlayerAdded(player)
		player.CharacterAdded:Connect(function(character)
			onCharacterAdded(player, character)
		end)
		if player.Character then
			onCharacterAdded(player, player.Character)
		end
	end
	Players.PlayerAdded:Connect(onPlayerAdded)
	for _, player in ipairs(Players:GetPlayers()) do
		onPlayerAdded(player)
	end
end

return WorldService
