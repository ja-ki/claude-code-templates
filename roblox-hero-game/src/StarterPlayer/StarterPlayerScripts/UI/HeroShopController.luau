-- Магазин героев (покупка за монеты, выбор) + донат-магазин (геймпассы и товары).
-- Список героев одновременно служит «книгой коллекции»: видно, кто уже получен.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Remotes = require(Shared.Remotes)
local Heroes = require(Shared.Config.Heroes)
local Rarities = require(Shared.Config.Rarities)
local Economy = require(Shared.Config.Economy)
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

	local card = Widgets.card(panel.content, 118, order)
	Widgets.label({
		Text = string.format("%s  •  %s  •  %s", hero.name, Heroes.ROLE_NAMES[hero.role] or hero.role, rarity.name),
		TextColor3 = rarity.color,
		TextSize = 20,
		Size = UDim2.new(1, -150, 0, 24),
		Parent = card,
	})
	Widgets.label({
		Text = string.format("❤ %d   ⚔ %d   👟 %d", hero.hp, hero.damage, hero.speed),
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
	else
		local canAfford = data.coins >= hero.price
		text = "🪙 " .. Widgets.formatNumber(hero.price)
		color = canAfford and Colors.accent or Colors.disabled
		action = function()
			Remotes.get("BuyHero"):FireServer(hero.id)
		end
	end
	Widgets.button(text, action, {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, 0, 0.5, 0),
		Size = UDim2.fromOffset(140, 44),
		BackgroundColor3 = color,
		TextColor3 = (color == Colors.accent) and Color3.new(0, 0, 0) or Colors.text,
		Parent = card,
	})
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
	for _, heroId in ipairs(Heroes.ORDER) do
		heroCard(Heroes.list[heroId], data, nextOrder())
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
