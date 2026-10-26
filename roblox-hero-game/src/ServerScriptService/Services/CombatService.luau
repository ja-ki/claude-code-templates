-- Бой: базовый удар, 2 способности, ультимейт, кулдауны, статусы (замедление/оглушение).
-- Клиент присылает только UseAbility(slot, targetPos). Сервер сам:
--   * проверяет кулдаун, заряд ультимейта, жив ли герой, не оглушён ли,
--   * ограничивает точку прицела дальностью способности,
--   * ищет цели и считает урон по конфигу героя.
-- Кулдауны и заряд ульты отдаются клиенту атрибутами игрока:
--   CD_basic / CD_ability1 / CD_ability2 / CD_ult = серверное время готовности,
--   UltCharge = 0..1.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Debris = game:GetService("Debris")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Signal = require(Shared.Util.Signal)
local Net = require(script.Parent.Parent.Util.Net)
local Validate = require(script.Parent.Parent.Util.Validate)
local PlayerState = require(script.Parent.Parent.Util.PlayerState)
local MapBuilder = require(script.Parent.Parent.Util.MapBuilder)
local Fx = require(script.Parent.Parent.Util.Fx)

local CombatService = {}

CombatService.DamageDealt = Signal.new() -- (attackerPlayer, target, amount)

local S

local SLOTS = { basic = true, ability1 = true, ability2 = true, ult = true }
local MAX_HEIGHT_DIFF = 12
local DAMAGE_COLOR_TO_PLAYER = Color3.fromRGB(255, 90, 90)
local DEFAULT_JUMP_HEIGHT = 7.2

local cooldowns = {} -- [player] = { [slot] = readyAt }
local ultCharge = {} -- [player] = number
local statuses = {} -- [player] = { slowUntil, slowFactor, stunUntil }

local function now()
	return workspace:GetServerTimeNow()
end

local function flat(v)
	return Vector3.new(v.X, 0, v.Z)
end

local function flatDistance(a, b)
	return flat(a - b).Magnitude
end

-- Расстояние от точки до отрезка (в горизонтальной плоскости)
local function distanceToSegment(point, a, b)
	local ap = flat(point - a)
	local ab = flat(b - a)
	local lengthSq = ab:Dot(ab)
	if lengthSq < 1e-6 then
		return ap.Magnitude
	end
	local t = math.clamp(ap:Dot(ab) / lengthSq, 0, 1)
	return (ap - ab * t).Magnitude
end

local function getAbility(hero, slot)
	if slot == "basic" then
		return hero.basic
	elseif slot == "ability1" then
		return hero.abilities[1]
	elseif slot == "ability2" then
		return hero.abilities[2]
	elseif slot == "ult" then
		return hero.ultimate
	end
	return nil
end

-- ===== Цели =====
-- Target = { kind = "enemy" | "player", enemy?, player?, position }

function CombatService.getTargetsInRadius(attacker, center, radius)
	local result = {}
	for _, enemy in ipairs(S.EnemyService.getEnemiesNear(center, radius)) do
		table.insert(result, { kind = "enemy", enemy = enemy, position = enemy.root.Position })
	end
	-- Игроков можно бить только соперника в активной дуэли
	local opponent = S.DuelService.getActiveOpponent(attacker)
	if opponent then
		local _, root = PlayerState.getCharacter(opponent)
		if root and flatDistance(root.Position, center) <= radius + 1.5 and math.abs(root.Position.Y - center.Y) <= MAX_HEIGHT_DIFF then
			table.insert(result, { kind = "player", player = opponent, position = root.Position })
		end
	end
	return result
end

local function hitRadiusOf(target)
	if target.kind == "enemy" then
		return target.enemy.hitRadius
	end
	return 1.5
end

-- Обновляет позицию цели; false — цель уже мертва/исчезла
local function refreshTarget(target)
	if target.kind == "enemy" then
		if target.enemy.dead then
			return false
		end
		target.position = target.enemy.root.Position
		return true
	end
	local _, root = PlayerState.getCharacter(target.player)
	if not root then
		return false
	end
	target.position = root.Position
	return true
