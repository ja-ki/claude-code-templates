-- Конфиг героев. Все цифры баланса — здесь, системы их только читают.
--
-- Урон способности = hero.damage * ability.damageMult.
-- Поле kind определяет, какой обработчик в CombatService используется:
--   melee           — удар по ближайшей цели в радиусе range
--   projectile      — снаряд по прямой (range, radius, slowFactor/slowDuration — замедление)
--   aoe_self        — взрыв вокруг героя (radius)
--   dash            — рывок вперёд на distance, бьёт всех на пути (radius)
--   teleport_behind — телепорт за спину цели в пределах range и удар
--   dot             — удар + урон со временем (dotTicks, dotInterval, dotMult)
--   wall            — стена перед героем (width, height, thickness, duration)
--   storm           — серия ударов по области вокруг точки прицела (ticks, interval, radius)
--   multi_hit       — серия ударов по одной цели (hits, interval)
--   freeze          — урон и оглушение всех вокруг (radius, stunDuration)
-- Ультимейт заряжается нанесённым уроном: нужно набрать chargeRequired.
-- world — с какого мира героя можно купить (дешёвые — в первом мире).

local Heroes = {}

Heroes.DEFAULT_HERO = "thunderer"

-- Порядок показа в магазине
Heroes.ORDER = { "thunderer", "boulder", "shadow", "ranger_x", "cryos", "flame" }

Heroes.ROLE_NAMES = {
	Tank = "Танк",
	Brawler = "Боец",
	Ranged = "Стрелок",
	Mage = "Маг",
}

