-- Дуэли: список игроков сервера / поиск по нику, окно входящего вызова,
-- отсчёт и результат боя.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Remotes = require(Shared.Remotes)
local Economy = require(Shared.Config.Economy)
local Widgets = require(script.Parent.Widgets)
local State = require(script.Parent.State)
local HudController = require(script.Parent.HudController)

local DuelController = {}

local player = Players.LocalPlayer
local Colors = Widgets.Colors
local panel
local inviteFrame, inviteLabel
local pendingInvite = nil -- { userId, name, expiresAt }

local function render()
	if not panel then
		return
	end
	Widgets.clear(panel.content)

	local stats = State.data and State.data.stats
	Widgets.label({
		Text = string.format(
			"Дружеская дуэль 1 на 1. Победа: +%d 🪙. Петы и донат в дуэли не работают.%s",
			Economy.Duel.WIN_COINS,
			stats and string.format("\nПобед: %d  •  Поражений: %d", stats.duelWins, stats.duelLosses) or ""
		),
		TextSize = 15,
		TextColor3 = Colors.muted,
		Size = UDim2.new(1, 0, 0, 44),
		LayoutOrder = 0,
		Parent = panel.content,
	})

	-- Поиск по нику
	local searchRow = Widgets.card(panel.content, 52, 1)
	local box = Widgets.new("TextBox", {
		PlaceholderText = "Ник друга…",
		Text = "",
		ClearTextOnFocus = false,
		Font = Widgets.FONT,
		TextSize = 18,
		TextColor3 = Colors.text,
		PlaceholderColor3 = Colors.muted,
		BackgroundColor3 = Colors.background,
		Size = UDim2.new(1, -140, 1, 0),
		Parent = searchRow,
	})
	Widgets.corner(box, 8)
	Widgets.button("Вызвать", function()
		if box.Text ~= "" then
			Remotes.get("DuelInvite"):FireServer(box.Text)
		end
	end, {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, 0, 0, 0),
		Size = UDim2.new(0, 130, 1, 0),
		Parent = searchRow,
	})

	Widgets.sectionTitle(panel.content, "Игроки на сервере", 2)
	local order = 3
	local any = false
	for _, other in ipairs(Players:GetPlayers()) do
		if other ~= player then
			any = true
			local busy = (other:GetAttribute("Activity") or "Lobby") ~= "Lobby"
			local card = Widgets.card(panel.content, 48, order)
			order += 1
			Widgets.label({
				Text = string.format("%s (@%s)%s", other.DisplayName, other.Name, busy and "  • занят" or ""),
				TextSize = 17,
				Size = UDim2.new(1, -140, 1, 0),
				Parent = card,
			})
			Widgets.button(busy and "Занят" or "⚔ Вызвать", not busy and function()
				Remotes.get("DuelInvite"):FireServer(other.UserId)
			end or nil, {
				AnchorPoint = Vector2.new(1, 0.5),
				Position = UDim2.new(1, 0, 0.5, 0),
				Size = UDim2.fromOffset(130, 34),
				BackgroundColor3 = busy and Colors.disabled or Colors.bad,
				Parent = card,
			})
		end
	end
	if not any then
		Widgets.label({
			Text = "На сервере больше никого. Позови друга!",
			TextSize = 15,
			TextColor3 = Colors.muted,
			LayoutOrder = order,
			Parent = panel.content,
		})
	end
end

local function hideInvite()
	pendingInvite = nil
	inviteFrame.Visible = false
end

local function respond(accept)
	if pendingInvite then
		Remotes.get("DuelRespond"):FireServer(pendingInvite.userId, accept)
	end
	hideInvite()
end

local function buildInviteFrame()
	inviteFrame = Widgets.new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 140),
		Size = UDim2.fromOffset(380, 110),
		BackgroundColor3 = Colors.panel,
		Visible = false,
		ZIndex = 8,
		Parent = Widgets.getScreenGui(),
	})
	Widgets.corner(inviteFrame, 12)
	Widgets.padding(inviteFrame, 10)
	inviteLabel = Widgets.label({
		Text = "",
		TextSize = 19,
		TextXAlignment = Enum.TextXAlignment.Center,
		Size = UDim2.new(1, 0, 0, 44),
		ZIndex = 9,
		Parent = inviteFrame,
	})
	Widgets.button("✅ Принять", function()
		respond(true)
	end, {
		Position = UDim2.new(0, 0, 1, -40),
		Size = UDim2.new(0.48, 0, 0, 40),
		BackgroundColor3 = Colors.good,
		ZIndex = 9,
		Parent = inviteFrame,
	})
	Widgets.button("❌ Отклонить", function()
		respond(false)
	end, {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, 0, 1, -40),
		Size = UDim2.new(0.48, 0, 0, 40),
		BackgroundColor3 = Colors.bad,
		ZIndex = 9,
		Parent = inviteFrame,
	})
end

local function onInvite(userId, name, timeout)
	if type(userId) ~= "number" or type(name) ~= "string" then
		return
	end
	local expiresAt = os.clock() + (timeout or Economy.Duel.INVITE_TIMEOUT)
	pendingInvite = { userId = userId, name = name, expiresAt = expiresAt }
	inviteLabel.Text = string.format("⚔ %s вызывает тебя на дуэль!", name)
	inviteFrame.Visible = true
	task.delay(timeout or Economy.Duel.INVITE_TIMEOUT, function()
		if pendingInvite and pendingInvite.expiresAt == expiresAt then
			hideInvite()
		end
	end)
end

local function onDuelState(payload)
	if type(payload) ~= "table" then
		return
	end
	local opponent = payload.opponent or "соперник"
	if payload.state == "countdown" then
		Widgets.closePanel()
		HudController.setStatus("duel", "🥊 Дуэль с " .. opponent)
		HudController.showBanner(tostring(payload.n), 0.9)
	elseif payload.state == "fight" then
		HudController.showBanner("БОЙ!", 1.2, Colors.bad)
	elseif payload.state == "ended" then
		if payload.result == "win" then
			HudController.showBanner(string.format("🏆 Победа! +%d 🪙", payload.coins or 0), 3, Colors.good)
		elseif payload.result == "lose" then
			HudController.showBanner("Поражение. Реванш?", 3, Colors.bad)
		else
			HudController.showBanner("Ничья!", 3, Colors.warning)
		end
		task.delay(Economy.Duel.RETURN_DELAY, function()
			HudController.setStatus("duel", nil)
		end)
	end
end

function DuelController.init()
	panel = Widgets.createPanel("duel", "Дуэль")
	HudController.addMenuButton("🥊 Дуэль", 4, function()
		Widgets.togglePanel("duel")
		render()
	end)
	buildInviteFrame()

	Players.PlayerAdded:Connect(function()
		if Widgets.isOpen("duel") then
			render()
		end
	end)
	Players.PlayerRemoving:Connect(function(other)
		if pendingInvite and pendingInvite.userId == other.UserId then
			hideInvite()
		end
		task.defer(function()
			if Widgets.isOpen("duel") then
				render()
			end
		end)
	end)

	Remotes.get("DuelInviteReceived").OnClientEvent:Connect(onInvite)
	Remotes.get("DuelState").OnClientEvent:Connect(onDuelState)
end

return DuelController