end

-- Ближайшая цель; цели впереди (по направлению preferDir) приоритетнее
local function closestTarget(attacker, origin, range, preferDir)
	local best, bestScore = nil, nil
	for _, target in ipairs(CombatService.getTargetsInRadius(attacker, origin, range)) do
		local offset = flat(target.position - origin)
		local distance = offset.Magnitude
		local score = distance
		if preferDir and distance > 0.1 then
			score = distance * (1.5 - offset.Unit:Dot(preferDir) * 0.5)
		end
		if not bestScore or score < bestScore then
			best, bestScore = target, score
		end
	end
	return best
end

-- Цель, ближайшая к точке прицела (в пределах range от героя)
local function targetNearestToPoint(attacker, origin, range, point)
	local best, bestDistance = nil, nil
	for _, target in ipairs(CombatService.getTargetsInRadius(attacker, origin, range)) do
		local distance = flatDistance(target.position, point)
		if not bestDistance or distance < bestDistance then
			best, bestDistance = target, distance
		end
	end
	return best
end

-- ===== Ультимейт =====

local function updateUltAttribute(player)
	local hero = S.HeroService.getHeroConfig(player)
	local required = hero.ultimate.chargeRequired or 100
	player:SetAttribute("UltCharge", math.clamp((ultCharge[player] or 0) / required, 0, 1))
end

local function addUltCharge(player, amount)
	local hero = S.HeroService.getHeroConfig(player)
	local required = hero.ultimate.chargeRequired or 100
	ultCharge[player] = math.min(required, (ultCharge[player] or 0) + amount)
	updateUltAttribute(player)
end

-- ===== Урон =====

local function damageHumanoid(player, amount)
	local _, _, humanoid = PlayerState.getCharacter(player)
	if not humanoid then
		return 0
	end
	local dealt = math.min(humanoid.Health, amount)
	humanoid.Health -= dealt
	if humanoid.Health <= 0 then
		-- Нокаут вместо «смерти»: персонаж падает и появляется в лобби
		Net.notify(player, "Нокаут! Возвращаемся в лобби…", "error")
	end
	return dealt
end

-- Урон от игрока по цели. Возвращает фактически нанесённый урон.
function CombatService.dealDamage(attacker, target, amount, opts)
	opts = opts or {}
	if not Validate.number(amount) or amount <= 0 then
		return 0
	end
	if not refreshTarget(target) then
		return 0
	end

	local dealt = 0
	if target.kind == "enemy" then
		dealt = S.EnemyService.damage(target.enemy, amount, attacker)
	elseif target.kind == "player" then
		if not S.DuelService.canDamage(attacker, target.player) then
			return 0
		end
		dealt = damageHumanoid(target.player, amount)
	end

	if dealt > 0 then
		if not opts.noCharge then
			addUltCharge(attacker, dealt)
		end
		Fx.damageNumber(target.position, dealt, opts.color or Color3.new(1, 1, 1))
		CombatService.DamageDealt:Fire(attacker, target, dealt)
	end
	return dealt
end

-- Урон от врагов/боссов по игроку. В лобби урона нет.
function CombatService.damagePlayer(victim, amount)
	if not Validate.number(amount) or amount <= 0 then
		return 0
	end
	local activity = PlayerState.get(victim)
	if activity == "Lobby" or activity == "Duel" then
		return 0
	end
	local _, root = PlayerState.getCharacter(victim)
	local dealt = damageHumanoid(victim, amount)
	if dealt > 0 and root then
		Fx.damageNumber(root.Position, dealt, DAMAGE_COLOR_TO_PLAYER)
	end
	return dealt
end

-- ===== Статусы =====