Heroes.list = {
	thunderer = {
		id = "thunderer",
		world = 1, -- продаётся с мира 1
		name = "Громобой",
		role = "Brawler",
		rarity = "Common",
		price = 0,
		hp = 100,
		damage = 10,
		speed = 18,
		color = Color3.fromRGB(255, 200, 40),
		accentColor = Color3.fromRGB(50, 80, 200),
		description = "Повелитель молний. Врывается в толпу и бьёт по площади.",
		basic = { name = "Удар", kind = "melee", cooldown = 0.5, range = 7, damageMult = 1 },
		abilities = {
			{
				id = "lightning_strike",
				name = "Удар молнией",
				kind = "aoe_self",
				cooldown = 6,
				radius = 11,
				damageMult = 2.5,
				fxColor = Color3.fromRGB(255, 240, 120),
			},
			{
				id = "dash",
				name = "Рывок",
				kind = "dash",
				cooldown = 5,
				distance = 24,
				radius = 5,
				damageMult = 1.2,
				fxColor = Color3.fromRGB(255, 220, 90),
			},
		},
		ultimate = {
			id = "thunderstorm",
			name = "Гроза",
			kind = "storm",
			cooldown = 1,
			chargeRequired = 150,
			range = 40,
			radius = 16,
			ticks = 5,
			interval = 0.5,
			damageMult = 1.4,
			fxColor = Color3.fromRGB(180, 220, 255),
		},
	},

	shadow = {
		id = "shadow",
		world = 1, -- продаётся с мира 1
		name = "Тень",
		role = "Brawler",
		rarity = "Rare",
		price = 1500,
		hp = 80,
		damage = 14,
		speed = 22,
		color = Color3.fromRGB(70, 60, 110),
		accentColor = Color3.fromRGB(140, 255, 120),
		description = "Быстрый и неуловимый. Появляется за спиной и травит ядом.",
		basic = { name = "Удар", kind = "melee", cooldown = 0.4, range = 6, damageMult = 1 },
		abilities = {
			{
				id = "shadow_step",
				name = "Шаг тени",
				kind = "teleport_behind",
				cooldown = 7,
				range = 30,
				damageMult = 2,
				fxColor = Color3.fromRGB(120, 80, 200),
			},
			{
				id = "poison_blade",
				name = "Ядовитый клинок",
				kind = "dot",
				cooldown = 8,
				range = 8,
				damageMult = 0.8,
				dotTicks = 5,
				dotInterval = 1,
				dotMult = 0.5,
				fxColor = Color3.fromRGB(120, 255, 90),
			},
		},
		ultimate = {
			id = "blade_flurry",
			name = "Вихрь клинков",
			kind = "multi_hit",
			cooldown = 1,
			chargeRequired = 160,
			range = 12,
			hits = 8,
			interval = 0.15,
			damageMult = 0.9,
			fxColor = Color3.fromRGB(200, 160, 255),
		},
	},

	cryos = {
		id = "cryos",
		world = 2, -- продаётся с мира 2
		name = "Криос",
		role = "Mage",
		rarity = "Epic",
		price = 6000,
		hp = 90,
		damage = 12,
		speed = 16,
		color = Color3.fromRGB(120, 200, 255),
		accentColor = Color3.fromRGB(240, 250, 255),
		description = "Ледяной маг. Замедляет, ставит стены и замораживает всех вокруг.",
		basic = {
			name = "Ледышка",
			kind = "projectile",
			cooldown = 0.7,
			range = 40,
			radius = 2,
			damageMult = 0.9,
			projectileSpeed = 140,
		},
		abilities = {
			{
				id = "ice_bolt",
				name = "Ледяной снаряд",
				kind = "projectile",
				cooldown = 4,
				range = 60,
				radius = 3,
				damageMult = 1.8,
				slowFactor = 0.5,
				slowDuration = 3,
				projectileSpeed = 110,
				fxColor = Color3.fromRGB(150, 230, 255),
			},
			{
				id = "ice_wall",
				name = "Ледяная стена",
				kind = "wall",
				cooldown = 10,
				distance = 8,
				width = 16,
				height = 9,
				thickness = 2,
				duration = 6,
				damageMult = 0.5,
				slowFactor = 0.4,
				slowDuration = 2,
				fxColor = Color3.fromRGB(180, 240, 255),
			},
		},
		ultimate = {
			id = "deep_freeze",
			name = "Глубокая заморозка",
			kind = "freeze",
			cooldown = 1,
			chargeRequired = 170,
			radius = 20,
			damageMult = 2,
			stunDuration = 3,
			fxColor = Color3.fromRGB(200, 245, 255),
		},
	},

	boulder = {
		id = "boulder",
		world = 1,
		name = "Булыжник",
		role = "Tank",
		rarity = "Common",
		price = 500,
		hp = 160,
		damage = 8,
		speed = 14,
		color = Color3.fromRGB(140, 120, 100),
		accentColor = Color3.fromRGB(230, 140, 40),
		description = "Каменный танк: много здоровья, оглушает всех вокруг.",
		basic = { name = "Удар", kind = "melee", cooldown = 0.7, range = 7, damageMult = 1.1 },
		abilities = {
			{
				id = "quake",
				name = "Землетрясение",
				kind = "aoe_self",
				cooldown = 7,
				radius = 12,
				damageMult = 2,
				fxColor = Color3.fromRGB(200, 160, 110),
			},
			{
				id = "ram",
				name = "Таран",
				kind = "dash",
				cooldown = 6,
				distance = 18,
				radius = 6,
				damageMult = 1.5,
				fxColor = Color3.fromRGB(230, 140, 40),
			},
		},
		ultimate = {
			id = "stone_fortress",
			name = "Каменная крепость",
			kind = "freeze",
			cooldown = 1,
			chargeRequired = 150,
			radius = 16,
			damageMult = 1.5,
			stunDuration = 2.5,
			fxColor = Color3.fromRGB(180, 150, 120),
		},
	},

	ranger_x = {
		id = "ranger_x",
		world = 2,
		name = "Рейнджер-Х",
		role = "Ranged",
		rarity = "Rare",
		price = 4000,
		hp = 85,
		damage = 13,
		speed = 19,
		color = Color3.fromRGB(60, 150, 80),
		accentColor = Color3.fromRGB(255, 230, 120),
		description = "Стрелок: бьёт издалека и отпрыгивает от врагов.",
		basic = {
			name = "Выстрел",
			kind = "projectile",
			cooldown = 0.45,
			range = 50,
			radius = 1.5,
			damageMult = 0.8,
			projectileSpeed = 160,
			fxColor = Color3.fromRGB(255, 240, 150),
		},
		abilities = {
			{
				id = "charged_shot",
				name = "Заряженный выстрел",
				kind = "projectile",
				cooldown = 5,
				range = 70,
				radius = 2.5,
				damageMult = 2.6,
				projectileSpeed = 180,
				fxColor = Color3.fromRGB(255, 220, 60),
			},
			{
				id = "leap",
				name = "Отскок",
				kind = "dash",
				cooldown = 6,
				distance = 20,
				radius = 0,
				damageMult = 0, -- только перемещение
				fxColor = Color3.fromRGB(120, 220, 140),
			},
		},
		ultimate = {
			id = "arrow_rain",
			name = "Град стрел",
			kind = "storm",
			cooldown = 1,
			chargeRequired = 170,
			range = 50,
			radius = 14,
			ticks = 6,
			interval = 0.4,
			damageMult = 1.3,
			fxColor = Color3.fromRGB(255, 240, 150),
		},
	},

	flame = {
		id = "flame",
		world = 3,
		name = "Пламень",
		role = "Mage",
		rarity = "Legendary",
		price = 20000,
		hp = 110,
		damage = 20,
		speed = 18,
		color = Color3.fromRGB(255, 110, 30),
		accentColor = Color3.fromRGB(255, 230, 80),
		description = "Легендарный огненный маг. Огненные шары и метеоритный дождь.",
		basic = {
			name = "Искра",
			kind = "projectile",
			cooldown = 0.6,
			range = 45,
			radius = 2,
			damageMult = 0.9,
			projectileSpeed = 140,
			fxColor = Color3.fromRGB(255, 160, 40),
		},
		abilities = {
			{
				id = "fireball",
				name = "Огненный шар",
				kind = "projectile",
				cooldown = 4,
				range = 60,
				radius = 4,
				damageMult = 2.2,
				projectileSpeed = 100,
				fxColor = Color3.fromRGB(255, 90, 20),
			},
			{
				id = "fire_ring",
				name = "Огненное кольцо",
				kind = "aoe_self",
				cooldown = 8,
				radius = 14,
				damageMult = 2,
				fxColor = Color3.fromRGB(255, 140, 30),
			},
		},
		ultimate = {
			id = "meteor_rain",
			name = "Метеоритный дождь",
			kind = "storm",
			cooldown = 1,
			chargeRequired = 200,
			range = 45,
			radius = 18,
			ticks = 6,
			interval = 0.45,
			damageMult = 1.6,
			fxColor = Color3.fromRGB(255, 120, 30),
		},
	},
}

function Heroes.get(heroId)
	return Heroes.list[heroId]
end

return Heroes
