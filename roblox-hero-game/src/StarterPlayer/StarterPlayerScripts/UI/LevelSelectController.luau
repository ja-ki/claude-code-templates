-- Экран выбора уровней (с блокировкой непройденных) и статус текущего уровня.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Remotes = require(Shared.Remotes)
local Levels = require(Shared.Config.Levels)
local Economy = require(Shared.Config.Economy)
local Worlds = require(Shared.Config.Worlds)
local Widgets = require(script.Parent.Widgets)
local State = require(script.Parent.State)
local HudController = require(script.Parent.HudController)

local LevelSelectController = {}

local Colors = Widgets.Colors
local panel
local leaveButton
local currentLevel = nil

local function render()
	local data = State.data
	if not panel or not data then
		return
	end
	Widgets.clear(panel.content)
	local currentWorld = State.computed().currentWorld or 1

	local order = 0
	local function nextOrder()
		order += 1
		return order
	end

	Widgets.label({
		Text = "Пройди волны врагов и победи босса. Победа над 👑 главным боссом открывает следующий мир. В каждом мире враги сильнее, а награды больше.",
		TextSize = 15,
		TextColor3 = Colors.muted,
		Size = UDim2.new(1, 0, 0, 44),
		LayoutOrder = nextOrder(),
		Parent = panel.content,
	})

	for _, world in ipairs(Worlds.list) do
		local unlockedWorld = Worlds.isUnlocked(world.id, data.highestLevelCleared)

		-- Заголовок мира + кнопка перехода
		local header = Widgets.card(panel.content, 56, nextOrder())
		header.BackgroundColor3 = unlockedWorld and world.theme.accent:Lerp(Color3.new(0, 0, 0), 0.55) or Colors.disabled
		Widgets.label({
			Text = string.format("%s Мир %d: %s", unlockedWorld and "🌍" or "🔒", world.id, world.name),
			TextSize = 20,
			TextColor3 = unlockedWorld and world.theme.accent or Colors.muted,
			Size = UDim2.new(1, -150, 0, 24),
			Parent = header,
		})
		Widgets.label({
			Text = unlockedWorld and string.format("Награды x%s", tostring(world.rewards.coins))
				or string.format("Откроется после победы над боссом уровня %d", Worlds.lastLevel(world.id - 1)),
			TextSize = 14,
			TextColor3 = Colors.muted,
			Position = UDim2.fromOffset(0, 24),
			Size = UDim2.new(1, -150, 0, 18),
			Parent = header,
		})
		local isHere = world.id == currentWorld
		Widgets.button(isHere and "📍 Ты здесь" or (unlockedWorld and "Перейти" or "Закрыт"), (unlockedWorld and not isHere) and function()
			Remotes.get("TravelToWorld"):FireServer(world.id)
			Widgets.closePanel()
		end or nil, {
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, 0, 0.5, 0),
			Size = UDim2.fromOffset(140, 38),
			BackgroundColor3 = (unlockedWorld and not isHere) and Colors.button or Colors.disabled,
			AutoButtonColor = unlockedWorld and not isHere,
			Parent = header,
		})

		for _, index in ipairs(world.levels) do
			local level = Levels.list[index]
			local cleared = index <= data.highestLevelCleared
			local unlocked = index <= data.highestLevelCleared + 1
			local isFinal = level.boss and level.boss.worldBoss

			local card = Widgets.card(panel.content, 70, nextOrder())
			Widgets.label({
				Text = string.format("%s Уровень %d: %s%s", cleared and "✅" or (unlocked and "▶" or "🔒"), index, level.name, isFinal and "  👑" or ""),
				TextSize = 19,
				TextColor3 = unlocked and (isFinal and Colors.bad or Colors.text) or Colors.muted,
				Size = UDim2.new(1, -140, 0, 24),
				Parent = card,
			})
			local bossName = level.boss and level.boss.name or "Босс"
			Widgets.label({
				Text = string.format(
					"Волн: %d + %s  •  Бонус: 🪙 %d",
					#level.waves,
					bossName,
					math.floor(Economy.levelClearBonus(index) * world.rewards.coins)
				),
				TextSize = 14,
				TextColor3 = Colors.muted,
				Position = UDim2.fromOffset(0, 28),
				Size = UDim2.new(1, -140, 0, 20),
				Parent = card,
			})
			Widgets.button(unlocked and "Играть" or "Закрыт", unlocked and function()
				Remotes.get("StartLevel"):FireServer(index)
				Widgets.closePanel()
			end or nil, {
				AnchorPoint = Vector2.new(1, 0.5),
				Position = UDim2.new(1, 0, 0.5, 0),
				Size = UDim2.fromOffset(120, 40),
				BackgroundColor3 = unlocked and Colors.good or Colors.disabled,
				AutoButtonColor = unlocked,
				Parent = card,
			})
		end
	end
end

local function onLevelState(payload)
	if type(payload) ~= "table" then
		return
	end
	local state = payload.state
	local prefix = string.format("⚔ Уровень %d", payload.level or 0)

	if state == "started" then
		currentLevel = payload.level
		leaveButton.Visible = true
		HudController.setStatus("level", prefix .. " — приготовься!")
		HudController.showBanner(string.format("Уровень %d: %s", payload.level, payload.levelName or ""), 2.5)
	elseif state == "wave" then
		HudController.setStatus("level", string.format("%s  •  Волна %d/%d", prefix, payload.wave, payload.totalWaves))
		HudController.showBanner(string.format("Волна %d", payload.wave), 1.5)
	elseif state == "waveCleared" then
		HudController.setStatus("level", string.format("%s  •  Волна %d/%d пройдена!", prefix, payload.wave, payload.totalWaves))
	elseif state == "boss" then
		HudController.setStatus("level", prefix .. "  •  БОСС: " .. (payload.bossName or ""))
		HudController.showBanner(payload.isWorldBoss and ("👑 " .. (payload.bossName or "ГЛАВНЫЙ БОСС") .. "!") or "БОСС!", 2.5, Colors.bad)
	elseif state == "cleared" then
		HudController.setStatus("level", prefix .. " пройден! Возврат в лобби…")
		local text = string.format("Победа! +%d 🪙", payload.coins or 0)
		if payload.unlockedWorldName then
			text ..= "\n🌍 Открыт мир: " .. payload.unlockedWorldName .. "!"
		elseif payload.nextLevel and payload.firstClear then
			text ..= string.format("\nОткрыт уровень %d", payload.nextLevel)
		end
		HudController.showBanner(text, 4, Colors.good)
		leaveButton.Visible = false
	elseif state == "failed" then
		HudController.showBanner("Нокаут! Попробуй ещё раз", 3, Colors.bad)
	elseif state == "ended" then
		currentLevel = nil
		leaveButton.Visible = false
		HudController.setStatus("level", nil)
	end
end

function LevelSelectController.init()
	panel = Widgets.createPanel("levels", "Миры и уровни")
	HudController.addMenuButton("🗺 Миры", 2, function()
		Widgets.togglePanel("levels")
	end)

	leaveButton = HudController.addActionButton("Покинуть уровень", function()
		if currentLevel then
			Remotes.get("LeaveLevel"):FireServer()
		end
	end, Colors.disabled)

	State.onChange(render)
	Remotes.get("LevelState").OnClientEvent:Connect(onLevelState)
end

return LevelSelectController
