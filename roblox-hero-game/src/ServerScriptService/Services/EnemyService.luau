-- Враги: спавн моделей-заглушек и простой ИИ «подойти и ударить».
-- Враги двигаются без физики (якорный Part, CFrame каждый кадр) — дёшево и
-- предсказуемо. Стены арен и ледяные стены проверяются лучом.
-- У врага может быть свой «мозг» (brain) — так сделаны боссы (BossService).

local CollectionService = game:GetService("CollectionService")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Signal = require(Shared.Util.Signal)
local Enemies = require(Shared.Config.Enemies)
local PlayerState = require(script.Parent.Parent.Util.PlayerState)
local MapBuilder = require(script.Parent.Parent.Util.MapBuilder)
local Fx = require(script.Parent.Parent.Util.Fx)

local EnemyService = {}

EnemyService.EnemyKilled = Signal.new() -- (enemy, killerPlayer)

local S
local enemies = {}
local nextId = 0
local rng = Random.new()

local HIT_FLASH_COLOR = Color3.fromRGB(255, 255, 255)
local WINDUP_COLOR = Color3.fromRGB(255, 120, 60)
local STUN_COLOR = Color3.fromRGB(170, 230, 255)

local function now()
	return workspace:GetServerTimeNow()
end

local function flat(v)
	return Vector3.new(v.X, 0, v.Z)
end

local function flatDistance(a, b)
	return flat(a - b).Magnitude
end

local function getFolder()
	local folder = workspace:FindFirstChild("Enemies")
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "Enemies"
		folder.Parent = workspace
	end
	return folder
end

local function makePart(props)
	local part = Instance.new("Part")
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.CanCollide = false
	part.CanTouch = false
	part.CastShadow = true
	for key, value in pairs(props) do
		part[key] = value
	end
	return part
end

local function weldTo(root, part)
	local weld = Instance.new("WeldConstraint")
	weld.Part0 = root
	weld.Part1 = part
	weld.Parent = part
end

-- Модель-заглушка: тело + голова-шар + глаза (+ корона у боссов) и полоска HP
local function buildModel(params)
	local scale = params.scale or 1
	local model = Instance.new("Model")
	model.Name = params.name or "Enemy"

	local bodySize = Vector3.new(3, 3.4, 2.4) * scale
	local root = makePart({
		Name = "Body",
		Size = bodySize,
		Anchored = true,
		Color = params.color or Color3.fromRGB(120, 200, 120),
		Material = Enum.Material.SmoothPlastic,
		CFrame = CFrame.new(0, bodySize.Y / 2, 0),
	})
	root.Parent = model
	model.PrimaryPart = root

	local headSize = 2.4 * scale
	local head = makePart({
		Name = "Head",
		Shape = Enum.PartType.Ball,
		Size = Vector3.one * headSize,
		Color = params.color or Color3.fromRGB(120, 200, 120),
		Material = Enum.Material.SmoothPlastic,
		Massless = true,
		CFrame = root.CFrame * CFrame.new(0, bodySize.Y / 2 + headSize * 0.35, 0),
	})
	head.Parent = model
	weldTo(root, head)

	for _, side in ipairs({ -1, 1 }) do
		local eye = makePart({
			Name = "Eye",
			Shape = Enum.PartType.Ball,
			Size = Vector3.one * 0.55 * scale,
			Color = Color3.new(1, 1, 1),
			Material = Enum.Material.Neon,
			Massless = true,
			CFrame = head.CFrame * CFrame.new(side * 0.45 * scale, 0.2 * scale, -headSize * 0.42),
		})
		eye.Parent = model
		weldTo(root, eye)
	end

	if params.isBoss then
		local crown = makePart({
			Name = "Crown",
			Size = Vector3.new(1.6, 0.6, 1.6) * scale,
			Color = Color3.fromRGB(255, 210, 60),
			Material = Enum.Material.Neon,
			Massless = true,
			CFrame = head.CFrame * CFrame.new(0, headSize * 0.55, 0),
		})
		crown.Parent = model
		weldTo(root, crown)
	end

	-- Полоска здоровья
	local gui = Instance.new("BillboardGui")
	gui.Name = "HpGui"
	gui.Adornee = root
	gui.Size = params.isBoss and UDim2.fromOffset(240, 36) or UDim2.fromOffset(110, 26)
	gui.StudsOffset = Vector3.new(0, bodySize.Y / 2 + headSize + 0.8, 0)
	gui.MaxDistance = params.isBoss and 250 or 120
	gui.AlwaysOnTop = params.isBoss == true
	gui.Parent = root

	local nameLabel = Instance.new("TextLabel")
	nameLabel.BackgroundTransparency = 1
	nameLabel.Size = UDim2.fromScale(1, 0.5)
	nameLabel.Font = Enum.Font.FredokaOne
	nameLabel.TextScaled = true
	nameLabel.TextColor3 = params.isBoss and Color3.fromRGB(255, 210, 60) or Color3.new(1, 1, 1)
	nameLabel.TextStrokeTransparency = 0.3
	nameLabel.Text = params.name or "Враг"
	nameLabel.Parent = gui

	local bar = Instance.new("Frame")
	bar.Position = UDim2.fromScale(0, 0.55)
	bar.Size = UDim2.fromScale(1, 0.4)
	bar.BackgroundColor3 = Color3.fromRGB(40, 40, 40)
	bar.BorderSizePixel = 0
	bar.Parent = gui

	local fill = Instance.new("Frame")
	fill.Name = "Fill"
	fill.Size = UDim2.fromScale(1, 1)
	fill.BackgroundColor3 = Color3.fromRGB(90, 220, 90)
	fill.BorderSizePixel = 0
	fill.Parent = bar

	return model, root, fill