local function refreshMovement(player)
	local _, _, humanoid = PlayerState.getCharacter(player)
	if not humanoid then
		statuses[player] = nil
		return
	end
	local base = S.HeroService.getBaseSpeed(player)
	local status = statuses[player]
	local t = now()
	local speed = base
	local canJump = true

	if status then
		local stunned = status.stunUntil and status.stunUntil > t
		local slowed = status.slowUntil and status.slowUntil > t
		if stunned then
			speed = 0
			canJump = false
		elseif slowed then
			speed = base * status.slowFactor
		end
		if not stunned and not slowed then
			statuses[player] = nil
		end
	end

	humanoid.WalkSpeed = speed
	humanoid.UseJumpPower = false
	humanoid.JumpHeight = canJump and DEFAULT_JUMP_HEIGHT or 0
end

local function applyPlayerStatus(player, kind, factor, duration)
	local status = statuses[player]
	if not status then
		status = {}
		statuses[player] = status
	end
	local t = now()
	if kind == "slow" then
		if not status.slowUntil or status.slowUntil <= t then
			status.slowFactor = factor
		else
			status.slowFactor = math.min(status.slowFactor or 1, factor)
		end
		status.slowUntil = math.max(status.slowUntil or 0, t + duration)
	elseif kind == "stun" then
		status.stunUntil = math.max(status.stunUntil or 0, t + duration)
	end
	refreshMovement(player)
end

function CombatService.isStunned(player)
	local status = statuses[player]
	return status ~= nil and status.stunUntil ~= nil and status.stunUntil > now()
end

function CombatService.applySlow(target, factor, duration)
	if target.kind == "enemy" then
		S.EnemyService.applySlow(target.enemy, factor, duration)
	elseif target.kind == "player" then
		applyPlayerStatus(target.player, "slow", factor, duration)
	end
end

function CombatService.applyStun(target, duration)
	if target.kind == "enemy" then
		S.EnemyService.applyStun(target.enemy, duration)
	elseif target.kind == "player" then
		applyPlayerStatus(target.player, "stun", 0, duration)
	end
end

-- Для дуэли: заморозить игрока на время отсчёта
function CombatService.stunPlayer(player, duration)
	applyPlayerStatus(player, "stun", 0, duration)
end

function CombatService.clearStatus(player)
	statuses[player] = nil
	refreshMovement(player)
end

-- ===== Способности =====
-- Каждый обработчик получает ctx и может вернуть false — тогда способность
-- считается не применённой (кулдаун и заряд ульты не тратятся).

local function excludeParams(character)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local exclude = { character, Fx.getFolder() }
	local enemies = workspace:FindFirstChild("Enemies")
	if enemies then
		table.insert(exclude, enemies)
	end
	params.FilterDescendantsInstances = exclude
	return params
end

-- Сколько можно пройти по направлению, не упираясь в стену
local function clearDistance(ctx, direction, distance)
	local hit = workspace:Raycast(ctx.root.Position, direction * distance, excludeParams(ctx.character))
	if hit then
		return math.max(0, (hit.Position - ctx.root.Position).Magnitude - 2.5)
	end
	return distance
end

local function hitAll(ctx, center, radius, opts)
	local hits = 0
	for _, target in ipairs(CombatService.getTargetsInRadius(ctx.player, center, radius)) do
		if CombatService.dealDamage(ctx.player, target, ctx.damage, opts) > 0 then
			hits += 1
			if opts and opts.onHit then
				opts.onHit(target)
			end
		end
	end
	return hits
end

local Kinds = {}

-- Удар по ближайшей цели
function Kinds.melee(ctx)
	local target = closestTarget(ctx.player, ctx.root.Position, ctx.ability.range, ctx.dir)
	Fx.burst(ctx.root.Position + ctx.dir * 3, 1.5, ctx.color, 0.2)
	if target then
		CombatService.dealDamage(ctx.player, target, ctx.damage, { noCharge = ctx.isUlt })
	end
end

