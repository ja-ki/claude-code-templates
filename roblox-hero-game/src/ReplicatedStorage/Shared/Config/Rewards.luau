-- Онлайн-награды, ежедневная серия и ежедневные квесты.

local Rewards = {}

-- DEBUG = true: таймеры онлайн-наград в секундах (DEBUG_ONLINE_SECONDS),
-- а «день» для ежедневной награды и квестов длится DEBUG_DAY_SECONDS.
Rewards.DEBUG = false
Rewards.DEBUG_ONLINE_SECONDS = { 10, 20, 30 }
Rewards.DEBUG_DAY_SECONDS = 60

-- Сундуки за время онлайн (сбрасываются при выходе из игры)
-- coins = {min, max}; crystalChance — шанс кристаллов (пет «кристаллы +%» его повышает)
Rewards.Online = {
	{ minutes = 5, coins = { 50, 100 }, crystalChance = 0.10, crystals = { 5, 10 } },
	{ minutes = 15, coins = { 150, 250 }, crystalChance = 0.25, crystals = { 10, 20 } },
	{ minutes = 30, coins = { 400, 600 }, crystalChance = 0.50, crystals = { 20, 30 } },
}

-- Ежедневная серия из 7 дней. Пропустил день — серия начинается заново.
Rewards.Daily = {
	{ coins = 100 },
	{ coins = 150 },
	{ coins = 200, crystals = 5 },
	{ coins = 250 },
	{ coins = 300, crystals = 10 },
	{ coins = 400 },
	{ coins = 1000, crystals = 50 }, -- 7-й день — большая награда
}

-- Ежедневные квесты. kind: kill / clear / duel
Rewards.Quests = {
	kill_enemies = { name = "Победи 20 врагов", kind = "kill", target = 20, reward = { coins = 200 } },
	clear_level = { name = "Пройди любой уровень", kind = "clear", target = 1, reward = { coins = 300 } },
	play_duel = { name = "Сыграй дуэль", kind = "duel", target = 1, reward = { coins = 150, crystals = 5 } },
}

Rewards.QUEST_ORDER = { "kill_enemies", "clear_level", "play_duel" }

function Rewards.onlineThreshold(index)
	if Rewards.DEBUG then
		return Rewards.DEBUG_ONLINE_SECONDS[index] or Rewards.Online[index].minutes * 60
	end
	return Rewards.Online[index].minutes * 60
end

function Rewards.dayLength()
	if Rewards.DEBUG then
		return Rewards.DEBUG_DAY_SECONDS
	end
	return 24 * 60 * 60
end

return Rewards
