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

local Heroes = {}

Heroes.DEFAULT_HERO = "thunderer"

-- Порядок показа в магазине
Heroes.ORDER = { "thunderer", "shadow", "cryos" }

Heroes.ROLE_NAMES = {
	Tank = "Танк",
	Brawler = "Боец",
	Ranged = "Стрелок",
	Mage = "Маг",
}

Heroes.list = {
	thunderer = {
		id = "thunderer",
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
}

function Heroes.get(heroId)
	return Heroes.list[heroId]
end

return Heroes