end

local function updateBar(enemy)
	local ratio = math.clamp(enemy.hp / enemy.maxHp, 0, 1)
	enemy.hpFill.Size = UDim2.fromScale(ratio, 1)
	enemy.hpFill.BackgroundColor3 = Color3.fromRGB(230, 70, 70):Lerp(Color3.fromRGB(90, 220, 90), ratio)
	enemy.model:SetAttribute("Health", math.floor(enemy.hp))
end

local function setColor(enemy, color)
	if enemy.root.Parent then
		enemy.root.Color = color
		local head = enemy.model:FindFirstChild("Head")
		if head then
			head.Color = color
		end
	end
end

-- ===== Публичное API =====

-- params: position (точка на полу), hp, damage, speed, scale, color, name,
--   attackRange, attackCooldown, aggroRange, context { id, getPlayers() },
--   isBoss, brain(enemy, dt, t), onDamaged(enemy, amount, attacker), onDeath(enemy, killer)
function EnemyService.spawnEnemy(params)
	nextId += 1
	local model, root, fill = buildModel(params)
	local halfHeight = root.Size.Y / 2
	local groundY = params.position.Y

	local enemy = {
		id = nextId,
		model = model,
		root = root,
		hpFill = fill,
		hp = params.hp,
		maxHp = params.hp,
		damage = params.damage,
		speed = params.speed or Enemies.Basic.speed,
		speedMult = 1,
		attackRange = params.attackRange or Enemies.Basic.attackRange,
		attackCooldown = params.attackCooldown or Enemies.Basic.attackCooldown,
		attackWindup = params.attackWindup or Enemies.Basic.attackWindup,
		aggroRange = params.aggroRange or Enemies.Basic.aggroRange,
		lastAttack = now() + rng:NextNumber(0, 0.8), -- небольшая задержка перед первым ударом
		groundY = groundY,
		halfHeight = halfHeight,
		hitRadius = math.max(root.Size.X, root.Size.Z) / 2,
		context = params.context,
		isBoss = params.isBoss == true,
		brain = params.brain,
		onDamaged = params.onDamaged,
		onDeath = params.onDeath,
		baseColor = params.color or root.Color,
		slowUntil = 0,
		slowFactor = 1,
		stunUntil = 0,
		stunTinted = false,
		target = nil,
		nextRetarget = 0,
		approachOffset = Vector3.new(rng:NextNumber(-1, 1), 0, rng:NextNumber(-1, 1)),
		busy = false,
		dead = false,
		data = {},
	}
	if enemy.approachOffset.Magnitude > 0.01 then
		enemy.approachOffset = enemy.approachOffset.Unit
	end

	model:PivotTo(CFrame.new(Vector3.new(params.position.X, groundY + halfHeight, params.position.Z)))
	model:SetAttribute("MaxHealth", math.floor(enemy.maxHp))
	model:SetAttribute("IsBoss", enemy.isBoss)
	updateBar(enemy)
	CollectionService:AddTag(model, "Enemy")
	model.Parent = getFolder()

	Fx.burst(root.Position, enemy.hitRadius * 2, Color3.fromRGB(255, 255, 255), 0.3)
	table.insert(enemies, enemy)
	return enemy
