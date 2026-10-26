-- Уровни PvE. waves = число врагов в каждой волне, потом босс.
-- world — в каком мире уровень (см. Worlds.luau). Последний уровень мира —
-- с главным боссом мира (boss.hpMult / boss.scale усиливают обычного босса).

local Levels = {}

Levels.START_DELAY = 2 -- пауза перед первой волной
Levels.SPAWN_STAGGER = 0.4 -- интервал появления врагов внутри волны
Levels.TIME_BETWEEN_WAVES = 3
Levels.HEAL_BETWEEN_WAVES = 0.3 -- лечим 30% макс. HP после волны
Levels.RETURN_DELAY = 5 -- через сколько секунд после победы возвращаем в хаб
Levels.MIN_SPAWN_DISTANCE = 20 -- враги не появляются вплотную к игроку

local CITY = Color3.fromRGB(120, 200, 120)
local ICE = Color3.fromRGB(150, 210, 255)
local LAVA = Color3.fromRGB(230, 110, 60)

Levels.list = {
	-- ===== Мир 1: Город Новичков =====
	{
		world = 1,
		name = "Парк новичков",
		waves = { 3, 4 },
		enemyColor = CITY,
		enemyScale = 0.9,
		boss = { name = "Бригадир роботов", color = Color3.fromRGB(90, 150, 90), hpMult = 0.7, scale = 2.2 },
	},
	{
		world = 1,
		name = "Шумные улицы",
		waves = { 3, 4, 5 },
		enemyColor = Color3.fromRGB(230, 170, 70),
		enemyScale = 1.0,
		boss = { name = "Бригадир роботов", color = Color3.fromRGB(170, 110, 40), hpMult = 0.85, scale = 2.4 },
	},
	{
		world = 1,
		name = "Крыша мэрии",
		waves = { 4, 5, 5 },
		enemyColor = Color3.fromRGB(200, 120, 200),
		enemyScale = 1.1,
		boss = { name = "Командор Хаос", color = Color3.fromRGB(110, 60, 160), hpMult = 1.3, scale = 3, worldBoss = true },
	},

	-- ===== Мир 2: Ледяные Пики =====
	{
		world = 2,
		name = "Снежная тропа",
		waves = { 4, 5, 5 },
		enemyColor = ICE,
		enemyScale = 1.1,
		boss = { name = "Снежный громила", color = Color3.fromRGB(200, 230, 255), scale = 2.6 },
	},
	{
		world = 2,
		name = "Ледяная пещера",
		waves = { 4, 5, 6 },
		enemyColor = Color3.fromRGB(110, 170, 230),
		enemyScale = 1.2,
		boss = { name = "Снежный громила", color = Color3.fromRGB(150, 200, 240), scale = 2.8 },
	},
	{
		world = 2,
		name = "Вершина бурь",
		waves = { 5, 5, 6, 6 },
		enemyColor = Color3.fromRGB(80, 130, 210),
		enemyScale = 1.3,
		boss = { name = "Ледяной Колосс", color = Color3.fromRGB(70, 120, 200), hpMult = 1.4, scale = 3.3, worldBoss = true },
	},

	-- ===== Мир 3: Огненный Вулкан =====
	{
		world = 3,
		name = "Пепельные поля",
		waves = { 5, 6, 6 },
		enemyColor = LAVA,
		enemyScale = 1.3,
		boss = { name = "Огненный голем", color = Color3.fromRGB(200, 80, 40), scale = 2.8 },
	},
	{
		world = 3,
		name = "Огненная река",
		waves = { 5, 6, 7 },
		enemyColor = Color3.fromRGB(220, 70, 50),
		enemyScale = 1.4,
		boss = { name = "Огненный голем", color = Color3.fromRGB(170, 50, 30), scale = 3 },
	},
	{
		world = 3,
		name = "Сердце вулкана",
		waves = { 6, 6, 7, 8 },
		enemyColor = Color3.fromRGB(150, 40, 40),
		enemyScale = 1.5,
		boss = { name = "Король Лавы", color = Color3.fromRGB(40, 20, 20), hpMult = 1.6, scale = 3.8, worldBoss = true },
	},
}

return Levels
