-- Сохранение профиля игрока в DataStore.
--  * загрузка с повторами (retry с паузой),
--  * если загрузить не удалось — играем на временных данных и НЕ сохраняем
--    (чтобы не затереть настоящий прогресс пустым профилем),
--  * автосохранение раз в 60 секунд, сохранение при выходе и в BindToClose,
--  * версия профиля (dataVersion) + миграции + заполнение новых полей.
-- Клиент получает «снимок» данных через DataUpdated после каждого изменения.

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Remotes = require(Shared.Remotes)
local Signal = require(Shared.Util.Signal)
local Economy = require(Shared.Config.Economy)
local Heroes = require(Shared.Config.Heroes)
local Pets = require(Shared.Config.Pets)
local RateLimiter = require(script.Parent.Parent.Util.RateLimiter)

local DataService = {}

DataService.Loaded = Signal.new() -- (player, data)

local DATA_VERSION = 1
local STORE_NAME = "PlayerData_v1"
local AUTOSAVE_INTERVAL = 60
local MAX_RETRIES = 4
local MAX_PURCHASE_HISTORY = 50

local store = nil
local profiles = {} -- [player] = { data, canSave, dirty, saving }
local computedProviders = {}
local pushScheduled = {}

local function deepCopy(value)
	if type(value) ~= "table" then
		return value
	end
	local copy = {}
	for k, v in pairs(value) do
		copy[k] = deepCopy(v)
	end
	return copy
end

local function makeDefaultData()
	return {
		dataVersion = DATA_VERSION,
		coins = Economy.STARTING_COINS,
		crystals = Economy.STARTING_CRYSTALS,
		ownedHeroes = { [Heroes.DEFAULT_HERO] = true },
		selectedHero = Heroes.DEFAULT_HERO,
		highestLevelCleared = 0,
		currentWorld = 1, -- в каком мире-хабе появляется игрок
		heroUpgrades = {}, -- [heroId] = уровень прокачки
		ownedPets = {},
		equippedPets = {},
		petSlots = Pets.BASE_SLOTS,
		daily = { streak = 0, lastClaimDay = 0 },
		onlineRewardsClaimed = {},
		quests = {},
		stats = { bossKills = 0, duelWins = 0, duelLosses = 0 },
		gamepasses = {},
		purchaseHistory = {},
	}
end

-- Таблица-словарь (не массив) — в неё можно «доливать» поля по умолчанию
local function isDictionary(t)
	return type(t) == "table" and next(t) ~= nil and #t == 0
end

-- Добавляем недостающие поля (если в новой версии игры появились новые)
local function reconcile(data, template)
	for key, value in pairs(template) do
		if data[key] == nil then
			data[key] = deepCopy(value)
		elseif isDictionary(value) and type(data[key]) == "table" then
			reconcile(data[key], value)
		end
	end
end

-- Миграции между версиями профиля: MIGRATIONS[1] переводит v1 -> v2 и т.д.
local MIGRATIONS = {
	-- [1] = function(data) data.newField = 0 return data end,
}

local function migrate(data)
	local version = tonumber(data.dataVersion) or 1
	while version < DATA_VERSION do
		local migration = MIGRATIONS[version]
		if migration then
			data = migration(data) or data
		end
		version += 1
	end
	data.dataVersion = DATA_VERSION
	return data
end

-- Защита от битых значений
local function sanitize(data)
	local function num(value, default)
		if type(value) ~= "number" or value ~= value then
			return default
		end
		return value
	end
	data.coins = math.clamp(math.floor(num(data.coins, 0)), 0, Economy.MAX_CURRENCY)
	data.crystals = math.clamp(math.floor(num(data.crystals, 0)), 0, Economy.MAX_CURRENCY)
	data.highestLevelCleared = math.max(0, math.floor(num(data.highestLevelCleared, 0)))
	data.petSlots = math.clamp(math.floor(num(data.petSlots, Pets.BASE_SLOTS)), 1, Pets.MAX_SLOTS)
	if not Heroes.list[data.selectedHero] or not data.ownedHeroes[data.selectedHero] then
		data.selectedHero = Heroes.DEFAULT_HERO
	end
	data.ownedHeroes[Heroes.DEFAULT_HERO] = true
end

local function keyFor(player)
	return "player_" .. player.UserId
end

local function retry(label, fn)
	for attempt = 1, MAX_RETRIES do
		local ok, result = pcall(fn)
		if ok then
			return true, result
		end
		warn(string.format("[DataService] %s: попытка %d/%d не удалась: %s", label, attempt, MAX_RETRIES, tostring(result)))
		-- В Studio без доступа к API повторять бессмысленно
		if string.find(tostring(result), "403", 1, true) or string.find(tostring(result), "Studio", 1, true) then
			warn("[DataService] Нет доступа к DataStore (Studio). Работаем без сохранения.")
			store = nil
			return false, nil
		end
		if attempt < MAX_RETRIES then
			task.wait(attempt * 1.5)
		end
	end
	return false, nil
end

