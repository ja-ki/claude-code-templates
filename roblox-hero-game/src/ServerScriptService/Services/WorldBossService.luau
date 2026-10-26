-- Мировой (часовой) босс.
-- Раз в INTERVAL секунд (или DEBUG_INTERVAL при DEBUG = true в Economy.WorldBoss)
-- на сервере появляется общий босс. За WARNING_SECONDS — уведомление всем.
-- Игроки присоединяются кнопкой «В бой», награда (монеты + кристаллы)
-- делится по вкладу — доле нанесённого урона.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Enemies = require(Shared.Config.Enemies)
local Economy = require(Shared.Config.Economy)
local Worlds = require(Shared.Config.Worlds)
local Net = require(script.Parent.Parent.Util.Net)
local PlayerState = require(script.Parent.Parent.Util.PlayerState)
local MapBuilder = require(script.Parent.Parent.Util.MapBuilder)
local DataService = require(script.Parent.DataService)

local WorldBossService = {}

local S
local Config = Economy.WorldBoss
local BossCfg = Enemies.WorldBoss

local state = {
	phase = "waiting", -- waiting | active
	nextSpawnAt = 0,
	warned = false,
	boss = nil,
	spawnedAt = 0,
	contributions = {}, -- [userId] = урон
	lastBroadcastHp = -1,
}

local function now()
	return workspace:GetServerTimeNow()
end

local function interval()
	return Config.DEBUG and Config.DEBUG_INTERVAL or Config.INTERVAL
end

local function participants()
	local list = {}
	for _, player in ipairs(Players:GetPlayers()) do
		if PlayerState.get(player) == "WorldBoss" then
			table.insert(list, player)
		end
	end
	return list
end

local context = { id = "worldboss", getPlayers = participants }

local function publicState()
	local payload = { state = state.phase, nextSpawnAt = state.nextSpawnAt, name = BossCfg.name }
	if state.phase == "active" and state.boss and not state.boss.dead then
		payload.hp = math.floor(state.boss.hp)
		payload.maxHp = math.floor(state.boss.maxHp)
		payload.endsAt = state.spawnedAt + Config.DURATION
	end
	return payload
end

local function broadcast()
	Net.fireAll("WorldBossState", publicState())
end

local function returnParticipantsToLobby()
	for _, player in ipairs(participants()) do
		PlayerState.set(player, "Lobby")
		if PlayerState.getCharacter(player) then
			S.CombatService.clearStatus(player)
			MapBuilder.teleportToLobby(player)
			S.HeroService.healFull(player)
		end
	end
end

local function finishCycle(result)
	state.boss = nil
	state.phase = "waiting"
	state.nextSpawnAt = now() + interval()
	state.warned = false
	state.contributions = {}
	Net.fireAll("WorldBossState", { state = "ended", result = result, nextSpawnAt = state.nextSpawnAt, name = BossCfg.name })
	task.delay(Config.RETURN_DELAY, returnParticipantsToLobby)
end

local function onBossDefeated()
	local total = 0
	for _, damage in pairs(state.contributions) do
		total += damage
	end

	for userId, damage in pairs(state.contributions) do
		local player = Players:GetPlayerByUserId(userId)
		local share = total > 0 and damage / total or 0
		if player and DataService.get(player) then
			if share >= Config.MIN_SHARE then
				-- Чем дальше мир игрока, тем больше награда (яйца там дороже)
				local worldRewards = Worlds.get(S.HeroService.getMaxWorld(player)).rewards
				local coins = S.CurrencyService.addCoins(player, Config.COINS_POOL * share * worldRewards.coins, { boosted = true })
				local crystals = S.CurrencyService.addCrystals(
					player,
					math.max(Config.MIN_CRYSTALS, Config.CRYSTALS_POOL * share) * worldRewards.crystals,
					{ boosted = true }
				)
				local data = DataService.get(player)
				data.stats.bossKills += 1
				DataService.update(player)
				Net.notify(
					player,
					string.format("%s повержен! Твой вклад %d%%: +%d монет, +%d кристаллов", BossCfg.name, math.floor(share * 100 + 0.5), coins, crystals),
					"success"
				)
			else
				Net.notify(player, "Слишком маленький вклад для награды — бей босса активнее!", "warning")
			end
		end
	end

	Net.notifyAll(BossCfg.name .. " повержен! Следующий — через " .. math.floor(interval() / 60) .. " мин.", "success")
	finishCycle("defeated")
end

