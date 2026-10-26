-- Уровни PvE: сессия на одного игрока в своей арене.
-- Волны врагов -> сюжетный босс -> бонус за прохождение -> возврат в лобби.
-- Следующий уровень открывается только после прохождения предыдущего.
-- Клиенту уходят события LevelState: started / wave / waveCleared / boss /
-- cleared / failed / ended.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Levels = require(Shared.Config.Levels)
local Enemies = require(Shared.Config.Enemies)
local Economy = require(Shared.Config.Economy)
local Worlds = require(Shared.Config.Worlds)
local Net = require(script.Parent.Parent.Util.Net)
local Validate = require(script.Parent.Parent.Util.Validate)
local PlayerState = require(script.Parent.Parent.Util.PlayerState)
local MapBuilder = require(script.Parent.Parent.Util.MapBuilder)
local DataService = require(script.Parent.DataService)

local LevelService = {}

local S
local sessions = {} -- [player] = session

local function sendState(session, payload)
	payload.level = session.level
	Net.fire("LevelState", session.player, payload)
end

local function endSession(session, reason)
	if session.ended then
		return
	end
	session.ended = true
	for _, connection in ipairs(session.connections) do
		connection:Disconnect()
	end
	S.EnemyService.despawnContext(session.context)
	MapBuilder.releaseLevelArena(session.arena)
	sessions[session.player] = nil

	local player = session.player
	if player.Parent then
		if PlayerState.get(player) == "Level" then
			PlayerState.set(player, "Lobby")
		end
		if PlayerState.getCharacter(player) then
			S.CombatService.clearStatus(player)
			MapBuilder.teleportToLobby(player)
			S.HeroService.healFull(player)
		end
		sendState(session, { state = "ended", reason = reason })
	end
end

local function pickSpawnPoint(session)
	local _, root = PlayerState.getCharacter(session.player)
	local point = MapBuilder.randomPoint(session.arena, 8)
	for _ = 1, 6 do
		if not root or (Vector3.new(point.X, 0, point.Z) - Vector3.new(root.Position.X, 0, root.Position.Z)).Magnitude >= Levels.MIN_SPAWN_DISTANCE then
			break
		end
		point = MapBuilder.randomPoint(session.arena, 8)
	end
	return point
end

-- Множители мира, в котором находится уровень
local function worldOf(level)
	return Worlds.get(Levels.list[level].world or Worlds.worldOfLevel(level)) or Worlds.list[1]
end

local function killCoins(level)
	return Economy.coinsPerKill(level) * worldOf(level).rewards.coins
end

local function spawnWaveEnemy(session)
	local levelCfg = Levels.list[session.level]
	local difficulty = worldOf(session.level).difficulty
	session.alive += 1
	S.EnemyService.spawnEnemy({
		name = Enemies.Basic.name,
		hp = Enemies.hp(session.level) * difficulty.enemyHp,
		damage = Enemies.damage(session.level) * difficulty.enemyDamage,
		speed = Enemies.Basic.speed,
		scale = levelCfg.enemyScale,
		color = levelCfg.enemyColor,
		attackRange = Enemies.Basic.attackRange,
		attackCooldown = Enemies.Basic.attackCooldown,
		aggroRange = Enemies.Basic.aggroRange,
		position = pickSpawnPoint(session),
		context = session.context,
		onDeath = function(_, killer)
			session.alive -= 1
			if not session.ended and killer == session.player then
				S.CurrencyService.addCoins(session.player, killCoins(session.level), { boosted = true })
			end
		end,
	})
end

local function completeLevel(session)
	local player = session.player
	local data = DataService.get(player)
	if not data then
		endSession(session, "left")
		return
	end

	local world = worldOf(session.level)
	local reward = Economy.levelClearBonus(session.level) * world.rewards.coins + killCoins(session.level) * Economy.BOSS_KILL_COINS_MULT
	local coins = S.CurrencyService.addCoins(player, reward, { boosted = true })
	local firstClear = session.level > data.highestLevelCleared
	local unlockedWorld = nil
	if firstClear then
		local maxWorldBefore = Worlds.maxUnlocked(data.highestLevelCleared)
		data.highestLevelCleared = session.level
		local maxWorldAfter = Worlds.maxUnlocked(data.highestLevelCleared)
		if maxWorldAfter > maxWorldBefore then
			unlockedWorld = Worlds.get(maxWorldAfter)
		end
	end
	data.stats.bossKills += 1
	DataService.update(player)
	S.RewardService.addQuestProgress(player, "clear", 1)
	S.EnemyService.despawnContext(session.context) -- убираем оставшихся помощников босса

	sendState(session, {
		state = "cleared",
		coins = coins,
		firstClear = firstClear,
		nextLevel = Levels.list[session.level + 1] and session.level + 1 or nil,
		returnIn = Levels.RETURN_DELAY,
		unlockedWorldId = unlockedWorld and unlockedWorld.id or nil,
		unlockedWorldName = unlockedWorld and unlockedWorld.name or nil,
	})
	Net.notify(player, string.format("Уровень %d пройден! +%d монет", session.level, coins), "success")
	if unlockedWorld then
		Net.notify(player, string.format("Открыт новый мир: %s! Иди к большим воротам в хабе.", unlockedWorld.name), "success")
	end

	task.wait(Levels.RETURN_DELAY)
	endSession(session, "cleared")