local function loadProfile(player)
	local data
	local canSave = false
	local loadFailed = false

	if store then
		local ok, stored = retry("загрузка " .. player.Name, function()
			return store:GetAsync(keyFor(player))
		end)
		if ok then
			canSave = true
			if type(stored) == "table" then
				data = stored
			end
		elseif store then
			loadFailed = true
		end
	end

	data = data or makeDefaultData()
	data = migrate(data)
	reconcile(data, makeDefaultData())
	sanitize(data)
	data.onlineRewardsClaimed = {} -- онлайн-награды каждую сессию заново

	if not player.Parent then
		return -- игрок вышел, пока грузились данные
	end

	profiles[player] = { data = data, canSave = canSave, dirty = false, saving = false }
	player:SetAttribute("DataLoaded", true)
	DataService.Loaded:Fire(player, data)
	DataService.push(player)

	if loadFailed then
		Remotes.get("Notify"):FireClient(
			player,
			"Не удалось загрузить сохранение. Прогресс этой сессии не сохранится — перезайди позже.",
			"error"
		)
	end
end

local function saveProfile(player, profile)
	if not store or not profile.canSave then
		return false
	end
	while profile.saving do
		task.wait(0.1)
	end
	profile.saving = true

	local snapshot = deepCopy(profile.data)
	snapshot.onlineRewardsClaimed = {}
	profile.dirty = false

	local ok = retry("сохранение " .. player.Name, function()
		store:UpdateAsync(keyFor(player), function()
			return snapshot
		end)
	end)

	if not ok then
		profile.dirty = true
	end
	profile.saving = false
	return ok
end

-- ===== Публичное API =====

-- Данные игрока (изменяемая таблица) или nil, если ещё не загружены
function DataService.get(player)
	local profile = profiles[player]
	return profile and profile.data or nil
end

-- Вызывать после любого изменения данных: отметит «к сохранению» и отправит клиенту
function DataService.update(player)
	local profile = profiles[player]
	if profile then
		profile.dirty = true
		DataService.push(player)
	end
end

-- Сохранить немедленно (для покупок за Robux). true = успешно сохранено
function DataService.saveNow(player)
	local profile = profiles[player]
	if not profile then
		return false
	end
	return saveProfile(player, profile)
end

-- Другие сервисы добавляют вычисляемые поля в снимок (слоты петов, таймеры и т.п.)
function DataService.registerComputed(provider)
	table.insert(computedProviders, provider)
end

function DataService.buildSnapshot(player)
	local profile = profiles[player]
	if not profile then
		return nil
	end
	local snapshot = {}
	for key, value in pairs(profile.data) do
		if key ~= "purchaseHistory" then
			snapshot[key] = value
		end
	end
	local computed = {}
	for _, provider in ipairs(computedProviders) do
		local ok, result = pcall(provider, player, profile.data)
		if ok and type(result) == "table" then
			for key, value in pairs(result) do
				computed[key] = value
			end
		elseif not ok then
			warn("[DataService] Ошибка computed-провайдера: " .. tostring(result))
		end
	end
	snapshot.computed = computed
	return snapshot
end

-- Отправка снимка клиенту (не чаще одного раза за кадр)
function DataService.push(player)
	if pushScheduled[player] then
		return
	end
	pushScheduled[player] = true
	task.defer(function()
		pushScheduled[player] = nil
		if profiles[player] and player.Parent then
			Remotes.get("DataUpdated"):FireClient(player, DataService.buildSnapshot(player))
		end
	end)
end

-- Запомнить обработанную покупку (защита от повторной выдачи)
function DataService.recordPurchase(player, purchaseId)
	local data = DataService.get(player)
	if not data then
		return
	end
	table.insert(data.purchaseHistory, purchaseId)
	while #data.purchaseHistory > MAX_PURCHASE_HISTORY do
		table.remove(data.purchaseHistory, 1)
	end
	DataService.update(player)
end

function DataService.hasPurchase(player, purchaseId)
	local data = DataService.get(player)
	return data ~= nil and table.find(data.purchaseHistory, purchaseId) ~= nil
end

function DataService.init() end

function DataService.start()
	local ok, result = pcall(function()
		return DataStoreService:GetDataStore(STORE_NAME)
	end)
	if ok then
		store = result
	else
		warn("[DataService] DataStore недоступен (в Studio включи Game Settings > Security > Enable Studio Access to API Services). Прогресс не сохраняется: " .. tostring(result))
	end

	Remotes.get("GetData").OnServerInvoke = function(player)
		if not RateLimiter.check(player, "GetData", 2, 5) then
			return nil
		end
		return DataService.buildSnapshot(player)
	end

	Players.PlayerAdded:Connect(loadProfile)
	for _, player in ipairs(Players:GetPlayers()) do
		task.spawn(loadProfile, player)
	end

	Players.PlayerRemoving:Connect(function(player)
		local profile = profiles[player]
		if not profile then
			return
		end
		-- Даём другим сервисам (дуэли, уровни) отработать выход в этом же кадре
		task.wait()
		saveProfile(player, profile)
		profiles[player] = nil
		pushScheduled[player] = nil
	end)

	-- Автосохранение
	task.spawn(function()
		while true do
			task.wait(AUTOSAVE_INTERVAL)
			for player, profile in pairs(profiles) do
				if profile.dirty then
					task.spawn(saveProfile, player, profile)
				end
			end
		end
	end)

	-- Сервер выключается: сохраняем всех параллельно
	game:BindToClose(function()
		if not store then
			return
		end
		local pending = 0
		for player, profile in pairs(profiles) do
			pending += 1
			task.spawn(function()
				saveProfile(player, profile)
				pending -= 1
			end)
		end
		local started = os.clock()
		while pending > 0 and os.clock() - started < 25 do
			task.wait(0.1)
		end
	end)
end

return DataService
