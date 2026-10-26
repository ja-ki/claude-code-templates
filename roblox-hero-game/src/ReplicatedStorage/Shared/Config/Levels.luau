-- Уровни PvE. waves = число врагов в каждой волне (3-5 волн), потом босс.

local Levels = {}

Levels.START_DELAY = 2 -- пауза перед первой волной
Levels.SPAWN_STAGGER = 0.4 -- интервал появления врагов внутри волны
Levels.TIME_BETWEEN_WAVES = 3
Levels.HEAL_BETWEEN_WAVES = 0.3 -- лечим 30% макс. HP после волны
Levels.RETURN_DELAY = 5 -- через сколько секунд после победы возвращаем в лобби
Levels.MIN_SPAWN_DISTANCE = 20 -- враги не появляются вплотную к игроку

Levels.list = {
	{
		name = "Окраина города",
		waves = { 3, 4, 5 },
		enemyColor = Color3.fromRGB(120, 200, 120),
		enemyScale = 1.0,
		bossColor = Color3.fromRGB(110, 60, 160),
	},
	{
		name = "Заброшенный завод",
		waves = { 3, 4, 5, 5 },
		enemyColor = Color3.fromRGB(230, 170, 70),
		enemyScale = 1.1,
		bossColor = Color3.fromRGB(150, 80, 40),
	},
	{
		name = "Крыши небоскрёбов",
		waves = { 4, 5, 5, 6 },
		enemyColor = Color3.fromRGB(90, 160, 230),
		enemyScale = 1.2,
		bossColor = Color3.fromRGB(40, 80, 160),
	},
	{
		name = "Подземная база",
		waves = { 4, 5, 6, 6, 7 },
		enemyColor = Color3.fromRGB(220, 90, 90),
		enemyScale = 1.3,
		bossColor = Color3.fromRGB(150, 30, 40),
	},
	{
		name = "Логово Хаоса",
		waves = { 5, 6, 6, 7, 8 },
		enemyColor = Color3.fromRGB(170, 90, 220),
		enemyScale = 1.45,
		bossColor = Color3.fromRGB(30, 20, 40),
	},
}

return Levels
