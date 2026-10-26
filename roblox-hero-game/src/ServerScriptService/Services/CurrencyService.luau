-- Монеты и кристаллы. Меняются ТОЛЬКО здесь и только на сервере.
-- opts.boosted = true — применить бусты петов и геймпасса x2 (только фарм/PvE).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Economy = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"):WaitForChild("Economy"))
local Validate = require(script.Parent.Parent.Util.Validate)
local DataService = require(script.Parent.DataService)

local CurrencyService = {}

local S

function CurrencyService.init(services)
	S = services
end

function CurrencyService.getMultiplier(player, currency)
	local boosts = S.PetService.getBoosts(player)
	local multiplier = 1
	if currency == "coins" then
		multiplier += boosts.coins or 0
		if S.ShopService.hasPass(player, "DoubleCoins") then
			multiplier *= Economy.Shop.GamePasses.DoubleCoins.coinMultiplier
		end
	elseif currency == "crystals" then
		multiplier += boosts.crystals or 0
	end
	return multiplier
end

local function add(player, field, currency, amount, opts)
	if not Validate.number(amount) or amount <= 0 then
		return 0
	end
	local data = DataService.get(player)
	if not data then
		return 0
	end
	if opts and opts.boosted then
		amount *= CurrencyService.getMultiplier(player, currency)
	end
	amount = math.max(1, math.floor(amount + 0.5))
	local before = data[field]
	data[field] = math.min(Economy.MAX_CURRENCY, before + amount)
	DataService.update(player)
	return data[field] - before
end

local function spend(player, field, amount)
	if not Validate.number(amount) or amount < 0 then
		return false
	end
	local data = DataService.get(player)
	if not data then
		return false
	end
	amount = math.floor(amount)
	if data[field] < amount then
		return false
	end
	data[field] -= amount
	DataService.update(player)
	return true
end

-- Возвращают фактически начисленное количество
function CurrencyService.addCoins(player, amount, opts)
	return add(player, "coins", "coins", amount, opts)
end

function CurrencyService.addCrystals(player, amount, opts)
	return add(player, "crystals", "crystals", amount, opts)
end

-- true = хватило и списали
function CurrencyService.spendCoins(player, amount)
	return spend(player, "coins", amount)
end

function CurrencyService.spendCrystals(player, amount)
	return spend(player, "crystals", amount)
end

function CurrencyService.getCoins(player)
	local data = DataService.get(player)
	return data and data.coins or 0
end

function CurrencyService.getCrystals(player)
	local data = DataService.get(player)
	return data and data.crystals or 0
end

return CurrencyService