end

local function runSession(session)
	local levelCfg = Levels.list[session.level]
	local totalWaves = #levelCfg.waves
	task.wait(Levels.START_DELAY)

	for waveIndex, count in ipairs(levelCfg.waves) do
		if session.ended then
			return
		end
		sendState(session, { state = "wave", wave = waveIndex, totalWaves = totalWaves })
		for _ = 1, count do
			if session.ended then
				return
			end
			spawnWaveEnemy(session)
			task.wait(Levels.SPAWN_STAGGER)
		end
		while not session.ended and session.alive > 0 do
			task.wait(0.25)
		end
		if session.ended then
			return
		end
		S.HeroService.heal(session.player, Levels.HEAL_BETWEEN_WAVES)
		sendState(session, { state = "waveCleared", wave = waveIndex, totalWaves = totalWaves })
		task.wait(Levels.TIME_BETWEEN_WAVES)
	end

	if session.ended then
		return
	end
	local bossCfg = levelCfg.boss or {}
	local difficulty = worldOf(session.level).difficulty
	local bossName = bossCfg.name or Enemies.StoryBoss.name
	sendState(session, { state = "boss", bossName = bossName, isWorldBoss = bossCfg.worldBoss == true })
	session.boss = S.BossService.spawnStoryBoss({
		level = session.level,
		position = MapBuilder.edgePoint(session.arena, 1, 20),
		context = session.context,
		color = bossCfg.color or levelCfg.bossColor,
		name = bossName,
		scale = bossCfg.scale,
		-- Сила босса растёт и с уровнем (формула), и с миром (difficulty)
		hpMult = (bossCfg.hpMult or 1) * difficulty.bossHp,
		damageMult = (bossCfg.damageMult or 1) * difficulty.bossDamage,
		onDeath = function()
			session.bossDefeated = true
		end,
		spawnMinion = function()
			if not session.ended then
				spawnWaveEnemy(session)
			end
		end,
	})

	while not session.ended and not session.bossDefeated do
		task.wait(0.25)
	end
	if session.ended then
		return
	end
	completeLevel(session)
end

local function startLevel(player, level)
	if not Validate.integer(level, 1, #Levels.list) then
		return
	end
	local data = DataService.get(player)
	if level > data.highestLevelCleared + 1 then
		Net.notify(player, "Сначала пройди предыдущий уровень", "error")
		return
	end
	if sessions[player] then
		return
	end
	if not PlayerState.isFree(player) then
		Net.notify(player, "Сейчас нельзя начать уровень", "error")
		return
	end

	local arena = MapBuilder.acquireLevelArena()
	if not arena then
		Net.notify(player, "Все арены заняты, попробуй через минуту", "error")
		return
	end
	S.WorldService.themeArena(arena, worldOf(level).id)

	local session = {
		player = player,
		level = level,
		arena = arena,
		alive = 0,
		ended = false,
		bossDefeated = false,
		connections = {},
	}
	session.context = {
		id = "level_" .. player.UserId,
		getPlayers = function()
			if session.ended then
				return {}
			end
			return { player }
		end,
	}
	sessions[player] = session

	PlayerState.set(player, "Level")
	S.HeroService.healFull(player)
	MapBuilder.teleport(player, MapBuilder.edgePoint(arena, -1, 12), arena.center)

	local _, _, humanoid = PlayerState.getCharacter(player)
	if not humanoid then
		-- Персонаж пропал во время телепорта
		endSession(session, "knockout")
		return
	end
	local function onKnockout()
		if not session.ended then
			sendState(session, { state = "failed" })
			endSession(session, "knockout")
		end
	end
	table.insert(session.connections, humanoid.Died:Connect(onKnockout))
	table.insert(session.connections, player.CharacterRemoving:Connect(onKnockout))

	sendState(session, { state = "started", totalWaves = #Levels.list[level].waves, levelName = Levels.list[level].name })
	task.spawn(function()
		local ok, err = pcall(runSession, session)
		if not ok then
			warn("[LevelService] Ошибка в сессии уровня: " .. tostring(err))
			endSession(session, "error")
		end
	end)
end

-- Нужна порталам уровней в хабах (WorldService)
LevelService.startLevel = startLevel

function LevelService.getSession(player)
	return sessions[player]
end

function LevelService.init(services)
	S = services
end

function LevelService.start()
	Net.on("StartLevel", startLevel)

	Net.on("LeaveLevel", function(player)
		local session = sessions[player]
		if session then
			endSession(session, "left")
		end
	end)

	Players.PlayerRemoving:Connect(function(player)
		local session = sessions[player]
		if session then
			endSession(session, "left")
		end
	end)
end

return LevelService