local function spawnBoss()
	local arena = MapBuilder.getWorldBossArena()
	local playerCount = #Players:GetPlayers()
	local hp = BossCfg.baseHP * (1 + BossCfg.hpPerExtraPlayer * math.max(0, playerCount - 1))
	local timers = { nextSlam = now() + 4, nextMeteor = now() + BossCfg.meteor.firstDelay }

	local function brain(enemy, dt, t)
		if enemy.busy then
			return
		end
		-- Метеоры по всем участникам
		if t >= timers.nextMeteor then
			timers.nextMeteor = t + BossCfg.meteor.cooldown
			local positions = S.BossService.groundUnderPlayers(enemy, BossCfg.meteor.maxTargets)
			if #positions > 0 then
				S.BossService.meteor(enemy, positions, BossCfg.meteor.radius, BossCfg.meteor.telegraph, enemy.damage * BossCfg.meteor.damageMult)
			end
			return
		end
		local player, root = S.EnemyService.findTarget(enemy)
		if not player then
			return
		end
		local distance = (Vector3.new(root.Position.X, 0, root.Position.Z) - Vector3.new(enemy.root.Position.X, 0, enemy.root.Position.Z)).Magnitude - enemy.hitRadius
		if t >= timers.nextSlam and distance <= BossCfg.slam.radius * 0.8 then
			timers.nextSlam = t + BossCfg.slam.cooldown
			S.BossService.slam(enemy, BossCfg.slam.radius, BossCfg.slam.telegraph, enemy.damage * BossCfg.slam.damageMult)
		else
			S.EnemyService.chaseAndAttack(enemy, player, root, dt, t)
		end
	end

	state.contributions = {}
	state.boss = S.EnemyService.spawnEnemy({
		name = BossCfg.name,
		hp = hp,
		damage = BossCfg.damage,
		speed = BossCfg.speed,
		scale = BossCfg.scale,
		color = BossCfg.color,
		attackRange = BossCfg.attackRange,
		attackCooldown = BossCfg.attackCooldown,
		aggroRange = BossCfg.aggroRange,
		position = arena.center,
		context = context,
		isBoss = true,
		brain = brain,
		onDamaged = function(_, amount, attacker)
			if attacker and attacker:IsA("Player") then
				state.contributions[attacker.UserId] = (state.contributions[attacker.UserId] or 0) + amount
			end
		end,
		onDeath = function()
			onBossDefeated()
		end,
	})
	state.boss.model:SetAttribute("WorldBoss", true)
	state.phase = "active"
	state.spawnedAt = now()
	state.lastBroadcastHp = -1
	broadcast()
	Net.notifyAll(BossCfg.name .. " появился! Жми «В бой», чтобы присоединиться!", "warning")
end

local function tick()
	local t = now()
	if state.phase == "waiting" then
		local remaining = state.nextSpawnAt - t
		if not state.warned and remaining <= Config.WARNING_SECONDS then
			state.warned = true
			broadcast()
			Net.notifyAll(string.format("%s появится через %d мин!", BossCfg.name, math.max(1, math.ceil(remaining / 60))), "warning")
		end
		if remaining <= 0 then
			spawnBoss()
		end
	elseif state.phase == "active" then
		local boss = state.boss
		if not boss or boss.dead then
			return -- награды раздаёт onDeath
		end
		if t > state.spawnedAt + Config.DURATION then
			S.EnemyService.despawn(boss)
			Net.notifyAll(BossCfg.name .. " улетел! В следующий раз бейте быстрее.", "warning")
			finishCycle("escaped")
			return
		end
		local hp = math.floor(boss.hp)
		if hp ~= state.lastBroadcastHp then
			state.lastBroadcastHp = hp
			broadcast()
		end
	end
end

function WorldBossService.init(services)
	S = services
	DataService.Loaded:Connect(function(player)
		Net.fire("WorldBossState", player, publicState())
	end)
end

function WorldBossService.start()
	state.nextSpawnAt = now() + interval()

	Net.on("JoinWorldBoss", function(player)
		WorldBossService.join(player)
	end)

	Net.on("LeaveWorldBoss", function(player)
		WorldBossService.leave(player)
	end)

	task.spawn(function()
		while true do
			task.wait(1)
			local ok, err = pcall(tick)
			if not ok then
				warn("[WorldBossService] " .. tostring(err))
			end
		end
	end)
end

function WorldBossService.join(player)
	if state.phase ~= "active" then
		Net.notify(player, "Мировой босс ещё не появился", "error")
		return
	end
	if not PlayerState.isFree(player) then
		Net.notify(player, "Сначала вернись в лобби", "error")
		return
	end
	local arena = MapBuilder.getWorldBossArena()
	PlayerState.set(player, "WorldBoss")
	S.HeroService.healFull(player)
	local side = math.random(0, 1) == 0 and -1 or 1
	MapBuilder.teleport(player, MapBuilder.edgePoint(arena, side, 15) + Vector3.new(math.random(-20, 20), 0, 0), arena.center)
end

function WorldBossService.leave(player)
	if PlayerState.get(player) == "WorldBoss" then
		PlayerState.set(player, "Lobby")
		if PlayerState.getCharacter(player) then
			S.CombatService.clearStatus(player)
			MapBuilder.teleportToLobby(player)
			S.HeroService.healFull(player)
		end
	end
end

return WorldBossService
