-- Геймпассы (постоянные улучшения) и Developer Products (расходники).
-- Случайных товаров за Robux НЕТ: только конкретные петы и пакеты кристаллов.
-- TODO: вписать настоящие ID в Shared/AssetIds.luau.

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Economy = require(Shared.Config.Economy)
local AssetIds = require(Shared.AssetIds)
local Net = require(script.Parent.Parent.Util.Net)
local Validate = require(script.Parent.Parent.Util.Validate)
local DataService = require(script.Parent.DataService)

local ShopService = {}

local S
local ownedPasses = {} -- [player] = { [key] = true } — проверено через Roblox API

local function keyById(ids, id)
	for key, value in pairs(ids) do
		if value ~= 0 and value == id then
			return key
		end
	end
	return nil
end

function ShopService.hasPass(player, key)
	local owned = ownedPasses[player]
	if owned and owned[key] then
		return true
	end
	local data = DataService.get(player)
	return data ~= nil and data.gamepasses[key] == true
end

local function grantPass(player, key)
	local cfg = Economy.Shop.GamePasses[key]
	if not cfg then
		return
	end
	ownedPasses[player] = ownedPasses[player] or {}
	ownedPasses[player][key] = true
	local data = DataService.get(player)
	if data then
		data.gamepasses[key] = true
		DataService.update(player)
	end
	Net.notify(player, "Куплено: " .. cfg.name .. "!", "success")
end

local function grantProduct(player, key)
	local cfg = Economy.Shop.Products[key]
	if not cfg then
		return false
	end
	if cfg.crystals then
		S.CurrencyService.addCrystals(player, cfg.crystals)
	end
	if cfg.coins then
		S.CurrencyService.addCoins(player, cfg.coins)
	end
	if cfg.petId then
		S.PetService.grantPet(player, cfg.petId)
	end
	Net.notify(player, "Покупка получена: " .. cfg.name .. "!", "success")
	return true
end

local function checkOwnedPasses(player)
	ownedPasses[player] = ownedPasses[player] or {}
	for key, id in pairs(AssetIds.GamePasses) do
		if id ~= 0 then
			local ok, owns = pcall(function()
				return MarketplaceService:UserOwnsGamePassAsync(player.UserId, id)
			end)
			if ok and owns then
				ownedPasses[player][key] = true
			end
		end
	end
	if player.Parent then
		S.PetService.sanitizeEquipped(player)
		DataService.update(player)
	end
end

-- Обработка покупок Developer Products. Должна быть идемпотентной:
-- Roblox может вызвать её повторно для одной и той же покупки.
local function processReceipt(receipt)
	local player = Players:GetPlayerByUserId(receipt.PlayerId)
	if not player or not DataService.get(player) then
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end

	if DataService.hasPurchase(player, receipt.PurchaseId) then
		return Enum.ProductPurchaseDecision.PurchaseGranted
	end

	local key = keyById(AssetIds.Products, receipt.ProductId)
	if not key then
		warn("[ShopService] Неизвестный ProductId: " .. tostring(receipt.ProductId))
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end

	local ok, granted = pcall(grantProduct, player, key)
	if not ok or not granted then
		warn("[ShopService] Не удалось выдать товар " .. key .. ": " .. tostring(granted))
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end

	DataService.recordPurchase(player, receipt.PurchaseId)
	-- Сохраняем сразу. Если не вышло — Roblox повторит, а история покупок не даст выдать дважды
	if DataService.saveNow(player) then
		return Enum.ProductPurchaseDecision.PurchaseGranted
	end
	return Enum.ProductPurchaseDecision.NotProcessedYet
end

function ShopService.init(services)
	S = services
	DataService.Loaded:Connect(checkOwnedPasses)
	DataService.registerComputed(function(player)
		local passes = {}
		for key in pairs(Economy.Shop.GamePasses) do
			passes[key] = ShopService.hasPass(player, key)
		end
		return { ownedPasses = passes }
	end)
end

function ShopService.start()
	-- kind: "pass" | "product"
	Net.on("PromptPurchase", function(player, kind, key)
		if not Validate.string(kind, 16) or not Validate.string(key, 64) then
			return
		end

		local cfg, id
		if kind == "pass" then
			cfg = Economy.Shop.GamePasses[key]
			id = AssetIds.GamePasses[key]
		elseif kind == "product" then
			cfg = Economy.Shop.Products[key]
			id = AssetIds.Products[key]
		end
		if not cfg then
			return
		end

		if kind == "pass" and ShopService.hasPass(player, key) then
			Net.notify(player, "У тебя уже есть «" .. cfg.name .. "»")
			return
		end

		if not id or id == 0 then
			-- Товар ещё не создан в Creator Dashboard
			if RunService:IsStudio() and Economy.Shop.DEBUG_FREE_IN_STUDIO then
				if kind == "pass" then
					grantPass(player, key)
				else
					grantProduct(player, key)
				end
				Net.notify(player, "(Studio) Выдано бесплатно для теста", "warning")
			else
				Net.notify(player, "Этот товар пока недоступен", "error")
			end
			return
		end

		if kind == "pass" then
			MarketplaceService:PromptGamePassPurchase(player, id)
		else
			MarketplaceService:PromptProductPurchase(player, id)
		end
	end)

	MarketplaceService.PromptGamePassPurchaseFinished:Connect(function(player, passId, purchased)
		if not purchased then
			return
		end
		local key = keyById(AssetIds.GamePasses, passId)
		if key then
			grantPass(player, key)
		end
	end)

	MarketplaceService.ProcessReceipt = processReceipt

	Players.PlayerRemoving:Connect(function(player)
		ownedPasses[player] = nil
	end)
end

return ShopService
