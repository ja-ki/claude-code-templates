-- Магазин героев (покупка за монеты, выбор) + донат-магазин (геймпассы и товары).
-- Список героев одновременно служит «книгой коллекции»: видно, кто уже получен.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Remotes = require(Shared.Remotes)
local Heroes = require(Shared.Config.Heroes)
local Rarities = require(Shared.Config.Rarities)
local Economy = require(Shared.Config.Economy)
local Worlds = require(Shared.Config.Worlds)
local Upgrades = require(Shared.Config.Upgrades)
local Widgets = require(script.Parent.Widgets)
local State = require(script.Parent.State)
local HudController = require(script.Parent.HudController)

local HeroShopController = {}

local Colors = Widgets.Colors
local panel

local function heroCard(hero, data, order)
	local owned = data.ownedHeroes[hero.id] == true
	local selected = data.selectedHero == hero.id
	local rarity = Rarities.get(hero.rarity)
	local heroWorld = hero.world or 1
	local worldOpen = Worlds.isUnlocked(heroWorld, data.highestLevelCleared)
	local upgradeLevel = (data.heroUpgrades and tonumber(data.heroUpgrades[hero.id])) or 0
	local maxUpgrade = State.computed().maxUpgradeLevel or Upgrades.maxLevel(1)

	local card = Widgets.card(panel.content, owned and 150 or 118, order)
	Widgets.label({
		Text = string.format(
			"%s  •  %s  •  %s%s",
			hero.name,
			Heroes.ROLE_NAMES[hero.role] or hero.role,
			rarity.name,
			owned and string.format("  •  Ур. %d", upgradeLevel) or ""
		),
		TextColor3 = rarity.color,
		TextSize = 20,
		Size = UDim2.new(1, -150, 0, 24),
		Parent = card,
	})
	Widgets.label({
		Text = string.format(
			"❤ %d   ⚔ %.0f   👟 %d",
			math.floor(hero.hp * Upgrades.hpMult(upgradeLevel) + 0.5),
			hero.damage * Upgrades.damageMult(upgradeLevel),
			hero.speed
		),
		TextSize = 16,
		Position = UDim2.fromOffset(0, 26),
		Size = UDim2.new(1, -150, 0, 20),
		Parent = card,
	})
	Widgets.label({
		Text = string.format("Q: %s  •  E: %s  •  R: %s", hero.abilities[1].name, hero.abilities[2].name, hero.ultimate.name),
		TextSize = 14,
		TextColor3 = Colors.muted,
		Position = UDim2.fromOffset(0, 48),
		Size = UDim2.new(1, -150, 0, 20),
		Parent = card,
	})
	Widgets.label({
		Text = hero.description,
		TextSize = 14,
		TextColor3 = Colors.muted,
		Position = UDim2.fromOffset(0, 70),
		Size = UDim2.new(1, -150, 0, 32),
		Parent = card,
	})

	local text, color, action
	if selected then
		text, color = "✅ Выбран", Colors.good
	elseif owned then
		text, color = "Выбрать", Colors.button
		action = function()
			Remotes.get("SelectHero"):FireServer(hero.id)
		end
	elseif not worldOpen then
		text, color = "🔒 Мир " .. heroWorld, Colors.disabled
	else
		local canAfford = data.coins >= hero.price
		text = "🪙 " .. Widgets.formatNumber(hero.price)
		color = canAfford and Colors.accent or Colors.disabled
		action = function()
			Remotes.get("BuyHero"):FireServer(hero.id)
		end
	end
	Widgets.button(text, action, {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, 0, 0, 20),
		Size = UDim2.fromOffset(140, 44),
		BackgroundColor3 = color,
		TextColor3 = (color == Colors.accent) and Color3.new(0, 0, 0) or Colors.text,
		Parent = card,
	})

	-- Прокачка: цена растёт с каждым уровнем, предел — по открытому миру
	if owned then
		local atMax = upgradeLevel >= maxUpgrade
		local cost = Upgrades.cost(upgradeLevel)
		local info
		if atMax then
			info = upgradeLevel >= Upgrades.maxLevel(#Worlds.list) and "Прокачан до максимума!"
				or string.format("Максимум для твоего мира (%d). Открой следующий мир!", maxUpgrade)
		else
			info = string.format("Прокачка %d → %d: +%d%% HP и урона", upgradeLevel, upgradeLevel + 1, math.floor(Upgrades.HP_PER_LEVEL * 100))
		end
		Widgets.label({
			Text = info .. "  (в дуэлях не действует)",
			TextSize = 14,
			TextColor3 = Colors.accent,
			Position = UDim2.fromOffset(0, 108),
			Size = UDim2.new(1, -150, 0, 24),
			Parent = card,
		})
		local canUpgrade = not atMax and data.coins >= cost
		Widgets.button(atMax and "MAX" or ("⬆ 🪙 " .. Widgets.formatNumber(cost)), not atMax and function()
			Remotes.get("UpgradeHero"):FireServer(hero.id)
		end or nil, {
			AnchorPoint = Vector2.new(1, 1),
			Position = UDim2.new(1, 0, 1, 0),
			Size = UDim2.fromOffset(140, 36),
			BackgroundColor3 = canUpgrade and Color3.fromRGB(150, 90, 230) or Colors.disabled,
			Parent = card,
		})
	end
end

local function shopCard(kind, key, cfg, owned, order)
	local card = Widgets.card(panel.content, 64, order)
	Widgets.label({
		Text = cfg.name,
		TextSize = 18,
		Size = UDim2.new(1, -150, 0, 22),
		Parent = card,
	})
	Widgets.label({
		Text = cfg.description or "",
		TextSize = 14,
		TextColor3 = Colors.muted,
		Position = UDim2.fromOffset(0, 24),
		Size = UDim2.new(1, -150, 0, 22),
		Parent = card,
	})
	Widgets.button(owned and "✅ Куплено" or "Купить (R$)", not owned and function()
		Remotes.get("PromptPurchase"):FireServer(kind, key)
	end or nil, {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, 0, 0.5, 0),
		Size = UDim2.fromOffset(140, 40),
		BackgroundColor3 = owned and Colors.good or Color3.fromRGB(40, 170, 90),
		Parent = card,
	})
