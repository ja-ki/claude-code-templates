-- Удержание: сундуки за время онлайн (5/15/30 мин, сбрасываются при выходе),
-- ежедневная серия из 7 дней и 3 ежедневных квеста.
-- Для теста включи Rewards.DEBUG = true (секунды вместо минут, «день» = минута).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Rewards = require(Shared.Config.Rewards)
local Worlds = require(Shared.Config.Worlds)
local Net = require(script.Parent.Parent.Util.Net)
local Validate = require(script.Parent.Parent.Util.Validate)
local DataService = require(script.Parent.DataService)

local RewardService = {}

local S
local rng = Random.new()
local sessionStart = {} -- [player] = серверное время входа

local function now()
	return workspace:GetServerTimeNow()
end

function RewardService.currentDay()
	return math.floor(os.time() / Rewards.dayLength())
end

-- Квесты сбрасываются, когда начинается новый день
local function ensureQuests(data)
	local day = RewardService.currentDay()
	local quests = data.quests
	if type(quests) ~= "table" or quests.day ~= day or type(quests.progress) ~= "table" or type(quests.claimed) ~= "table" then
		data.quests = { day = day, progress = {}, claimed = {} }
	end
	return data.quests
end

function RewardService.addQuestProgress(player, kind, amount)
	local data = DataService.get(player)
	if not data then
		return
	end
	local quests = ensureQuests(data)
	local changed = false
	for questId, cfg in pairs(Rewards.Quests) do
		if cfg.kind == kind and not quests.claimed[questId] then
			local current = quests.progress[questId] or 0
			if current < cfg.target then
				quests.progress[questId] = math.min(cfg.target, current + amount)
				changed = true
				if quests.progress[questId] >= cfg.target then
					Net.notify(player, "Квест выполнен: " .. cfg.name .. ". Забери награду!", "success")
				end
			end
		end
	end
	if changed then
		DataService.update(player)
	end
end

local function describe(coins, crystals)
	local text = string.format("+%d монет", coins)
	if crystals > 0 then
		text ..= string.format(", +%d кристаллов", crystals)
	end
	return text
end

-- Награды растут вместе с самым дальним открытым миром игрока
local function worldRewards(player)
	return Worlds.get(S.HeroService.getMaxWorld(player)).rewards
end

local function grant(player, reward)
	local mult = worldRewards(player)
	local coins, crystals = 0, 0
	if reward.coins and reward.coins > 0 then
		coins = S.CurrencyService.addCoins(player, reward.coins * mult.coins)
	end
	if reward.crystals and reward.crystals > 0 then
		crystals = S.CurrencyService.addCrystals(player, reward.crystals * mult.crystals)
	end
	return coins, crystals
end

local function nextDailyStreak(data, day)
	if data.daily.lastClaimDay == day - 1 then
		local streak = data.daily.streak + 1
		if streak > #Rewards.Daily then
			streak = 1
		end
		return streak
	end
	return 1
end

function RewardService.init(services)
	S = services

	DataService.Loaded:Connect(function(player, data)
		sessionStart[player] = now()
		ensureQuests(data)
		DataService.update(player)
	end)

	-- Квест «убей N врагов»
	services.EnemyService.EnemyKilled:Connect(function(_, killer)
		if killer and typeof(killer) == "Instance" and killer:IsA("Player") then
			RewardService.addQuestProgress(killer, "kill", 1)
		end
	end)

	DataService.registerComputed(function(player, data)
		local day = RewardService.currentDay()
		ensureQuests(data)
		local thresholds = {}
		for index in ipairs(Rewards.Online) do
			thresholds[index] = Rewards.onlineThreshold(index)
		end
		local claimedToday = data.daily.lastClaimDay == day
		return {
			sessionStart = sessionStart[player] or now(),
			onlineThresholds = thresholds,
			dailyAvailable = not claimedToday,
			dailyNextStreak = claimedToday and data.daily.streak or nextDailyStreak(data, day),
		}
	end)
end

function RewardService.start()
	Net.on("ClaimOnlineReward", function(player, index)
		if not Validate.integer(index, 1, #Rewards.Online) then
			return
		end
		local data = DataService.get(player)
		local key = tostring(index)
		if data.onlineRewardsClaimed[key] then
			return
		end
		local elapsed = now() - (sessionStart[player] or now())
		if elapsed < Rewards.onlineThreshold(index) then
			Net.notify(player, "Сундук ещё не готов", "warning")
			return
		end

		data.onlineRewardsClaimed[key] = true
		local tier = Rewards.Online[index]
		local coins = rng:NextInteger(tier.coins[1], tier.coins[2])
		-- Пет «кристаллы +%» повышает шанс кристаллов из сундука
		local chance = tier.crystalChance * (1 + S.PetService.getBoosts(player).crystals)
		local crystals = 0
		if rng:NextNumber() < chance then
			crystals = rng:NextInteger(tier.crystals[1], tier.crystals[2])
		end
		local gotCoins, gotCrystals = grant(player, { coins = coins, crystals = crystals })
		DataService.update(player)
		Net.notify(player, "Сундук открыт: " .. describe(gotCoins, gotCrystals), "success")
	end)

	Net.on("ClaimDaily", function(player)
		local data = DataService.get(player)
		local day = RewardService.currentDay()
		if data.daily.lastClaimDay == day then
			Net.notify(player, "Сегодняшняя награда уже получена. Приходи завтра!", "warning")
			return
		end
		local streak = nextDailyStreak(data, day)
		data.daily.streak = streak
		data.daily.lastClaimDay = day
		local coins, crystals = grant(player, Rewards.Daily[streak])
		DataService.update(player)
		Net.notify(player, string.format("День %d: %s", streak, describe(coins, crystals)), "success")
	end)

	Net.on("ClaimQuest", function(player, questId)
		if not Validate.string(questId, 32) then
			return
		end
		local cfg = Rewards.Quests[questId]
		if not cfg then
			return
		end
		local data = DataService.get(player)
		local quests = ensureQuests(data)
		if quests.claimed[questId] or (quests.progress[questId] or 0) < cfg.target then
			return
		end
		quests.claimed[questId] = true
		local coins, crystals = grant(player, cfg.reward)
		DataService.update(player)
		Net.notify(player, "Квест «" .. cfg.name .. "»: " .. describe(coins, crystals), "success")
	end)

	Players.PlayerRemoving:Connect(function(player)
		sessionStart[player] = nil
	end)
end

return RewardService
