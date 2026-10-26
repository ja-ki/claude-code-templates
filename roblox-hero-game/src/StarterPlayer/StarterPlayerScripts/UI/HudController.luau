-- HUD: баланс, меню, панель способностей (ПК: ЛКМ/Q/E/R, телефон: кнопки),
-- уведомления, баннеры, строка статуса и мировой босс.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Remotes = require(Shared.Remotes)
local Heroes = require(Shared.Config.Heroes)
local Widgets = require(script.Parent.Widgets)
local State = require(script.Parent.State)

local HudController = {}

local player = Players.LocalPlayer
local Colors = Widgets.Colors

local coinsLabel, crystalsLabel
local menuFrame, statusLabel, bannerLabel, toastFrame
local actionFrame
local abilityButtons = {} -- [slot] = { button, nameLabel, cdLabel }
local ultBar
local statusLines = {}
local statusOrder = { "level", "duel", "worldboss" }
local bannerToken = 0
local toastCounter = 0

local SLOT_KEYS = {
	{ slot = "basic", key = "ЛКМ" },
	{ slot = "ability1", key = "Q" },
	{ slot = "ability2", key = "E" },
	{ slot = "ult", key = "R" },
}

local TOAST_COLORS = {
	info = Color3.fromRGB(60, 70, 110),
	success = Color3.fromRGB(40, 130, 80),
	warning = Color3.fromRGB(170, 110, 30),
	error = Color3.fromRGB(150, 50, 50),
}

local function serverNow()
	return workspace:GetServerTimeNow()
end

-- ===== Публичное API для других контроллеров =====

function HudController.addMenuButton(text, order, onClick)
	return Widgets.button(text, onClick, {
		Size = UDim2.new(1, 0, 0, 40),
		LayoutOrder = order,
		TextSize = 17,
		Parent = menuFrame,
	})
end

-- Строка статуса сверху (несколько источников: уровень, дуэль, босс)
function HudController.setStatus(key, text)
	statusLines[key] = text
	local lines = {}
	for _, k in ipairs(statusOrder) do
		if statusLines[k] and statusLines[k] ~= "" then
			table.insert(lines, statusLines[k])
		end
	end
	statusLabel.Text = table.concat(lines, "\n")
	statusLabel.Visible = #lines > 0
end

-- Большой текст по центру экрана
function HudController.showBanner(text, duration, color)
	bannerToken += 1
	local token = bannerToken
	bannerLabel.Text = text
	bannerLabel.TextColor3 = color or Colors.accent
	bannerLabel.TextTransparency = 0
	bannerLabel.TextStrokeTransparency = 0
	bannerLabel.Visible = true
	task.delay(duration or 2, function()
		if token == bannerToken then
			bannerLabel.Visible = false
		end
	end)
end

function HudController.toast(text, kind)
	toastCounter -= 1 -- новые уведомления сверху
	local toast = Widgets.label({
		Text = text,
		TextSize = 16,
		TextXAlignment = Enum.TextXAlignment.Center,
		BackgroundTransparency = 0.1,
		BackgroundColor3 = TOAST_COLORS[kind] or TOAST_COLORS.info,
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		LayoutOrder = toastCounter,
		Parent = toastFrame,
	})
	Widgets.corner(toast, 8)
	Widgets.padding(toast, 6)
	task.delay(4, function()
		local tween = TweenService:Create(toast, TweenInfo.new(0.4), { TextTransparency = 1, BackgroundTransparency = 1 })
		tween:Play()
		tween.Completed:Wait()
		toast:Destroy()
	end)
	-- Не больше 5 уведомлений на экране
	local toasts = {}
	for _, child in ipairs(toastFrame:GetChildren()) do
		if child:IsA("TextLabel") then
			table.insert(toasts, child)
		end
	end
	if #toasts > 5 then
		table.sort(toasts, function(a, b)
			return a.LayoutOrder > b.LayoutOrder
		end)
		toasts[1]:Destroy()
	end