end

function EnemyService.getEnemiesNear(center, radius)
	local result = {}
	for _, enemy in ipairs(enemies) do
		if not enemy.dead then
			local pos = enemy.root.Position
			if flatDistance(pos, center) <= radius + enemy.hitRadius and math.abs(pos.Y - center.Y) <= 12 + enemy.halfHeight then
				table.insert(result, enemy)
			end
		end
	end
	return result
end

function EnemyService.countAlive(context)
	local count = 0
	for _, enemy in ipairs(enemies) do
		if not enemy.dead and enemy.context == context then
			count += 1
		end
	end
	return count
end

function EnemyService.isStunned(enemy)
	return enemy.stunUntil > now()
end

function EnemyService.getSlowFactor(enemy)
	if enemy.slowUntil > now() then
		return enemy.slowFactor
	end
	return 1
end

function EnemyService.applySlow(enemy, factor, duration)
	local t = now()
	if enemy.slowUntil <= t then
		enemy.slowFactor = factor
	else
		enemy.slowFactor = math.min(enemy.slowFactor, factor)
	end
	enemy.slowUntil = math.max(enemy.slowUntil, t + duration)
end

function EnemyService.applyStun(enemy, duration)
	-- Боссов оглушаем вдвое короче
	if enemy.isBoss then
		duration *= 0.5
	end
	enemy.stunUntil = math.max(enemy.stunUntil, now() + duration)
end

-- Ближайший живой игрок из контекста врага (перевыбор раз в 0.5 с)
function EnemyService.findTarget(enemy)
	local t = now()
	if enemy.target and t < enemy.nextRetarget then
		local _, root = PlayerState.getCharacter(enemy.target)
		if root then
			return enemy.target, root
		end
	end
	enemy.nextRetarget = t + 0.5

	local bestPlayer, bestRoot, bestDistance = nil, nil, nil
	local players = enemy.context and enemy.context.getPlayers() or {}
	for _, player in ipairs(players) do
		local _, root = PlayerState.getCharacter(player)
		if root then
			local distance = flatDistance(root.Position, enemy.root.Position)
			if distance <= enemy.aggroRange and (not bestDistance or distance < bestDistance) then
				bestPlayer, bestRoot, bestDistance = player, root, distance
			end
		end
	end
	enemy.target = bestPlayer
	return bestPlayer, bestRoot
end

function EnemyService.face(enemy, point)
	local pos = enemy.root.Position
	local dir = flat(point - pos)
	if dir.Magnitude > 0.05 then
		enemy.root.CFrame = CFrame.lookAt(pos, pos + dir)
	end
end

function EnemyService.getWallParams()
	return MapBuilder.getWallRaycastParams()
end

-- Шаг к точке. false — упёрлись в стену
function EnemyService.moveToward(enemy, goal, dt, extraMult)
	local pos = enemy.root.Position
	local offset = flat(goal - pos)
	local distance = offset.Magnitude
	if distance < 0.05 then
		return true
	end
	local dir = offset.Unit
	local speed = enemy.speed * enemy.speedMult * EnemyService.getSlowFactor(enemy) * (extraMult or 1)
	local step = math.min(distance, speed * dt)

	local hit = workspace:Raycast(pos, dir * (step + enemy.hitRadius), EnemyService.getWallParams())
	if hit then
		step = math.max(0, flat(hit.Position - pos).Magnitude - enemy.hitRadius - 0.1)
		if step <= 0.01 then
			EnemyService.face(enemy, pos + dir)
			return false
		end
	end

	local newPos = Vector3.new(pos.X + dir.X * step, enemy.groundY + enemy.halfHeight, pos.Z + dir.Z * step)
	enemy.root.CFrame = CFrame.lookAt(newPos, newPos + dir)
	return true
end

