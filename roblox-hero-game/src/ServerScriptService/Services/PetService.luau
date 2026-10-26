-- Петы: яйца за кристаллы, инвентарь, экипировка, бусты на фарм.
-- Бусты отключаются в дуэлях. Пет «следует» за игроком на клиенте
-- (PetController рисует его по атрибуту EquippedPets) — это чистая косметика.

local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Pets = require(Shared.Config.Pets)
local Economy = require(Shared.Config.Economy)
local Worlds = require(Shared.Config.Worlds)
local Net = require(script.Parent.Parent.Util.Net)
local Validate = require(script.Parent.Parent.Util.Validate)
local PlayerState = require(script.Parent.Parent.Util.PlayerState)
local DataService = require(script.Parent.DataService)

local PetService = {}

local S
local rng = Random.new()

local function findOwned(data, uid)
	for index, pet in ipairs(data.ownedPets) do
		if pet.uid == uid then
			return pet, index
		end
	end
	return nil, nil
end

function PetService.getEffectiveSlots(player)
	local data = DataService.get(player)
	if not data then
		return Pets.BASE_SLOTS
	end
	local slots = data.petSlots or Pets.BASE_SLOTS
	if S.ShopService.hasPass(player, "ExtraPetSlot") then
		slots += Economy.Shop.GamePasses.ExtraPetSlot.extraSlots
	end
	if data.highestLevelCleared >= Pets.SLOT_UNLOCK_LEVEL then
		slots += 1
	end
	return math.min(slots, Pets.MAX_SLOTS)
end

local function refreshAttribute(player)
	local data = DataService.get(player)
	if not data then
		return
	end
	local ids = {}
	for _, uid in ipairs(data.equippedPets) do
		local pet = findOwned(data, uid)
		if pet then
			table.insert(ids, pet.id)
		end
	end
	player:SetAttribute("EquippedPets", table.concat(ids, ","))
end

-- Убираем несуществующих петов и лишних (если слотов стало меньше).
-- Вызывается из ShopService после проверки геймпассов (от них зависят слоты).
function PetService.sanitizeEquipped(player)
	local data = DataService.get(player)
	if not data then
		return
	end
	local slots = PetService.getEffectiveSlots(player)
	local valid = {}
	for _, uid in ipairs(data.equippedPets) do
		local pet = findOwned(data, uid)
		if pet and Pets.list[pet.id] and #valid < slots and not table.find(valid, uid) then
			table.insert(valid, uid)
		end
	end
	data.equippedPets = valid
	refreshAttribute(player)
end

-- Бусты от надетых петов. В дуэли — всегда ноль.
function PetService.getBoosts(player)
	local boosts = { coins = 0, crystals = 0, xp = 0 }
	if PlayerState.get(player) == "Duel" then
		return boosts
	end
	local data = DataService.get(player)
	if not data then
		return boosts
	end
	for _, uid in ipairs(data.equippedPets) do
		local pet = findOwned(data, uid)
		local cfg = pet and Pets.list[pet.id]
		if cfg then
			for key, value in pairs(cfg.boosts) do
				boosts[key] = (boosts[key] or 0) + value
			end
		end
	end
	return boosts
end

-- Выдать конкретного пета (яйцо или покупка за Robux)
function PetService.grantPet(player, petId)
	local data = DataService.get(player)
	if not data or not Pets.list[petId] then
		return nil
	end
	local pet = { id = petId, uid = HttpService:GenerateGUID(false) }
	table.insert(data.ownedPets, pet)
	-- Есть свободный слот — сразу надеваем
	if #data.equippedPets < PetService.getEffectiveSlots(player) then
		table.insert(data.equippedPets, pet.uid)
	end
	refreshAttribute(player)
	DataService.update(player)
	return pet
end

local function rollEgg(egg)
	local total = 0
	for _, entry in ipairs(egg.pool) do
		total += entry.chance
	end
	local roll = rng:NextNumber(0, total)
	local accumulated = 0
	for _, entry in ipairs(egg.pool) do
		accumulated += entry.chance
		if roll <= accumulated then
			return entry.id
		end
	end
	return egg.pool[#egg.pool].id
end

function PetService.init(services)
	S = services
	DataService.registerComputed(function(player)
		return {
			petSlots = PetService.getEffectiveSlots(player),
			boosts = PetService.getBoosts(player),
		}
	end)
end

function PetService.start()
	Net.on("OpenEgg", function(player, eggId)
		if not Validate.string(eggId, 32) then
			return
		end
		local egg = Pets.Eggs[eggId]
		if not egg then
			return
		end
		local data = DataService.get(player)
		local eggWorld = egg.world or 1
		if not Worlds.isUnlocked(eggWorld, data.highestLevelCleared) then
			Net.notify(player, string.format("%s откроется в мире %d: %s", egg.name, eggWorld, Worlds.get(eggWorld).name), "error")
			return
		end
		if #data.ownedPets >= Pets.MAX_INVENTORY then
			Net.notify(player, "Инвентарь петов полон", "error")
			return
		end

		local paid
		if egg.currency == "crystals" then
			paid = S.CurrencyService.spendCrystals(player, egg.price)
		else
			paid = S.CurrencyService.spendCoins(player, egg.price)
		end
		if not paid then
			Net.notify(player, egg.currency == "crystals" and "Не хватает кристаллов" or "Не хватает монет", "error")
			return
		end

		local petId = rollEgg(egg)
		local pet = PetService.grantPet(player, petId)
		Net.fire("EggResult", player, { eggId = eggId, petId = petId, uid = pet and pet.uid })
	end)

	Net.on("EquipPet", function(player, uid)
		if not Validate.string(uid, 64) then
			return
		end
		local data = DataService.get(player)
		if not findOwned(data, uid) or table.find(data.equippedPets, uid) then
			return
		end
		if #data.equippedPets >= PetService.getEffectiveSlots(player) then
			Net.notify(player, "Все слоты заняты — сними другого пета", "error")
			return
		end
		table.insert(data.equippedPets, uid)
		refreshAttribute(player)
		DataService.update(player)
	end)

	Net.on("UnequipPet", function(player, uid)
		if not Validate.string(uid, 64) then
			return
		end
		local data = DataService.get(player)
		local index = table.find(data.equippedPets, uid)
		if index then
			table.remove(data.equippedPets, index)
			refreshAttribute(player)
			DataService.update(player)
		end
	end)
end

return PetService