end

local function render()
	local data = State.data
	if not panel or not data then
		return
	end
	Widgets.clear(panel.content)

	local order = 0
	local function nextOrder()
		order += 1
		return order
	end

	local ownedCount = 0
	for _ in pairs(data.ownedHeroes) do
		ownedCount += 1
	end
	Widgets.sectionTitle(panel.content, string.format("Герои (получено %d из %d)", ownedCount, #Heroes.ORDER), nextOrder())
	-- Герои по мирам: дешёвые в первом, дорогие — дальше
	for _, world in ipairs(Worlds.list) do
		local unlocked = Worlds.isUnlocked(world.id, data.highestLevelCleared)
		Widgets.label({
			Text = string.format("%s Мир %d: %s", unlocked and "🌍" or "🔒", world.id, world.name),
			TextSize = 17,
			TextColor3 = unlocked and world.theme.accent or Colors.muted,
			LayoutOrder = nextOrder(),
			Parent = panel.content,
		})
		for _, heroId in ipairs(Heroes.ORDER) do
			local hero = Heroes.list[heroId]
			if (hero.world or 1) == world.id then
				heroCard(hero, data, nextOrder())
			end
		end
	end

	local ownedPasses = (data.computed and data.computed.ownedPasses) or {}
	Widgets.sectionTitle(panel.content, "Магазин (Robux)", nextOrder())
	Widgets.label({
		Text = "Донат ускоряет прогресс, но не даёт преимущества в дуэлях.",
		TextSize = 14,
		TextColor3 = Colors.muted,
		LayoutOrder = nextOrder(),
		Parent = panel.content,
	})
	for _, key in ipairs(Economy.Shop.PASS_ORDER) do
		shopCard("pass", key, Economy.Shop.GamePasses[key], ownedPasses[key] == true, nextOrder())
	end
	for _, key in ipairs(Economy.Shop.PRODUCT_ORDER) do
		shopCard("product", key, Economy.Shop.Products[key], false, nextOrder())
	end
end

function HeroShopController.init()
	panel = Widgets.createPanel("heroes", "Герои и магазин")
	HudController.addMenuButton("🦸 Герои", 1, function()
		Widgets.togglePanel("heroes")
	end)
	State.onChange(render)
end

return HeroShopController
