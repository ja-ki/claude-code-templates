-- Все ID ассетов и товаров в одном месте.
-- 0 / пустая строка = ещё не настроено (используются заглушки из Part'ов).

local AssetIds = {}

-- TODO: создать геймпассы в Creator Dashboard и вписать сюда их ID
AssetIds.GamePasses = {
	DoubleCoins = 0, -- x2 монеты
	ExtraPetSlot = 0, -- +1 слот пета
}

-- TODO: создать Developer Products и вписать ID
AssetIds.Products = {
	Crystals100 = 0, -- пакет 100 кристаллов
	Crystals550 = 0, -- пакет 550 кристаллов
	PetDrake = 0, -- конкретный пет «Дракончик» (не случайный!)
}

-- Картинки для UI (rbxassetid://...). Пусто = используются эмодзи/текст
AssetIds.Images = {
	Coin = "",
	Crystal = "",
	Heroes = {
		thunderer = "",
		shadow = "",
		cryos = "",
	},
	Pets = {
		pet_slime = "",
		pet_wolf = "",
		pet_owl = "",
		pet_drake = "",
		pet_phoenix = "",
	},
}

-- Звуки (rbxassetid://...). Пусто = без звука
AssetIds.Sounds = {
	Hit = "",
	Ability = "",
	EggOpen = "",
	BossSpawn = "",
}

return AssetIds
