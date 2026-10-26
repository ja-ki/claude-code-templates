-- Обёртка над Remote'ами для сервисов:
--  * rate limit на каждый Remote,
--  * обработчик вызывается только когда данные игрока загружены,
--  * ошибки в обработчике логируются и не ломают сервер.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")

local Remotes = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Remotes"))
local RateLimiter = require(script.Parent.RateLimiter)
local DataService = require(script.Parent.Parent.Services.DataService)

local Net = {}

local function logError(name, player, err)
	warn(string.format("[Net] Ошибка в обработчике %s (игрок %s): %s", name, player.Name, tostring(err)))
end

-- handler(player, ...) для RemoteEvent; для RemoteFunction его результат вернётся клиенту
function Net.on(name, handler)
	local def = Remotes.Definitions[name]
	assert(def, "Неизвестный Remote: " .. tostring(name))
	local remote = Remotes.get(name)

	if def.kind == "Event" then
		remote.OnServerEvent:Connect(function(player, ...)
			if not RateLimiter.check(player, name, def.rate, def.burst) then
				return
			end
			if not DataService.get(player) then
				return
			end
			local ok, err = pcall(handler, player, ...)
			if not ok then
				logError(name, player, err)
			end
		end)
	else
		remote.OnServerInvoke = function(player, ...)
			if not RateLimiter.check(player, name, def.rate, def.burst) then
				return nil
			end
			if not DataService.get(player) then
				return nil
			end
			local results = table.pack(pcall(handler, player, ...))
			if not results[1] then
				logError(name, player, results[2])
				return nil
			end
			return table.unpack(results, 2, results.n)
		end
	end
end

function Net.fire(name, player, ...)
	if player and player.Parent then
		Remotes.get(name):FireClient(player, ...)
	end
end

function Net.fireAll(name, ...)
	Remotes.get(name):FireAllClients(...)
end

-- kind: "info" | "success" | "warning" | "error"
function Net.notify(player, text, kind)
	Net.fire("Notify", player, text, kind or "info")
end

function Net.notifyAll(text, kind)
	for _, player in ipairs(Players:GetPlayers()) do
		Net.notify(player, text, kind)
	end
end

return Net
