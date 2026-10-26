-- Герои: владение, покупка, выбор активного героя, внешний вид-заглушка
-- (цветной персонаж + неоновый значок + табличка с именем), HP и скорость.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Heroes = require(Shared.Config.Heroes)
local Rarities = require(Shared.Config.Rarities)
local Net = require(script.Parent.Parent.Util.Net)
local Validate = require(script.Parent.Parent.Util.Validate)
local PlayerState = require(script.Parent.Parent.Util.PlayerState)
local DataService = require(script.Parent.DataService)

local HeroService = {}

local S

function HeroService.getHeroId(player)
	local data = DataService.get(player)
	local heroId = data and data.selectedHero
	if heroId and Heroes.list[heroId] then
		return heroId
	end
	return Heroes.DEFAULT_HERO
end

function HeroService.getHeroConfig(player)
	return Heroes.list[HeroService.getHeroId(player)]
end

function HeroService.getBaseSpeed(player)
	return HeroService.getHeroConfig(player).speed
end

-- Лечение на долю от макс. HP (1 = полностью)
function HeroService.heal(player, fraction)
	local _, _, humanoid = PlayerState.getCharacter(player)
	if humanoid then
		humanoid.Health = math.min(humanoid.MaxHealth, humanoid.Health + humanoid.MaxHealth * fraction)
	end
end

function HeroService.healFull(player)
	HeroService.heal(player, 1)
end

-- Внешний вид-заглушка. Настоящие модели героев подставляются позже в Studio.
local function paintCharacter(character, hero)
	local bodyColors = character:FindFirstChildOfClass("BodyColors")
	if not bodyColors then
		bodyColors = Instance.new("BodyColors")
		bodyColors.Parent = character
	end
	bodyColors.HeadColor3 = Color3.fromRGB(255, 220, 180)
	bodyColors.TorsoColor3 = hero.color
	bodyColors.LeftArmColor3 = hero.color
	bodyColors.RightArmColor3 = hero.color
	bodyColors.LeftLegColor3 = hero.accentColor
	bodyColors.RightLegColor3 = hero.accentColor

	-- Неоновый значок героя на груди
	local torso = character:FindFirstChild("UpperTorso") or character:FindFirstChild("Torso")
	local oldEmblem = character:FindFirstChild("HeroEmblem")
	if oldEmblem then
		oldEmblem:Destroy()
	end
	if torso and torso:IsA("BasePart") then
		local emblem = Instance.new("Part")
		emblem.Name = "HeroEmblem"
		emblem.Size = Vector3.new(1, 1, 0.2)
		emblem.Material = Enum.Material.Neon
		emblem.Color = hero.accentColor
		emblem.CanCollide = false
		emblem.CanQuery = false
		emblem.CanTouch = false
		emblem.Massless = true
		emblem.CFrame = torso.CFrame * CFrame.new(0, 0.2, -torso.Size.Z / 2 - 0.1)
		local weld = Instance.new("WeldConstraint")
		weld.Part0 = torso
		weld.Part1 = emblem
		weld.Parent = emblem
		emblem.Parent = character
	end

	-- Табличка с именем героя над головой
	local head = character:FindFirstChild("Head")
	if head then
		local tag = head:FindFirstChild("HeroTag")
		if not tag then
			tag = Instance.new("BillboardGui")
			tag.Name = "HeroTag"
			tag.Size = UDim2.fromOffset(160, 26)
			tag.StudsOffset = Vector3.new(0, 2.6, 0)
			tag.MaxDistance = 80
			tag.Parent = head
			local label = Instance.new("TextLabel")
			label.Name = "Label"
			label.BackgroundTransparency = 1
			label.Size = UDim2.fromScale(1, 1)
			label.Font = Enum.Font.FredokaOne
			label.TextScaled = true
			label.TextStrokeTransparency = 0.3
			label.Parent = tag
		end
		tag.Label.Text = hero.name
		tag.Label.TextColor3 = Rarities.get(hero.rarity).color
	end
end

function HeroService.applyHero(player, character)
	character = character or player.Character
	if not character then
		return
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid") or character:WaitForChild("Humanoid", 5)
	if not humanoid or humanoid.Health <= 0 then
		return
	end
	local hero = HeroService.getHeroConfig(player)

	humanoid.BreakJointsOnDeath = false -- «нокаут»: персонаж падает, но не разваливается
	humanoid.MaxHealth = hero.hp
	humanoid.Health = hero.hp
	humanoid.WalkSpeed = hero.speed
	character:SetAttribute("HeroId", hero.id)
	player:SetAttribute("HeroId", hero.id)

	paintCharacter(character, hero)
end

local function onCharacterAdded(player, character)
	-- Новый персонаж всегда появляется в лобби
	PlayerState.set(player, "Lobby")

	-- Отключаем стандартную регенерацию: HP восстанавливают только игровые системы
	local function removeRegen(child)
		if child.Name == "Health" and child:IsA("Script") then
			child:Destroy()
		end
	end
	for _, child in ipairs(character:GetChildren()) do
		removeRegen(child)
	end
	character.ChildAdded:Connect(removeRegen)

	HeroService.applyHero(player, character)
end

local function onPlayerAdded(player)
	PlayerState.set(player, "Lobby")
	player.CharacterAdded:Connect(function(character)
		onCharacterAdded(player, character)
	end)
	if player.Character then
		task.spawn(onCharacterAdded, player, player.Character)
	end
end

function HeroService.init(services)
	S = services
	-- Данные загрузились позже спавна — применяем выбранного героя
	DataService.Loaded:Connect(function(player)
		HeroService.applyHero(player)
	end)
end

function HeroService.start()
	Net.on("BuyHero", function(player, heroId)
		if not Validate.string(heroId, 32) then
			return
		end
		local hero = Heroes.list[heroId]
		if not hero then
			return
		end
		local data = DataService.get(player)
		if data.ownedHeroes[heroId] then
			Net.notify(player, "Этот герой уже твой!")
			return
		end
		if not S.CurrencyService.spendCoins(player, hero.price) then
			Net.notify(player, "Не хватает монет", "error")
			return
		end
		data.ownedHeroes[heroId] = true
		DataService.update(player)
		Net.notify(player, "Новый герой: " .. hero.name .. "!", "success")
	end)

	Net.on("SelectHero", function(player, heroId)
		if not Validate.string(heroId, 32) or not Heroes.list[heroId] then
			return
		end
		local data = DataService.get(player)
		if not data.ownedHeroes[heroId] then
			Net.notify(player, "Сначала купи этого героя", "error")
			return
		end
		if PlayerState.get(player) ~= "Lobby" then
			Net.notify(player, "Сменить героя можно только в лобби", "error")
			return
		end
		data.selectedHero = heroId
		DataService.update(player)
		HeroService.applyHero(player)
		Net.notify(player, "Выбран герой: " .. Heroes.list[heroId].name, "success")
	end)

	Players.PlayerAdded:Connect(onPlayerAdded)
	for _, player in ipairs(Players:GetPlayers()) do
		onPlayerAdded(player)
	end
end

return HeroService
