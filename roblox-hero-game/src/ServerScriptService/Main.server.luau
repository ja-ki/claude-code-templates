-- Точка входа сервера: создаёт Remote'ы, карту-заглушку и запускает сервисы.
--
-- Карту (миры-хабы, порталы, ворота) строит WorldService в start().
--
-- Порядок: require всех сервисов -> init(Services) у каждого -> start() у каждого.
-- В init сервисы только запоминают друг друга и подписываются на сигналы,
-- в start — подключают Remote'ы и запускают циклы. DataService стартует
-- последним, чтобы все подписки на DataService.Loaded уже существовали.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local StarterPlayer = game:GetService("StarterPlayer")

local Remotes = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Remotes"))
Remotes.setupServer()

-- Персонажи — простые «болванки» без одежды игрока; цвет задаёт HeroService
StarterPlayer.LoadCharacterAppearance = false
Players.RespawnTime = 3

local SERVICE_ORDER = {
	"DataService",
	"CurrencyService",
	"ShopService",
	"HeroService",
	"WorldService",
	"CombatService",
	"EnemyService",
	"BossService",
	"LevelService",
	"DuelService",
	"WorldBossService",
	"PetService",
	"RewardService",
}

local servicesFolder = script.Parent:WaitForChild("Services")
local Services = {}

for _, name in ipairs(SERVICE_ORDER) do
	Services[name] = require(servicesFolder:WaitForChild(name))
end

for _, name in ipairs(SERVICE_ORDER) do
	local service = Services[name]
	if service.init then
		service.init(Services)
	end
end

for _, name in ipairs(SERVICE_ORDER) do
	local service = Services[name]
	if name ~= "DataService" and service.start then
		local ok, err = pcall(service.start)
		if not ok then
			warn(string.format("[Main] %s.start() упал: %s", name, tostring(err)))
		end
	end
end

Services.DataService.start()

print("[Main] Сервер запущен, сервисов: " .. #SERVICE_ORDER)
