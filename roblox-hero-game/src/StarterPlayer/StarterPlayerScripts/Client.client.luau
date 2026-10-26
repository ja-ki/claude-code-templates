-- Точка входа клиента: поднимает State и UI-контроллеры.
-- Клиент только показывает данные и отправляет намерения на сервер.

local UI = script.Parent:WaitForChild("UI")

local State = require(UI:WaitForChild("State"))
State.init()

-- HudController первым: остальные добавляют в него кнопки меню
local CONTROLLERS = {
	"HudController",
	"HeroShopController",
	"LevelSelectController",
	"PetController",
	"DuelController",
	"RewardsController",
	"MapController",
}

for _, name in ipairs(CONTROLLERS) do
	local ok, err = pcall(function()
		require(UI:WaitForChild(name)).init()
	end)
	if not ok then
		warn(string.format("[Client] %s не запустился: %s", name, tostring(err)))
	end
end
