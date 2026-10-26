-- Редкости героев и петов (общие названия и цвета)

local Rarities = {}

Rarities.ORDER = { "Common", "Rare", "Epic", "Legendary" }

Rarities.info = {
	Common = { name = "Обычный", color = Color3.fromRGB(200, 200, 200) },
	Rare = { name = "Редкий", color = Color3.fromRGB(80, 160, 255) },
	Epic = { name = "Эпический", color = Color3.fromRGB(190, 90, 255) },
	Legendary = { name = "Легендарный", color = Color3.fromRGB(255, 190, 40) },
}

function Rarities.get(rarity)
	return Rarities.info[rarity] or Rarities.info.Common
end

return Rarities
