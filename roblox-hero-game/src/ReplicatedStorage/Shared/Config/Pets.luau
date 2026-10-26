-- Петы и яйца. Бусты действуют только на фарм (в дуэлях отключены).
-- boosts: coins / crystals / xp — доля (+0.05 = +5%).

local Pets = {}

Pets.MAX_INVENTORY = 100
Pets.MAX_SLOTS = 3
Pets.BASE_SLOTS = 1
-- 3-й слот открывается «прокачкой»: после прохождения этого уровня
Pets.SLOT_UNLOCK_LEVEL = 5

Pets.ORDER = { "pet_slime", "pet_wolf", "pet_owl", "pet_drake", "pet_phoenix" }

Pets.list = {
	pet_slime = {
		id = "pet_slime",
		name = "Слизень",
		rarity = "Common",
		boosts = { coins = 0.05 },
		color = Color3.fromRGB(120, 230, 120),
		size = 1.4,
	},
	pet_wolf = {
		id = "pet_wolf",
		name = "Волчонок",
		rarity = "Common",
		boosts = { coins = 0.08 },
		color = Color3.fromRGB(160, 160, 175),
		size = 1.5,
	},
	pet_owl = {
		id = "pet_owl",
		name = "Сова",
		rarity = "Rare",
		boosts = { crystals = 0.10 },
		color = Color3.fromRGB(170, 120, 70),
		size = 1.5,
	},
	pet_drake = {
		id = "pet_drake",
		name = "Дракончик",
		rarity = "Epic",
		boosts = { coins = 0.15 },
		color = Color3.fromRGB(230, 80, 60),
		size = 1.7,
	},
	pet_phoenix = {
		id = "pet_phoenix",
		name = "Феникс",
		rarity = "Legendary",
		boosts = { coins = 0.20, crystals = 0.15 },
		color = Color3.fromRGB(255, 160, 30),
		size = 1.9,
		glow = true,
	},
}

-- Яйца. Случайные яйца — ТОЛЬКО за кристаллы (не за Robux).
-- chance — вес в процентах, шансы показываются в интерфейсе яйца.
Pets.Eggs = {
	basic_egg = {
		id = "basic_egg",
		name = "Яйцо героя",
		price = 100,
		currency = "crystals",
		pool = {
			{ id = "pet_slime", chance = 50 },
			{ id = "pet_wolf", chance = 25 },
			{ id = "pet_owl", chance = 15 },
			{ id = "pet_drake", chance = 7 },
			{ id = "pet_phoenix", chance = 3 },
		},
	},
}

Pets.EGG_ORDER = { "basic_egg" }

-- Подпись буста для UI: «монеты +5%, кристаллы +10%»
local BOOST_NAMES = { coins = "монеты", crystals = "кристаллы", xp = "опыт" }

function Pets.describeBoosts(boosts)
	local parts = {}
	for _, key in ipairs({ "coins", "crystals", "xp" }) do
		local value = boosts[key]
		if value and value > 0 then
			table.insert(parts, string.format("%s +%d%%", BOOST_NAMES[key], math.floor(value * 100 + 0.5)))
		end
	end
	if #parts == 0 then
		return "нет бонусов"
	end
	return table.concat(parts, ", ")
end

return Pets
