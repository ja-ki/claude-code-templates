-- Прокачка героев за монеты: каждый уровень +HP и +урон.
-- Максимальный уровень зависит от открытого мира, а цена растёт с каждым
-- уровнем — поэтому в каждом следующем мире улучшения дороже.
-- В дуэлях прокачка НЕ действует (честный бой на базовых статах).

local Upgrades = {}

Upgrades.HP_PER_LEVEL = 0.08 -- +8% HP за уровень
Upgrades.DAMAGE_PER_LEVEL = 0.08 -- +8% урона за уровень

-- Предел прокачки: мир 1 — до 5, мир 2 — до 10, мир 3 — до 15
Upgrades.MAX_LEVEL_BY_WORLD = { 5, 10, 15 }

Upgrades.APPLY_IN_DUELS = false

-- Цена перехода с уровня level на level + 1 (level начинается с 0)
-- 0->1: 100, 4->5: ~440, 9->10: ~2 800, 14->15: ~18 000
function Upgrades.cost(level)
	return math.floor(100 * 1.45 ^ level / 10 + 0.5) * 10
end

function Upgrades.maxLevel(maxWorld)
	return Upgrades.MAX_LEVEL_BY_WORLD[maxWorld] or Upgrades.MAX_LEVEL_BY_WORLD[#Upgrades.MAX_LEVEL_BY_WORLD]
end

-- Множитель статов для уровня прокачки
function Upgrades.hpMult(level)
	return 1 + Upgrades.HP_PER_LEVEL * (level or 0)
end

function Upgrades.damageMult(level)
	return 1 + Upgrades.DAMAGE_PER_LEVEL * (level or 0)
end

return Upgrades
