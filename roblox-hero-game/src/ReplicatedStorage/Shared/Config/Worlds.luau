-- Миры (хабы). Каждый мир — летающий остров со спавном, магазином героев,
-- яйцами, дуэлями, наградами, порталами уровней и воротами в следующий мир.
-- Ворота открываются, когда пройден ПОСЛЕДНИЙ уровень мира (с главным боссом).
--
-- levels — номера уровней из Levels.luau, которые находятся в этом мире.
-- theme.decor: "city" | "ice" | "volcano" — какие декорации строить.
-- difficulty — множители силы врагов и боссов мира (поверх формул по уровню).
-- rewards — множители наград мира (чтобы цены следующего мира были достижимы).
-- Если в workspace.Map уже есть модель World_<id> (построенная вручную),
-- код берёт из неё Part'ы с нужными именами (см. README), остальное строит сам.

local Worlds = {}

Worlds.HUB_SIZE = Vector3.new(240, 4, 240)

Worlds.list = {
	{
		id = 1,
		difficulty = { enemyHp = 1, enemyDamage = 1, bossHp = 1, bossDamage = 1 },
		rewards = { coins = 1, crystals = 1 },
		name = "Город Новичков",
		description = "Здесь начинают все герои. Враги слабые, герои дешёвые.",
		levels = { 1, 2, 3 },
		origin = Vector3.new(0, 100, 0),
		theme = {
			decor = "city",
			floor = Color3.fromRGB(110, 180, 90),
			floorMaterial = Enum.Material.Grass,
			path = Color3.fromRGB(200, 200, 190),
			accent = Color3.fromRGB(255, 200, 40),
			arenaFloor = Color3.fromRGB(130, 130, 140),
		},
	},
	{
		id = 2,
		difficulty = { enemyHp = 1.25, enemyDamage = 1.15, bossHp = 1.6, bossDamage = 1.35 },
		rewards = { coins = 2, crystals = 2.5 },
		name = "Ледяные Пики",
		description = "Холодно и опасно. Враги сильнее, награды больше.",
		levels = { 4, 5, 6 },
		origin = Vector3.new(1200, 100, 0),
		theme = {
			decor = "ice",
			floor = Color3.fromRGB(235, 245, 255),
			floorMaterial = Enum.Material.Snow,
			path = Color3.fromRGB(160, 200, 240),
			accent = Color3.fromRGB(120, 210, 255),
			arenaFloor = Color3.fromRGB(190, 220, 245),
		},
	},
	{
		id = 3,
		difficulty = { enemyHp = 1.6, enemyDamage = 1.35, bossHp = 2.4, bossDamage = 1.8 },
		rewards = { coins = 4, crystals = 6 },
		name = "Огненный Вулкан",
		description = "Последний мир. Здесь живёт Король Лавы.",
		levels = { 7, 8, 9 },
		origin = Vector3.new(2400, 100, 0),
		theme = {
			decor = "volcano",
			floor = Color3.fromRGB(70, 55, 55),
			floorMaterial = Enum.Material.Basalt,
			path = Color3.fromRGB(120, 80, 60),
			accent = Color3.fromRGB(255, 110, 30),
			arenaFloor = Color3.fromRGB(90, 60, 55),
		},
	},
}

function Worlds.get(worldId)
	return Worlds.list[worldId]
end

-- Номер последнего уровня мира (на нём главный босс)
function Worlds.lastLevel(worldId)
	local world = Worlds.list[worldId]
	return world and world.levels[#world.levels] or 0
end

-- В каком мире находится уровень
function Worlds.worldOfLevel(level)
	for _, world in ipairs(Worlds.list) do
		if table.find(world.levels, level) then
			return world.id
		end
	end
	return 1
end

-- Открыт ли мир при данном прогрессе (highestLevelCleared)
function Worlds.isUnlocked(worldId, highestLevelCleared)
	if worldId <= 1 then
		return true
	end
	return highestLevelCleared >= Worlds.lastLevel(worldId - 1)
end

function Worlds.maxUnlocked(highestLevelCleared)
	local max = 1
	for _, world in ipairs(Worlds.list) do
		if Worlds.isUnlocked(world.id, highestLevelCleared) then
			max = world.id
		end
	end
	return max
end

return Worlds