end

-- Кнопка действия под строкой статуса (покинуть уровень, в бой и т.п.)
function HudController.addActionButton(text, onClick, color)
	local button = Widgets.button(text, onClick, {
		Size = UDim2.fromOffset(170, 36),
		BackgroundColor3 = color or Colors.button,
		Visible = false,
		Parent = actionFrame,
	})
	return button
end

-- ===== Способности =====

local function getAimPosition()
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not root then
		return nil
	end
	-- На ПК целимся мышкой, на телефоне — куда смотрит герой
	if UserInputService.MouseEnabled then
		local camera = workspace.CurrentCamera
		local mouse = UserInputService:GetMouseLocation()
		local ray = camera:ViewportPointToRay(mouse.X, mouse.Y)
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Exclude
		params.FilterDescendantsInstances = { character }
		local hit = workspace:Raycast(ray.Origin, ray.Direction * 500, params)
		if hit then
			return hit.Position
		end
	end
	return root.Position + root.CFrame.LookVector * 15
end

local function useAbility(slot)
	local readyAt = player:GetAttribute("CD_" .. slot) or 0
	if readyAt > serverNow() then
		return
	end
	if slot == "ult" and (player:GetAttribute("UltCharge") or 0) < 1 then
		return
	end
	Remotes.get("UseAbility"):FireServer(slot, getAimPosition())
end

local function refreshAbilityNames()
	local heroId = player:GetAttribute("HeroId") or (State.data and State.data.selectedHero) or Heroes.DEFAULT_HERO
	local hero = Heroes.list[heroId] or Heroes.list[Heroes.DEFAULT_HERO]
	local names = {
		basic = hero.basic.name,
		ability1 = hero.abilities[1].name,
		ability2 = hero.abilities[2].name,
		ult = hero.ultimate.name,
	}
	for slot, entry in pairs(abilityButtons) do
		entry.nameLabel.Text = names[slot]
	end
end

local function updateCooldowns()
	local t = serverNow()
	for slot, entry in pairs(abilityButtons) do
		local remaining = (player:GetAttribute("CD_" .. slot) or 0) - t
		if remaining > 0 then
			entry.cdLabel.Text = string.format("%.1f", remaining)
			entry.cdLabel.Visible = true
			entry.button.BackgroundColor3 = Colors.disabled
		else
			entry.cdLabel.Visible = false
			entry.button.BackgroundColor3 = Colors.button
		end
	end
	local charge = player:GetAttribute("UltCharge") or 0
	ultBar.Size = UDim2.fromScale(charge, 1)
	local ult = abilityButtons.ult
	if charge < 1 then
		ult.button.BackgroundColor3 = Colors.disabled
	elseif not ult.cdLabel.Visible then
		ult.button.BackgroundColor3 = Colors.warning
	end
end

