-- Сюжетные боссы (2 фазы) и общие атаки боссов с предупреждением на земле:
-- slam (удар по кругу), charge (рывок по линии), meteor (метеоры по игрокам).
-- Все опасные атаки сначала показывают красную зону — можно увернуться.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Enemies = require(Shared.Config.Enemies)
local Net = require(script.Parent.Parent.Util.Net)
local PlayerState = require(script.Parent.Parent.Util.PlayerState)
local MapBuilder = require(script.Parent.Parent.Util.MapBuilder)
local Fx = require(script.Parent.Parent.Util.Fx)

local BossService = {}

local S
local rng = Random.new()

local DANGER_COLOR = Color3.fromRGB(255, 60, 60)
local IMPACT_COLOR = Color3.fromRGB(255, 150, 60)

local function now()
	return workspace:GetServerTimeNow()
end

local function flat(v)
	return Vector3.new(v.X, 0, v.Z)
end

local function flatDistance(a, b)
	return flat(a - b).Magnitude
end

local function playersInRadius(enemy, center, radius)
	local list = {}
	for _, player in ipairs(enemy.context.getPlayers()) do
		local _, root = PlayerState.getCharacter(player)
		if root and flatDistance(root.Position, center) <= radius then
			table.insert(list, player)
		end
	end
	return list
end

-- Удар по земле вокруг босса
function BossService.slam(enemy, radius, telegraph, damage)
	enemy.busy = true
	local pos = enemy.root.Position
	local ground = Vector3.new(pos.X, enemy.groundY, pos.Z)
	Fx.ring(ground, radius, DANGER_COLOR, telegraph)
	task.delay(telegraph, function()
		enemy.busy = false
		if enemy.dead then
			return
		end
		Fx.burst(ground, radius, IMPACT_COLOR, 0.4)
		for _, player in ipairs(playersInRadius(enemy, ground, radius)) do
			S.CombatService.damagePlayer(player, damage)
		end
	end)
end

-- Рывок по прямой к точке
function BossService.charge(enemy, targetPos, distance, width, telegraph, damage)
	enemy.busy = true
	local start = enemy.root.Position
	local offset = flat(targetPos - start)
	local dir = offset.Magnitude > 0.1 and offset.Unit or flat(enemy.root.CFrame.LookVector).Unit

	local hit = workspace:Raycast(start, dir * (distance + enemy.hitRadius), MapBuilder.getWallRaycastParams())
	if hit then
		distance = math.max(0, flat(hit.Position - start).Magnitude - enemy.hitRadius - 1)
	end

	local groundStart = Vector3.new(start.X, enemy.groundY, start.Z)
	Fx.rect(groundStart + dir * (distance / 2), dir, distance + enemy.hitRadius * 2, width * 2 + enemy.hitRadius, DANGER_COLOR, telegraph)
	S.EnemyService.face(enemy, start + dir)

	task.delay(telegraph, function()
		if enemy.dead then
			enemy.busy = false
			return
		end
		local finish = start + dir * distance
		local alreadyHit = {}
		local steps = 10
		for i = 1, steps do
			if enemy.dead then
				break
			end
			local point = start:Lerp(finish, i / steps)
			enemy.root.CFrame = CFrame.lookAt(point, point + dir)
			for _, player in ipairs(playersInRadius(enemy, point, width + enemy.hitRadius)) do
				if not alreadyHit[player] then
					alreadyHit[player] = true
					S.CombatService.damagePlayer(player, damage)
				end
			end
			task.wait(0.03)
		end
		enemy.busy = false
	end)
end

-- Метеоры в точки (обычно — под ногами игроков)
function BossService.meteor(enemy, groundPositions, radius, telegraph, damage)
	for _, ground in ipairs(groundPositions) do
		Fx.ring(ground, radius, DANGER_COLOR, telegraph)
	end
	task.delay(telegraph, function()
		if enemy.dead then
			return
		end
		for _, ground in ipairs(groundPositions) do
			Fx.line(ground + Vector3.new(0, 50, 0), ground, IMPACT_COLOR, 3, 0.3)
			Fx.burst(ground, radius, IMPACT_COLOR, 0.4)
			for _, player in ipairs(playersInRadius(enemy, ground, radius)) do
				S.CombatService.damagePlayer(player, damage)
			end
		end
	end)
