-- Экран выбора уровней (с блокировкой непройденных) и статус текущего уровня.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Remotes = require(Shared.Remotes)
local Levels = require(Shared.Config.Levels)
local Economy = require(Shared.Config.Economy)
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

	Widgets.label({
		Text = "Пройди волны врагов и победи босса. Следующий уровень откроется после победы.",
		TextSize = 15,
		TextColor3 = Colors.muted,
		Size = UDim2.new(1, 0, 0, 40),
		LayoutOrder = 0,
		Parent = panel.content,
	})

	for index, level in ipairs(Levels.list) do
		local cleared = index <= data.highestLevelCleared
		local unlocked = index <= data.highestLevelCleared + 1

		local card = Widgets.card(panel.content, 70, index)
		Widgets.label({
			Text = string.format("%s Уровень %d: %s", cleared and "✅" or (unlocked and "▶" or "🔒"), index, level.name),
			TextSize = 19,
			TextColor3 = unlocked and Colors.text or Colors.muted,
			Size = UDim2.new(1, -140, 0, 24),
			Parent = card,
		})
		Widgets.label({
			Text = string.format("Волн: %d + босс  •  Бонус: 🪙 %d", #level.waves, math.floor(Economy.levelClearBonus(index))),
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
		HudController.showBanner("БОСС!", 2, Colors.bad)
	elseif state == "cleared" then
		HudController.setStatus("level", prefix .. " пройден! Возврат в лобби…")
		local text = string.format("Победа! +%d 🪙", payload.coins or 0)
		if payload.nextLevel and payload.firstClear then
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
	panel = Widgets.createPanel("levels", "Уровни")
	HudController.addMenuButton("⚔ Уровни", 2, function()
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
