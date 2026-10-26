-- Клиентская копия данных игрока (только для отображения!).
-- Сервер присылает снимок через DataUpdated после каждого изменения.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Remotes = require(Shared.Remotes)
local Signal = require(Shared.Util.Signal)

local State = {}

State.data = nil
State.Changed = Signal.new()

function State.init()
	Remotes.get("DataUpdated").OnClientEvent:Connect(function(snapshot)
		if type(snapshot) == "table" then
			State.data = snapshot
			State.Changed:Fire(snapshot)
		end
	end)

	-- Если снимок уже был отправлен до подключения — запросим сами
	task.spawn(function()
		local ok, snapshot = pcall(function()
			return Remotes.get("GetData"):InvokeServer()
		end)
		if ok and type(snapshot) == "table" and State.data == nil then
			State.data = snapshot
			State.Changed:Fire(snapshot)
		end
	end)
end

-- Подписка + немедленный вызов, если данные уже есть
function State.onChange(callback)
	local connection = State.Changed:Connect(callback)
	if State.data then
		task.spawn(callback, State.data)
	end
	return connection
end

function State.computed()
	return (State.data and State.data.computed) or {}
end

return State
