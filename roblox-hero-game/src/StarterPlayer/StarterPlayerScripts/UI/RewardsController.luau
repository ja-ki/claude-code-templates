-- Награды: сундуки за время онлайн, ежедневная серия, ежедневные квесты.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Remotes = require(Shared.Remotes)
local Rewards = require(Shared.Config.Rewards)
local Worlds = require(Shared.Config.Worlds)
local Widgets = require(script.Parent.Widgets)
local State = require(script.Parent.State)
local HudController = require(script.Parent.HudController)

local RewardsController = {}

local Colors = Widgets.Colors
local panel
local menuButton

local function onlineElapsed()
	local computed = State.computed()
	return workspace:GetServerTimeNow() - (computed.sessionStart or workspace:GetServerTimeNow())
end

local function threshold(index)
	local thresholds = State.computed().onlineThresholds
	return (thresholds and thresholds[index]) or Rewards.onlineThreshold(index)
end

-- Множитель наград по самому дальнему открытому миру (так же считает сервер)
local function worldMult()
	local world = Worlds.get(State.computed().maxWorld or 1) or Worlds.list[1]
	return world.rewards
end

local function rewardText(reward)
	local mult = worldMult()
	local text = string.format("🪙 %d", math.floor((reward.coins or 0) * mult.coins + 0.5))
	if reward.crystals and reward.crystals > 0 then
		text ..= string.format("  💎 %d", math.floor(reward.crystals * mult.crystals + 0.5))
	end
	return text
end

-- Есть ли что забрать (для значка «!» на кнопке меню)
local function hasClaimable()
	local data = State.data
	if not data then
		return false
	end
	local elapsed = onlineElapsed()
	for index in ipairs(Rewards.Online) do
		if not data.onlineRewardsClaimed[tostring(index)] and elapsed >= threshold(index) then
			return true
		end
	end
	if State.computed().dailyAvailable then
		return true
	end
	local quests = data.quests or {}
	local progress = quests.progress or {}
	local claimed = quests.claimed or {}
	for questId, cfg in pairs(Rewards.Quests) do
		if not claimed[questId] and (progress[questId] or 0) >= cfg.target then
			return true
		end
	end
	return false
end

-- Идёт ли обратный отсчёт хотя бы у одного сундука
local function hasPendingTimer()
	local data = State.data
	if not data then
		return false
	end
	local elapsed = onlineElapsed()
	for index in ipairs(Rewards.Online) do
		if not data.onlineRewardsClaimed[tostring(index)] and elapsed < threshold(index) + 1 then
			return true
		end
	end
	return false
end

local function row(order, title, subtitle, buttonText, enabled, onClick)
	local card = Widgets.card(panel.content, 54, order)
	Widgets.label({
		Text = title,
		TextSize = 17,
		Size = UDim2.new(1, -150, 0, 22),
		Parent = card,
	})
	Widgets.label({
		Text = subtitle,
		TextSize = 14,
		TextColor3 = Colors.muted,
		Position = UDim2.fromOffset(0, 22),
		Size = UDim2.new(1, -150, 0, 18),
		Parent = card,
	})
	Widgets.button(buttonText, enabled and onClick or nil, {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, 0, 0.5, 0),
		Size = UDim2.fromOffset(140, 36),
		BackgroundColor3 = enabled and Colors.good or Colors.disabled,
		AutoButtonColor = enabled,
		Parent = card,
	})
end

local function render()
	local data = State.data
	if not panel or not data then
		return
	end
	Widgets.clear(panel.content)
	local computed = State.computed()
	local order = 0
	local function nextOrder()
		order += 1
		return order
	end

	-- Онлайн-сундуки
	Widgets.sectionTitle(panel.content, "🎁 Сундуки за время в игре", nextOrder())
	local elapsed = onlineElapsed()
	for index, tier in ipairs(Rewards.Online) do
		local claimed = data.onlineRewardsClaimed[tostring(index)] == true
		local need = threshold(index)
		local ready = not claimed and elapsed >= need
		local buttonText
		if claimed then
			buttonText = "✅ Получено"
		elseif ready then
			buttonText = "Забрать"
		else
			buttonText = Widgets.formatTime(need - elapsed)
		end
		row(
			nextOrder(),
			string.format("Сундук за %d мин", tier.minutes),
			string.format(
				"🪙 %d–%d, шанс 💎 %d%%",
				math.floor(tier.coins[1] * worldMult().coins),
				math.floor(tier.coins[2] * worldMult().coins),
				math.floor(tier.crystalChance * 100)
			),
			buttonText,
			ready,
			function()
				Remotes.get("ClaimOnlineReward"):FireServer(index)
			end
		)
	end

	-- Ежедневная награда
	Widgets.sectionTitle(panel.content, "📅 Ежедневная награда", nextOrder())
	local nextStreak = computed.dailyNextStreak or 1
	local days = {}
	for day, reward in ipairs(Rewards.Daily) do
		local marker = ""
		if day == nextStreak then
			marker = computed.dailyAvailable and " ◀ сегодня" or " ✅"
		end
		table.insert(days, string.format("День %d: %s%s", day, rewardText(reward), marker))
	end
	Widgets.label({
		Text = table.concat(days, "\n"),
		TextSize = 15,
		TextYAlignment = Enum.TextYAlignment.Top,
		Size = UDim2.new(1, 0, 0, #days * 19 + 4),
		LayoutOrder = nextOrder(),
		Parent = panel.content,
	})
	row(
		nextOrder(),
		computed.dailyAvailable and string.format("Награда дня %d", nextStreak) or "Сегодня уже получено",
		"Пропустишь день — серия начнётся заново",
		computed.dailyAvailable and "Забрать" or "Завтра",
		computed.dailyAvailable == true,
		function()
			Remotes.get("ClaimDaily"):FireServer()
		end
	)

	-- Квесты
	Widgets.sectionTitle(panel.content, "📜 Ежедневные квесты", nextOrder())
	local quests = data.quests or {}
	local progress = quests.progress or {}
	local claimedQuests = quests.claimed or {}
	for _, questId in ipairs(Rewards.QUEST_ORDER) do
		local cfg = Rewards.Quests[questId]
		local current = progress[questId] or 0
		local done = current >= cfg.target
		local claimed = claimedQuests[questId] == true
		row(
			nextOrder(),
			string.format("%s (%d/%d)", cfg.name, current, cfg.target),
			"Награда: " .. rewardText(cfg.reward),
			claimed and "✅ Получено" or (done and "Забрать" or "В процессе"),
			done and not claimed,
			function()
				Remotes.get("ClaimQuest"):FireServer(questId)
			end
		)
	end
end

function RewardsController.init()
	panel = Widgets.createPanel("rewards", "Награды")
	menuButton = HudController.addMenuButton("🎁 Награды", 5, function()
		Widgets.togglePanel("rewards")
		render()
	end)
	State.onChange(render)

	-- Обновляем таймеры и значок раз в секунду
	task.spawn(function()
		while true do
			task.wait(1)
			if Widgets.isOpen("rewards") and hasPendingTimer() then
				render()
			end
			menuButton.Text = hasClaimable() and "🎁 Награды (!)" or "🎁 Награды"
		end
	end)
end

return RewardsController
