-- Дружеские дуэли 1 на 1.
-- Приглашение (по UserId из списка или по нику) -> принять/отклонить ->
-- отдельная арена -> отсчёт 3 сек -> бой до нокаута -> награда -> лобби.
-- В дуэли петы и геймпассы НЕ влияют ни на урон, ни на HP, ни на награду.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Economy = require(Shared.Config.Economy)
local Net = require(script.Parent.Parent.Util.Net)
local Validate = require(script.Parent.Parent.Util.Validate)
local PlayerState = require(script.Parent.Parent.Util.PlayerState)
local MapBuilder = require(script.Parent.Parent.Util.MapBuilder)
local DataService = require(script.Parent.DataService)

local DuelService = {}

local S
local Duel = Economy.Duel

local invites = {} -- [targetPlayer] = { [inviterPlayer] = expiresAt }
local duelByPlayer = {} -- [player] = duel

local function now()
	return os.clock()
end

local function findPlayer(query)
	if type(query) == "number" then
		if not Validate.integer(query) then
			return nil
		end
		return Players:GetPlayerByUserId(query)
	end
	if not Validate.string(query, 40) then
		return nil
	end
	local lowered = string.lower((string.gsub(query, "^%s*(.-)%s*$", "%1")))
	if lowered == "" then
		return nil
	end
	for _, player in ipairs(Players:GetPlayers()) do
		if string.lower(player.Name) == lowered or string.lower(player.DisplayName) == lowered then
			return player
		end
	end
	-- Частичное совпадение по началу ника
	for _, player in ipairs(Players:GetPlayers()) do
		if string.sub(string.lower(player.Name), 1, #lowered) == lowered then
			return player
		end
	end
	return nil
end

local function otherOf(duel, player)
	return duel.a == player and duel.b or duel.a
end

local function hpFraction(player)
	local _, _, humanoid = PlayerState.getCharacter(player)
	if not humanoid then
		return 0
	end
	return humanoid.Health / humanoid.MaxHealth
end

local function fireBoth(duel, payload)
	for _, player in ipairs({ duel.a, duel.b }) do
		local copy = table.clone(payload)
		copy.opponent = otherOf(duel, player).DisplayName
		Net.fire("DuelState", player, copy)
	end
end

local function finish(duel, winner, reason)
	if duel.ended then
		return
	end
	duel.ended = true
	duel.state = "ended"
	for _, connection in ipairs(duel.connections) do
		connection:Disconnect()
	end

	local loser = winner and otherOf(duel, winner) or nil
	local winCoins = 0

	for _, player in ipairs({ duel.a, duel.b }) do
		if player.Parent then
			local data = DataService.get(player)
			if data then
				if player == winner then
					data.stats.duelWins += 1
				elseif player == loser then
					data.stats.duelLosses += 1
				end
				DataService.update(player)
			end
			S.RewardService.addQuestProgress(player, "duel", 1)
		end
	end

	-- Награда без бустов: PvP не зависит от доната
	if winner and winner.Parent then
		winCoins = S.CurrencyService.addCoins(winner, Duel.WIN_COINS)
	end
	if loser and loser.Parent and Duel.LOSS_COINS > 0 then
		S.CurrencyService.addCoins(loser, Duel.LOSS_COINS)
	end

	for _, player in ipairs({ duel.a, duel.b }) do
		if player.Parent then
			local result = "draw"
			if winner then
				result = player == winner and "win" or "lose"
			end
			Net.fire("DuelState", player, {
				state = "ended",
				result = result,
				reason = reason,
				coins = player == winner and winCoins or 0,
				opponent = otherOf(duel, player).DisplayName,
			})
		end
	end

	task.delay(Duel.RETURN_DELAY, function()
		for _, player in ipairs({ duel.a, duel.b }) do
			if duelByPlayer[player] == duel then
				duelByPlayer[player] = nil
			end
			if player.Parent then
				S.CombatService.clearStatus(player)
				if PlayerState.get(player) == "Duel" then
					PlayerState.set(player, "Lobby")
				end
				if PlayerState.getCharacter(player) then
					MapBuilder.teleportToLobby(player)
					S.HeroService.applyStats(player) -- возвращаем прокачку
					S.HeroService.healFull(player)
				end
			end
		end
		MapBuilder.releaseDuelArena(duel.arena)
	end)
end

local function startDuel(a, b)
	local arena = MapBuilder.acquireDuelArena()
	if not arena then
		Net.notify(a, "Все арены дуэлей заняты, попробуйте позже", "error")
		Net.notify(b, "Все арены дуэлей заняты, попробуйте позже", "error")
		return
	end

	local duel = { a = a, b = b, arena = arena, state = "countdown", ended = false, connections = {} }
	duelByPlayer[a] = duel
	duelByPlayer[b] = duel
	invites[a] = nil
	invites[b] = nil

	for _, player in ipairs({ a, b }) do
		PlayerState.set(player, "Duel")
		S.HeroService.applyStats(player) -- в дуэли без прокачки
		S.HeroService.healFull(player)
	end
	MapBuilder.teleport(a, MapBuilder.edgePoint(arena, -1, 8), arena.center)
	MapBuilder.teleport(b, MapBuilder.edgePoint(arena, 1, 8), arena.center)

	-- Заморозка на время отсчёта
	S.CombatService.stunPlayer(a, Duel.COUNTDOWN + 0.5)
	S.CombatService.stunPlayer(b, Duel.COUNTDOWN + 0.5)

	for _, player in ipairs({ a, b }) do
		local _, _, humanoid = PlayerState.getCharacter(player)
		local function onKnockout()
			finish(duel, otherOf(duel, player), "knockout")
		end
		if humanoid then
			table.insert(duel.connections, humanoid.Died:Connect(onKnockout))
		end
		table.insert(duel.connections, player.CharacterRemoving:Connect(onKnockout))
	end

	task.spawn(function()
		for n = Duel.COUNTDOWN, 1, -1 do
			if duel.ended then
				return
			end
			fireBoth(duel, { state = "countdown", n = n })
			task.wait(1)
		end
		if duel.ended then
			return
		end
		duel.state = "fight"
		S.CombatService.clearStatus(a)
		S.CombatService.clearStatus(b)
		fireBoth(duel, { state = "fight", maxDuration = Duel.MAX_DURATION })

		task.wait(Duel.MAX_DURATION)
		if not duel.ended then
			-- Время вышло: побеждает тот, у кого больше HP в процентах
			local ha, hb = hpFraction(a), hpFraction(b)
			if math.abs(ha - hb) < 0.001 then
				finish(duel, nil, "timeout")
			elseif ha > hb then
				finish(duel, a, "timeout")
			else
				finish(duel, b, "timeout")
			end
		end
	end)
end

-- ===== Публичное API для CombatService =====

function DuelService.canDamage(attacker, victim)
	local duel = duelByPlayer[attacker]
	return duel ~= nil and attacker ~= victim and duelByPlayer[victim] == duel and duel.state == "fight"
end

function DuelService.getActiveOpponent(player)
	local duel = duelByPlayer[player]
	if duel and duel.state == "fight" then
		return otherOf(duel, player)
	end
	return nil
end

function DuelService.isInDuel(player)
	return duelByPlayer[player] ~= nil
end

function DuelService.init(services)
	S = services
end

function DuelService.start()
	Net.on("DuelInvite", function(inviter, query)
		local target = findPlayer(query)
		if not target then
			Net.notify(inviter, "Игрок не найден", "error")
			return
		end
		if target == inviter then
			Net.notify(inviter, "Нельзя вызвать самого себя :)", "error")
			return
		end
		if not PlayerState.isFree(inviter) then
			Net.notify(inviter, "Вызов можно отправить только из лобби", "error")
			return
		end
		if not PlayerState.isFree(target) then
			Net.notify(inviter, target.DisplayName .. " сейчас занят", "error")
			return
		end

		local list = invites[target]
		if not list then
			list = {}
			invites[target] = list
		end
		if list[inviter] and list[inviter] > now() then
			Net.notify(inviter, "Приглашение уже отправлено")
			return
		end
		list[inviter] = now() + Duel.INVITE_TIMEOUT

		Net.fire("DuelInviteReceived", target, inviter.UserId, inviter.DisplayName, Duel.INVITE_TIMEOUT)
		Net.notify(inviter, "Вызов отправлен: " .. target.DisplayName, "success")
	end)

	Net.on("DuelRespond", function(player, inviterUserId, accept)
		if not Validate.integer(inviterUserId) or not Validate.boolean(accept) then
			return
		end
		local inviter = Players:GetPlayerByUserId(inviterUserId)
		local list = invites[player]
		if not inviter or not list or not list[inviter] then
			return
		end
		local expiresAt = list[inviter]
		list[inviter] = nil
		if expiresAt < now() then
			Net.notify(player, "Приглашение устарело", "warning")
			return
		end

		if not accept then
			Net.notify(inviter, player.DisplayName .. " отклонил вызов")
			return
		end
		if not PlayerState.isFree(player) or not PlayerState.isFree(inviter) then
			Net.notify(player, "Дуэль сейчас невозможна", "error")
			Net.notify(inviter, "Дуэль сейчас невозможна", "error")
			return
		end
		startDuel(inviter, player)
	end)

	Players.PlayerRemoving:Connect(function(player)
		local duel = duelByPlayer[player]
		if duel and not duel.ended then
			finish(duel, otherOf(duel, player), "left")
		end
		duelByPlayer[player] = nil
		invites[player] = nil
		for _, list in pairs(invites) do
			list[player] = nil
		end
	end)
end

return DuelService