-- Снаряд по прямой: сервер сам находит первую цель на линии
function Kinds.projectile(ctx)
	local ability = ctx.ability
	local origin = ctx.root.Position
	local maxDistance = clearDistance(ctx, ctx.dir, ability.range) + 2
	local searchCenter = origin + ctx.dir * (maxDistance / 2)

	local best, bestAlong = nil, nil
	for _, target in ipairs(CombatService.getTargetsInRadius(ctx.player, searchCenter, maxDistance / 2 + ability.radius + 4)) do
		local rel = flat(target.position - origin)
		local along = rel:Dot(ctx.dir)
		if along >= 0 and along <= maxDistance then
			local perpendicular = (rel - ctx.dir * along).Magnitude
			if perpendicular <= ability.radius + hitRadiusOf(target) and (not bestAlong or along < bestAlong) then
				best, bestAlong = target, along
			end
		end
	end

	local hitDistance = bestAlong or maxDistance
	local travelTime = hitDistance / (ability.projectileSpeed or 120)
	Fx.projectile(origin, origin + ctx.dir * hitDistance, ctx.color, ability.radius * 0.6, travelTime)

	if best then
		task.delay(travelTime, function()
			if CombatService.dealDamage(ctx.player, best, ctx.damage, { color = ctx.color, noCharge = ctx.isUlt }) > 0 then
				Fx.burst(best.position, ability.radius, ctx.color, 0.25)
				if ability.slowFactor then
					CombatService.applySlow(best, ability.slowFactor, ability.slowDuration or 2)
				end
			end
		end)
	end
end

-- Взрыв вокруг героя
function Kinds.aoe_self(ctx)
	local center = ctx.root.Position
	Fx.burst(center, ctx.ability.radius, ctx.color, 0.4)
	Fx.lightning(center + Vector3.new(0, 30, 0), center, ctx.color)
	hitAll(ctx, center, ctx.ability.radius, { color = ctx.color, noCharge = ctx.isUlt })
end

-- Рывок вперёд, бьёт всех на пути
function Kinds.dash(ctx)
	local ability = ctx.ability
	local start = ctx.root.Position
	local distance = clearDistance(ctx, ctx.dir, ability.distance)
	local finish = start + ctx.dir * distance
	ctx.character:PivotTo(CFrame.lookAt(finish, finish + ctx.dir))
	Fx.line(start, finish, ctx.color, 1.5, 0.35)

	if (ability.damageMult or 0) > 0 then
		local mid = (start + finish) / 2
		for _, target in ipairs(CombatService.getTargetsInRadius(ctx.player, mid, distance / 2 + ability.radius)) do
			if distanceToSegment(target.position, start, finish) <= ability.radius + hitRadiusOf(target) then
				CombatService.dealDamage(ctx.player, target, ctx.damage, { color = ctx.color, noCharge = ctx.isUlt })
			end
		end
	end
end

-- Телепорт за спину цели и удар
function Kinds.teleport_behind(ctx)
	local ability = ctx.ability
	local target = targetNearestToPoint(ctx.player, ctx.root.Position, ability.range, ctx.aimPoint)
	if not target then
		Net.notify(ctx.player, "Нет цели рядом", "warning")
		return false
	end

	local start = ctx.root.Position
	local away = flat(target.position - start)
	local dir = away.Magnitude > 0.1 and away.Unit or ctx.dir
	local behindDistance = hitRadiusOf(target) + 2.5
	local targetFlat = Vector3.new(target.position.X, start.Y, target.position.Z)

	-- Не телепортируемся в стену
	local hit = workspace:Raycast(targetFlat, dir * behindDistance, MapBuilder.getWallRaycastParams())
	if hit then
		behindDistance = math.max(0, (hit.Position - targetFlat).Magnitude - 1.5)
	end
	local behind = targetFlat + dir * behindDistance

	Fx.burst(start, 2.5, ctx.color, 0.3)
	ctx.character:PivotTo(CFrame.lookAt(behind, targetFlat))
	Fx.burst(behind, 2.5, ctx.color, 0.3)
	CombatService.dealDamage(ctx.player, target, ctx.damage, { color = ctx.color, noCharge = ctx.isUlt })
end

