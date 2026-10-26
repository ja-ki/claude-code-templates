-- Экономика: стартовые валюты, формулы наград, таймеры, магазин.

local Economy = {}

Economy.STARTING_COINS = 0
Economy.STARTING_CRYSTALS = 0
Economy.MAX_CURRENCY = 1e12 -- защита от переполнения

-- ===== PvE =====
-- coinsPerKill = 10 * 1.3^(level-1)
function Economy.coinsPerKill(level)
	return 10 * 1.3 ^ (level - 1)
end

-- levelClearBonus = 100 * 1.4^(level-1)
function Economy.levelClearBonus(level)
	return 100 * 1.4 ^ (level - 1)
end

-- Убийство сюжетного босса приносит как N обычных врагов (плюс бонус за уровень)
Economy.BOSS_KILL_COINS_MULT = 5

-- ===== PvP (дружеские дуэли) =====
-- Награды в PvP НЕ усиливаются петами и геймпассами
Economy.Duel = {
	INVITE_TIMEOUT = 20, -- сек, сколько живёт приглашение
	COUNTDOWN = 3,
	MAX_DURATION = 120, -- после этого побеждает тот, у кого больше HP (в %)
	RETURN_DELAY = 3,
	WIN_COINS = 50,
	LOSS_COINS = 0,
}

-- ===== Мировой босс =====
Economy.WorldBoss = {
	DEBUG = false, -- true = босс каждые DEBUG_INTERVAL секунд (для теста в Studio)
	INTERVAL = 60 * 60, -- раз в 60 минут
	DEBUG_INTERVAL = 2 * 60, -- 2 минуты
	WARNING_SECONDS = 2 * 60, -- уведомление за 2 минуты
	DURATION = 5 * 60, -- если не убили за 5 минут — босс уходит без награды
	RETURN_DELAY = 6,
	-- Награда делится по вкладу (доле нанесённого урона)
	COINS_POOL = 2000,
	CRYSTALS_POOL = 150,
	MIN_SHARE = 0.01, -- меньше 1% урона — без награды (защита от AFK)
	MIN_CRYSTALS = 5,
}

-- ===== Магазин (Robux) =====
-- ID товаров — в AssetIds.luau. Ключи здесь и там должны совпадать.
Economy.Shop = {
	-- В Studio товары без ID выдаются бесплатно — удобно тестировать.
	-- На живом сервере это не работает (проверка RunService:IsStudio()).
	DEBUG_FREE_IN_STUDIO = true,

	GamePasses = {
		DoubleCoins = {
			name = "x2 монеты",
			description = "Удваивает монеты в PvE (в дуэлях не работает)",
			coinMultiplier = 2,
		},
		ExtraPetSlot = {
			name = "+1 слот пета",
			description = "Можно надеть ещё одного пета",
			extraSlots = 1,
		},
	},

	Products = {
		Crystals100 = { name = "100 кристаллов", description = "Пакет кристаллов", crystals = 100 },
		Crystals550 = { name = "550 кристаллов", description = "Большой пакет кристаллов", crystals = 550 },
		PetDrake = { name = "Дракончик", description = "Конкретный эпический пет (не случайный)", petId = "pet_drake" },
	},

	-- Порядок показа в UI
	PASS_ORDER = { "DoubleCoins", "ExtraPetSlot" },
	PRODUCT_ORDER = { "Crystals100", "Crystals550", "PetDrake" },
}

return Economy