-- Удар с замахом: если игрок успел отойти — промах
function EnemyService.meleeAttack(enemy, player)
	setColor(enemy, WINDUP_COLOR)
	task.delay(enemy.attackWindup, function()
		if enemy.dead then
			return
		end
		setColor(enemy, enemy.baseColor)
		if EnemyService.isStunned(enemy) then
			return
		end
		local _, root = PlayerState.getCharacter(player)
		if not root then
			return
		end
		if flatDistance(root.Position, enemy.root.Position) - enemy.hitRadius <= enemy.attackRange + 1.5 then
			S.CombatService.damagePlayer(player, enemy.damage)
			Fx.burst(root.Position, 1.6, Color3.fromRGB(255, 170, 60), 0.2)
		end
	end)
end

-- Стандартное поведение: подойти и ударить
function EnemyService.chaseAndAttack(enemy, player, targetRoot, dt, t)
	local distance = flatDistance(targetRoot.Position, enemy.root.Position) - enemy.hitRadius
	if distance > enemy.attackRange then
		-- Подходим немного сбоку, чтобы враги не слипались в одну точку
		local goal = targetRoot.Position + enemy.approachOffset * (enemy.attackRange * 0.6)
		EnemyService.moveToward(enemy, goal, dt)
	else
		EnemyService.face(enemy, targetRoot.Position)
		if t - enemy.lastAttack >= enemy.attackCooldown then
			enemy.lastAttack = t
			EnemyService.meleeAttack(enemy, player)
		end
	end
end

local function removeEnemy(enemy, withEffect)
	if enemy.dead then
		return
	end
	enemy.dead = true
	if withEffect and enemy.root.Parent then
		-- Мультяшный «пуф» вместо смерти
		Fx.burst(enemy.root.Position, enemy.hitRadius * 2.5, Color3.fromRGB(255, 255, 255), 0.4)
	end
	enemy.model:Destroy()
end

-- Урон по врагу. Возвращает фактически нанесённый урон.
function EnemyService.damage(enemy, amount, attacker)
	if enemy.dead or amount <= 0 then
		return 0
	end
	local dealt = math.min(enemy.hp, amount)
	enemy.hp -= dealt
	updateBar(enemy)

	if not enemy.stunTinted then
		setColor(enemy, HIT_FLASH_COLOR)
		task.delay(0.08, function()
			if not enemy.dead and not enemy.stunTinted then
				setColor(enemy, enemy.baseColor)
			end
		end)
	end

	if enemy.onDamaged then
		local ok, err = pcall(enemy.onDamaged, enemy, dealt, attacker)
		if not ok then
			warn("[EnemyService] onDamaged: " .. tostring(err))
		end
	end

	if enemy.hp <= 0 and not enemy.dead then
		removeEnemy(enemy, true)
		EnemyService.EnemyKilled:Fire(enemy, attacker)
		if enemy.onDeath then
			task.spawn(enemy.onDeath, enemy, attacker)
		end
	end
	return dealt
end

-- Убрать без наград (конец уровня, выход игрока)
function EnemyService.despawn(enemy)
	removeEnemy(enemy, false)
end

function EnemyService.despawnContext(context)
	for _, enemy in ipairs(enemies) do
		if enemy.context == context then
			removeEnemy(enemy, false)
		end
	end
end

local function updateEnemy(enemy, dt, t)
	local stunned = enemy.stunUntil > t
	if stunned ~= enemy.stunTinted then
		enemy.stunTinted = stunned
		setColor(enemy, stunned and STUN_COLOR or enemy.baseColor)
	end
	if stunned then
		return
	end

	if enemy.brain then
		enemy.brain(enemy, dt, t)
		return
	end

	local player, root = EnemyService.findTarget(enemy)
	if player then
		EnemyService.chaseAndAttack(enemy, player, root, dt, t)
	end
end

function EnemyService.init(services)
	S = services
end

function EnemyService.start()
	RunService.Heartbeat:Connect(function(dt)
		local t = now()
		for i = #enemies, 1, -1 do
			local enemy = enemies[i]
			if enemy.dead or not enemy.model.Parent then
				enemy.dead = true
				table.remove(enemies, i)
			else
				local ok, err = pcall(updateEnemy, enemy, dt, t)
				if not ok and not enemy.errorLogged then
					enemy.errorLogged = true
					warn("[EnemyService] Ошибка ИИ врага: " .. tostring(err))
				end
			end
		end
	end)
end

return EnemyService