-- Удар + урон со временем
function Kinds.dot(ctx)
	local ability = ctx.ability
	local target = closestTarget(ctx.player, ctx.root.Position, ability.range, ctx.dir)
	Fx.burst(ctx.root.Position + ctx.dir * 3, 2, ctx.color, 0.25)
	if not target then
		return
	end
	if CombatService.dealDamage(ctx.player, target, ctx.damage, { color = ctx.color, noCharge = ctx.isUlt }) <= 0 then
		return
	end

	local tickDamage = ctx.baseDamage * (ability.dotMult or 0.5)
	task.spawn(function()
		for _ = 1, ability.dotTicks or 3 do
			task.wait(ability.dotInterval or 1)
			if not refreshTarget(target) then
				break
			end
			Fx.burst(target.position, 1.5, ctx.color, 0.2)
			CombatService.dealDamage(ctx.player, target, tickDamage, { color = ctx.color })
		end
	end)
end

-- Ледяная стена перед героем
function Kinds.wall(ctx)
	local ability = ctx.ability
	local distance = math.min(ability.distance, clearDistance(ctx, ctx.dir, ability.distance))
	local center = ctx.root.Position + ctx.dir * distance
	local ground = MapBuilder.groundAt(center)

	local wall = Instance.new("Part")
	wall.Name = "IceWall"
	wall.Anchored = true
	wall.Size = Vector3.new(ability.width, ability.height, ability.thickness)
	wall.CFrame = CFrame.lookAt(ground + Vector3.new(0, ability.height / 2, 0), ground + Vector3.new(ctx.dir.X, ability.height / 2, ctx.dir.Z))
	wall.Material = Enum.Material.Ice
	wall.Color = ctx.color
	wall.Transparency = 0.25
	wall.Parent = Fx.getWallsFolder()
	Debris:AddItem(wall, ability.duration)

	Fx.burst(center, ability.width / 2, ctx.color, 0.3)
	hitAll(ctx, center, ability.width / 2, {
		color = ctx.color,
		noCharge = ctx.isUlt,
		onHit = function(target)
			if ability.slowFactor then
				CombatService.applySlow(target, ability.slowFactor, ability.slowDuration or 2)
			end
		end,
	})
end

-- Гроза: несколько ударов молний по области вокруг точки прицела
function Kinds.storm(ctx)
	local ability = ctx.ability
	local center = MapBuilder.groundAt(ctx.aimPoint)
	Fx.ring(center, ability.radius, ctx.color, ability.ticks * ability.interval)

	task.spawn(function()
		for _ = 1, ability.ticks do
			if not PlayerState.getCharacter(ctx.player) then
				break
			end
			for _ = 1, 3 do
				local offset = Vector3.new(math.random(-100, 100) / 100, 0, math.random(-100, 100) / 100) * ability.radius * 0.8
				Fx.lightning(center + offset + Vector3.new(0, 40, 0), center + offset, ctx.color)
			end
			hitAll(ctx, center + Vector3.new(0, 3, 0), ability.radius, { color = ctx.color, noCharge = true })
			task.wait(ability.interval)
		end
	end)
end

-- Серия ударов по одной цели
function Kinds.multi_hit(ctx)
	local ability = ctx.ability
	local target = closestTarget(ctx.player, ctx.root.Position, ability.range, ctx.dir)
	if not target then
		Net.notify(ctx.player, "Нет цели рядом", "warning")
		return false
	end
	task.spawn(function()
		for _ = 1, ability.hits do
			if not PlayerState.getCharacter(ctx.player) or not refreshTarget(target) then
				break
			end
			Fx.burst(target.position + Vector3.new(math.random(-10, 10) / 10, math.random(0, 20) / 10, 0), 1.8, ctx.color, 0.15)
			CombatService.dealDamage(ctx.player, target, ctx.damage, { color = ctx.color, noCharge = true })
			task.wait(ability.interval)
		end
	end)
end

-- Заморозка всех вокруг
function Kinds.freeze(ctx)
	local ability = ctx.ability
	local center = ctx.root.Position
	Fx.burst(center, ability.radius, ctx.color, 0.6)
	hitAll(ctx, center, ability.radius, {
		color = ctx.color,
		noCharge = true,
		onHit = function(target)
			CombatService.applyStun(target, ability.stunDuration or 2)
			Fx.burst(target.position, 3, ctx.color, ability.stunDuration or 2)
		end,
	})