end

-- Позиции на земле под всеми игроками контекста
function BossService.groundUnderPlayers(enemy, maxCount)
	local positions = {}
	for _, player in ipairs(enemy.context.getPlayers()) do
		local _, root = PlayerState.getCharacter(player)
		if root then
			table.insert(positions, MapBuilder.groundAt(root.Position))
			if #positions >= maxCount then
				break
			end
		end
	end
	return positions
end

-- Сюжетный босс уровня.
-- opts: level, position, context, color, onDeath(enemy, killer), spawnMinion(),
--   name, scale, hpMult, damageMult — усиление босса (уровень/мир)
function BossService.spawnStoryBoss(opts)
	local cfg = Enemies.StoryBoss
	local bossName = opts.name or cfg.name
	local state = {
		phase = 1,
		nextSlam = now() + cfg.slam.firstDelay,
		nextCharge = now() + cfg.charge.firstDelay,
	}

	local function cooldownMult()
		return state.phase == 2 and cfg.phase2CooldownMult or 1
	end

	local function brain(enemy, dt, t)
		if enemy.busy then
			return
		end
		local player, root = S.EnemyService.findTarget(enemy)
		if not player then
			return
		end
		local distance = flatDistance(root.Position, enemy.root.Position) - enemy.hitRadius

		if t >= state.nextSlam and distance <= cfg.slam.radius * 0.8 then
			state.nextSlam = t + cfg.slam.cooldown * cooldownMult()
			local telegraph = cfg.slam.telegraph * (state.phase == 2 and 0.8 or 1)
			BossService.slam(enemy, cfg.slam.radius, telegraph, enemy.damage * cfg.slam.damageMult)
		elseif state.phase == 2 and t >= state.nextCharge and distance >= cfg.charge.minDistance then
			state.nextCharge = t + cfg.charge.cooldown * cooldownMult()
			BossService.charge(enemy, root.Position, cfg.charge.distance, cfg.charge.width, cfg.charge.telegraph, enemy.damage * cfg.charge.damageMult)
		else
			S.EnemyService.chaseAndAttack(enemy, player, root, dt, t)
		end
	end

	local function onDamaged(enemy)
		if state.phase ~= 1 or enemy.hp <= 0 or enemy.hp / enemy.maxHp > cfg.phase2Threshold then
			return
		end
		-- ФАЗА 2: быстрее, чаще бьёт, новый рывок и помощники
		state.phase = 2
		state.nextCharge = now() + cfg.charge.firstDelay
		enemy.speedMult = cfg.phase2SpeedMult
		enemy.attackCooldown *= cfg.phase2CooldownMult
		enemy.baseColor = cfg.phase2Color
		enemy.root.Color = cfg.phase2Color
		local head = enemy.model:FindFirstChild("Head")
		if head then
			head.Color = cfg.phase2Color
		end
		enemy.model:SetAttribute("Phase", 2)
		Fx.burst(enemy.root.Position, 14, DANGER_COLOR, 0.6)
		for _, player in ipairs(enemy.context.getPlayers()) do
			Net.notify(player, bossName .. " в ярости! Вторая фаза!", "warning")
		end
		if opts.spawnMinion then
			for _ = 1, cfg.phase2Minions do
				opts.spawnMinion()
			end
		end
	end

	local enemy = S.EnemyService.spawnEnemy({
		name = bossName,
		hp = Enemies.bossHp(opts.level) * (opts.hpMult or 1),
		damage = Enemies.bossDamage(opts.level) * (opts.damageMult or 1),
		speed = cfg.speed,
		scale = opts.scale or cfg.scale,
		color = opts.color or cfg.color,
		attackRange = cfg.attackRange,
		attackCooldown = cfg.attackCooldown,
		aggroRange = cfg.aggroRange,
		position = opts.position,
		context = opts.context,
		isBoss = true,
		brain = brain,
		onDamaged = onDamaged,
		onDeath = opts.onDeath,
	})
	enemy.model:SetAttribute("Phase", 1)
	return enemy
end

function BossService.randomOffset(radius)
	return Vector3.new(rng:NextNumber(-radius, radius), 0, rng:NextNumber(-radius, radius))
end

function BossService.init(services)
	S = services
end

return BossService
