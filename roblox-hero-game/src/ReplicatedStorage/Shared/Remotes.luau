-- Описание всех RemoteEvent/RemoteFunction.
-- Сервер создаёт их (Remotes.setupServer), клиент получает через Remotes.get.
-- rate / burst — лимит запросов от одного игрока: в среднем rate в секунду,
-- но не больше burst подряд (token bucket, см. Util/RateLimiter на сервере).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Remotes = {}

local FOLDER_NAME = "Remotes"

Remotes.Definitions = {
	-- ===== Клиент -> сервер (только НАМЕРЕНИЯ, сервер всё проверяет) =====
	BuyHero = { kind = "Event", rate = 1, burst = 3 }, -- (heroId)
	SelectHero = { kind = "Event", rate = 2, burst = 4 }, -- (heroId)
	UpgradeHero = { kind = "Event", rate = 3, burst = 6 }, -- (heroId)
	TravelToWorld = { kind = "Event", rate = 1, burst = 2 }, -- (worldId)
	UseAbility = { kind = "Event", rate = 12, burst = 20 }, -- (slot, targetPos)
	StartLevel = { kind = "Event", rate = 1, burst = 2 }, -- (level)
	LeaveLevel = { kind = "Event", rate = 1, burst = 2 }, -- ()
	DuelInvite = { kind = "Event", rate = 0.5, burst = 3 }, -- (userId | name)
	DuelRespond = { kind = "Event", rate = 2, burst = 4 }, -- (inviterUserId, accept)
	JoinWorldBoss = { kind = "Event", rate = 1, burst = 2 }, -- ()
	LeaveWorldBoss = { kind = "Event", rate = 1, burst = 2 }, -- ()
	OpenEgg = { kind = "Event", rate = 1, burst = 3 }, -- (eggId)
	EquipPet = { kind = "Event", rate = 3, burst = 6 }, -- (uid)
	UnequipPet = { kind = "Event", rate = 3, burst = 6 }, -- (uid)
	ClaimOnlineReward = { kind = "Event", rate = 1, burst = 3 }, -- (index)
	ClaimDaily = { kind = "Event", rate = 1, burst = 2 }, -- ()
	ClaimQuest = { kind = "Event", rate = 1, burst = 3 }, -- (questId)
	PromptPurchase = { kind = "Event", rate = 1, burst = 3 }, -- (kind, key)

	-- ===== Сервер -> клиент =====
	DataUpdated = { kind = "Event" }, -- (snapshot)
	Notify = { kind = "Event" }, -- (text, kind)
	LevelState = { kind = "Event" }, -- (payload)
	DuelInviteReceived = { kind = "Event" }, -- (inviterUserId, inviterName, timeout)
	DuelState = { kind = "Event" }, -- (payload)
	WorldBossState = { kind = "Event" }, -- (payload)
	EggResult = { kind = "Event" }, -- (payload)
	OpenPanel = { kind = "Event" }, -- (panelName) — подошёл к стойке в хабе

	-- ===== Функции =====
	GetData = { kind = "Function", rate = 2, burst = 5 }, -- () -> snapshot
}

-- Вызывается один раз на сервере до запуска сервисов
function Remotes.setupServer()
	assert(RunService:IsServer(), "Remotes.setupServer вызывается только на сервере")
	local folder = ReplicatedStorage:FindFirstChild(FOLDER_NAME)
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = FOLDER_NAME
		folder.Parent = ReplicatedStorage
	end
	for name, def in pairs(Remotes.Definitions) do
		if not folder:FindFirstChild(name) then
			local remote = Instance.new(def.kind == "Function" and "RemoteFunction" or "RemoteEvent")
			remote.Name = name
			remote.Parent = folder
		end
	end
end

local cache = {}

function Remotes.get(name)
	local cached = cache[name]
	if cached then
		return cached
	end
	assert(Remotes.Definitions[name], "Неизвестный Remote: " .. tostring(name))
	local folder = ReplicatedStorage:WaitForChild(FOLDER_NAME)
	local remote = folder:WaitForChild(name)
	cache[name] = remote
	return remote
end

return Remotes
