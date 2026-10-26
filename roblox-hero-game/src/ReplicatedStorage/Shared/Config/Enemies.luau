-- Конфиг врагов и боссов. Формулы роста по уровню — здесь.

local Enemies = {}

-- Обычный враг (один тип на MVP, цвет/размер задаётся уровнем в Levels.luau)
Enemies.Basic = {
	name = "Робо-хулиган",
	baseHP = 40,
	hpGrowth = 1.25, -- enemyHP = 40 * 1.25^(level-1)
	baseDamage = 5,
	damageGrowth = 1.18, -- enemyDamage = 5 * 1.18^(level-1)
	speed = 12,
	attackRange = 4.5,
	attackCooldown = 2,
	attackWindup = 0.35, -- замах перед ударом: успеваешь отскочить
	aggroRange = 200,
}

function Enemies.hp(level)
	return Enemies.Basic.baseHP * Enemies.Basic.hpGrowth ^ (level - 1)
end

function Enemies.damage(level)
	return Enemies.Basic.baseDamage * Enemies.Basic.damageGrowth ^ (level - 1)
end

-- Сюжетный босс в конце каждого уровня: 2 фазы
Enemies.StoryBoss = {
	name = "Командор Хаос",
	hpMult = 12, -- HP = enemyHP(level) * hpMult
	damageMult = 2, -- урон = enemyDamage(level) * damageMult
	speed = 10,
	scale = 2.6,
	color = Color3.fromRGB(110, 60, 160),
	attackRange = 6,
	attackCooldown = 2.2,
	aggroRange = 300,

	-- Фаза 2 включается на 50% HP: быстрее, чаще бьёт, появляется рывок и помощники
	phase2Threshold = 0.5,
	phase2SpeedMult = 1.4,
	phase2CooldownMult = 0.6,
	phase2Color = Color3.fromRGB(200, 50, 70),
	phase2Minions = 2,

	-- Удар по земле (обе фазы)
	slam = { cooldown = 7, firstDelay = 3, radius = 12, telegraph = 1.2, damageMult = 1.5 },
	-- Рывок (только фаза 2)
	charge = { cooldown = 6, firstDelay = 2, distance = 35, width = 4, telegraph = 1, damageMult = 1.8, minDistance = 10 },
}

function Enemies.bossHp(level)
	return Enemies.hp(level) * Enemies.StoryBoss.hpMult
end

function Enemies.bossDamage(level)
	return Enemies.damage(level) * Enemies.StoryBoss.damageMult
end

-- Мировой (часовой) босс
Enemies.WorldBoss = {
	name = "Титан Бури",
	baseHP = 4000,
	hpPerExtraPlayer = 0.6, -- +60% HP за каждого игрока на сервере сверх первого
	damage = 15,
	speed = 9,
	scale = 4,
	color = Color3.fromRGB(60, 70, 90),
	attackRange = 8,
	attackCooldown = 2.5,
	aggroRange = 300,
	slam = { cooldown = 6, radius = 16, telegraph = 1.4, damageMult = 1.5 },
	meteor = { cooldown = 8, firstDelay = 5, radius = 8, telegraph = 1.6, damageMult = 1.2, maxTargets = 8 },
}

return Enemies