local function buildAbilityBar(gui)
	local bar = Widgets.new("Frame", {
		Name = "AbilityBar",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -12),
		Size = UDim2.fromOffset(4 * 92 + 3 * 8, 96),
		BackgroundTransparency = 1,
		Parent = gui,
	})
	Widgets.list(bar, 8, Enum.FillDirection.Horizontal)

	for index, info in ipairs(SLOT_KEYS) do
		local button = Widgets.button("", function()
			useAbility(info.slot)
		end, {
			Size = UDim2.fromOffset(92, 80),
			LayoutOrder = index,
			Parent = bar,
		})
		Widgets.label({
			Text = info.key,
			TextSize = 14,
			TextColor3 = Colors.accent,
			TextXAlignment = Enum.TextXAlignment.Center,
			Size = UDim2.new(1, 0, 0, 18),
			Position = UDim2.fromOffset(0, 4),
			Parent = button,
		})
		local nameLabel = Widgets.label({
			Text = "",
			TextSize = 14,
			TextXAlignment = Enum.TextXAlignment.Center,
			Size = UDim2.new(1, -6, 0, 40),
			Position = UDim2.fromOffset(3, 24),
			Parent = button,
		})
		local cdLabel = Widgets.label({
			Text = "",
			TextSize = 26,
			TextXAlignment = Enum.TextXAlignment.Center,
			TextStrokeTransparency = 0,
			Size = UDim2.fromScale(1, 1),
			Visible = false,
			Parent = button,
		})
		abilityButtons[info.slot] = { button = button, nameLabel = nameLabel, cdLabel = cdLabel }
	end

	-- Полоска заряда ультимейта под кнопкой R
	local ultBack = Widgets.new("Frame", {
		Size = UDim2.new(1, 0, 0, 6),
		Position = UDim2.new(0, 0, 1, 2),
		BackgroundColor3 = Color3.fromRGB(30, 30, 30),
		BorderSizePixel = 0,
		Parent = abilityButtons.ult.button,
	})
	ultBar = Widgets.new("Frame", {
		Size = UDim2.fromScale(0, 1),
		BackgroundColor3 = Colors.accent,
		BorderSizePixel = 0,
		Parent = ultBack,
	})
end

-- ===== Мировой босс =====

local worldBoss = { state = "waiting", nextSpawnAt = 0 }
local joinBossButton, leaveBossButton

local function updateWorldBossStatus()
	local activity = player:GetAttribute("Activity") or "Lobby"
	if worldBoss.state == "active" then
		local text = string.format("🐉 %s: %s / %s HP", worldBoss.name or "Мировой босс", Widgets.formatNumber(worldBoss.hp or 0), Widgets.formatNumber(worldBoss.maxHp or 0))
		if worldBoss.endsAt then
			text ..= "  •  " .. Widgets.formatTime(worldBoss.endsAt - serverNow())
		end
		HudController.setStatus("worldboss", text)
	elseif worldBoss.nextSpawnAt and worldBoss.nextSpawnAt > 0 then
		HudController.setStatus("worldboss", "🐉 Мировой босс через " .. Widgets.formatTime(worldBoss.nextSpawnAt - serverNow()))
	else
		HudController.setStatus("worldboss", nil)
	end
	joinBossButton.Visible = worldBoss.state == "active" and activity == "Lobby"
	leaveBossButton.Visible = activity == "WorldBoss"
end

local function onWorldBossState(payload)
	if type(payload) ~= "table" then
		return
	end
	if payload.state == "ended" then
		if payload.result == "defeated" then
			HudController.showBanner("Мировой босс повержен!", 3, Colors.good)
		else
			HudController.showBanner("Мировой босс улетел…", 3, Colors.warning)
		end
		worldBoss = { state = "waiting", nextSpawnAt = payload.nextSpawnAt, name = payload.name }
	else
		local wasActive = worldBoss.state == "active"
		worldBoss = payload
		if payload.state == "active" and not wasActive then
			HudController.showBanner("🐉 " .. (payload.name or "Мировой босс") .. " появился!", 3, Colors.bad)
		end
	end
	updateWorldBossStatus()
end

-- ===== init =====