end

local function useAbility(player, slot, targetPos)
	if type(slot) ~= "string" or not SLOTS[slot] then
		return
	end
	if targetPos ~= nil and not Validate.vector3(targetPos) then
		targetPos = nil
	end

	local character, root = PlayerState.getCharacter(player)
	if not character then
		return
	end
	if CombatService.isStunned(player) then
		return
	end

	local hero = S.HeroService.getHeroConfig(player)
	local baseDamage = S.HeroService.getDamage(player) -- с учётом прокачки
	local ability = getAbility(hero, slot)
	if not ability then
		return
	end
	local handler = Kinds[ability.kind]
	if not handler then
		warn("[CombatService] Нет обработчика для kind = " .. tostring(ability.kind))
		return
	end

	local t = now()
	local playerCooldowns = cooldowns[player]
	if not playerCooldowns then
		playerCooldowns = {}
		cooldowns[player] = playerCooldowns
	end
	if (playerCooldowns[slot] or 0) > t + 0.05 then
		return -- ещё на кулдауне (небольшой допуск на пинг)
	end

	local isUlt = slot == "ult"
	if isUlt and (ultCharge[player] or 0) < (ability.chargeRequired or 100) then
		return
	end

	-- Направление и точка прицела: клиент даёт только «куда целюсь»,
	-- дальность всегда ограничивает сервер
	local aim = targetPos or (root.Position + root.CFrame.LookVector * 10)
	local offset = flat(aim - root.Position)
	local dir = offset.Magnitude > 0.1 and offset.Unit or flat(root.CFrame.LookVector).Unit
	local maxRange = ability.range or ability.distance or ability.radius or 10
	local aimPoint = root.Position + dir * math.min(offset.Magnitude, maxRange)

	local ctx = {
		player = player,
		character = character,
		root = root,
		hero = hero,
		ability = ability,
		slot = slot,
		isUlt = isUlt,
		dir = dir,
		aimPoint = aimPoint,
		baseDamage = baseDamage,
		damage = baseDamage * (ability.damageMult or 1),
		color = ability.fxColor or hero.color,
	}

	local ok, result = pcall(handler, ctx)
	if not ok then
		warn("[CombatService] Ошибка способности " .. tostring(ability.id or slot) .. ": " .. tostring(result))
		return
	end
	if result == false then
		return -- не применилась: кулдаун не тратим
	end

	playerCooldowns[slot] = t + ability.cooldown
	player:SetAttribute("CD_" .. slot, t + ability.cooldown)
	if isUlt then
		ultCharge[player] = 0
		updateUltAttribute(player)
		Net.notify(player, ability.name .. "!", "success")
	end
end

function CombatService.init(services)
	S = services
end

function CombatService.start()
	Net.on("UseAbility", useAbility)

	-- Пересчёт скорости, когда кончаются замедление/оглушение
	task.spawn(function()
		while true do
			task.wait(0.1)
			for player in pairs(statuses) do
				refreshMovement(player)
			end
		end
	end)

	local function onPlayerAdded(player)
		player.CharacterAdded:Connect(function()
			statuses[player] = nil
		end)
	end
	Players.PlayerAdded:Connect(onPlayerAdded)
	for _, player in ipairs(Players:GetPlayers()) do
		onPlayerAdded(player)
	end

	-- Смена героя: пересчитываем процент заряда ульты под новый chargeRequired
	S.DataService.Loaded:Connect(function(player)
		ultCharge[player] = 0
		updateUltAttribute(player)
		player:GetAttributeChangedSignal("HeroId"):Connect(function()
			updateUltAttribute(player)
		end)
	end)

	Players.PlayerRemoving:Connect(function(player)
		cooldowns[player] = nil
		ultCharge[player] = nil
		statuses[player] = nil
	end)
end

return CombatService