function HudController.init()
	local gui = Widgets.getScreenGui()

	-- Баланс (слева сверху)
	local currency = Widgets.new("Frame", {
		Position = UDim2.fromOffset(12, 12),
		Size = UDim2.fromOffset(170, 76),
		BackgroundColor3 = Colors.background,
		BackgroundTransparency = 0.2,
		Parent = gui,
	})
	Widgets.corner(currency, 10)
	Widgets.padding(currency, 8)
	Widgets.list(currency, 4)
	coinsLabel = Widgets.label({ Text = "🪙 0", TextSize = 22, Size = UDim2.new(1, 0, 0, 28), Parent = currency })
	crystalsLabel = Widgets.label({ Text = "💎 0", TextSize = 22, Size = UDim2.new(1, 0, 0, 28), Parent = currency })

	-- Меню (слева)
	menuFrame = Widgets.new("Frame", {
		Position = UDim2.fromOffset(12, 100),
		Size = UDim2.fromOffset(150, 300),
		BackgroundTransparency = 1,
		Parent = gui,
	})
	Widgets.list(menuFrame, 6)

	-- Статус (сверху по центру)
	statusLabel = Widgets.label({
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 8),
		Size = UDim2.fromOffset(460, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 0.3,
		BackgroundColor3 = Colors.background,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextSize = 18,
		Visible = false,
		Parent = gui,
	})
	Widgets.corner(statusLabel, 8)
	Widgets.padding(statusLabel, 6)

	-- Кнопки действий под статусом
	actionFrame = Widgets.new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 90),
		Size = UDim2.fromOffset(360, 40),
		BackgroundTransparency = 1,
		Parent = gui,
	})
	local actionLayout = Widgets.list(actionFrame, 8, Enum.FillDirection.Horizontal)
	actionLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center

	-- Баннер по центру
	bannerLabel = Widgets.label({
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.35),
		Size = UDim2.fromOffset(700, 90),
		TextSize = 48,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextStrokeTransparency = 0,
		Visible = false,
		ZIndex = 10,
		Parent = gui,
	})

	-- Уведомления (справа сверху)
	toastFrame = Widgets.new("Frame", {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -12, 0, 12),
		Size = UDim2.fromOffset(300, 400),
		BackgroundTransparency = 1,
		Parent = gui,
	})
	Widgets.list(toastFrame, 6)

	buildAbilityBar(gui)

	joinBossButton = HudController.addActionButton("🐉 В бой!", function()
		Remotes.get("JoinWorldBoss"):FireServer()
	end, Colors.bad)
	leaveBossButton = HudController.addActionButton("Покинуть арену", function()
		Remotes.get("LeaveWorldBoss"):FireServer()
	end, Colors.disabled)

	State.onChange(function(data)
		coinsLabel.Text = "🪙 " .. Widgets.formatNumber(data.coins)
		crystalsLabel.Text = "💎 " .. Widgets.formatNumber(data.crystals)
		refreshAbilityNames()
	end)
	player:GetAttributeChangedSignal("HeroId"):Connect(refreshAbilityNames)
	player:GetAttributeChangedSignal("Activity"):Connect(updateWorldBossStatus)

	Remotes.get("Notify").OnClientEvent:Connect(function(text, kind)
		if type(text) == "string" then
			HudController.toast(text, kind)
		end
	end)
	Remotes.get("WorldBossState").OnClientEvent:Connect(onWorldBossState)

	-- Управление: ЛКМ — удар, Q/E — способности, R — ультимейт
	UserInputService.InputBegan:Connect(function(input, processed)
		if processed then
			return
		end
		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			useAbility("basic")
		elseif input.KeyCode == Enum.KeyCode.Q or input.KeyCode == Enum.KeyCode.ButtonX then
			useAbility("ability1")
		elseif input.KeyCode == Enum.KeyCode.E or input.KeyCode == Enum.KeyCode.ButtonY then
			useAbility("ability2")
		elseif input.KeyCode == Enum.KeyCode.R or input.KeyCode == Enum.KeyCode.ButtonB then
			useAbility("ult")
		elseif input.KeyCode == Enum.KeyCode.ButtonR2 then
			useAbility("basic")
		end
	end)

	local accumulator = 0
	local secondAccumulator = 0
	RunService.Heartbeat:Connect(function(dt)
		accumulator += dt
		secondAccumulator += dt
		if accumulator >= 0.1 then
			accumulator = 0
			updateCooldowns()
		end
		if secondAccumulator >= 1 then
			secondAccumulator = 0
			updateWorldBossStatus()
		end
	end)

	refreshAbilityNames()
end

return HudController
