-- Карта на клиенте: у каждого игрока свой прогресс, поэтому порталы уровней
-- и ворота миров перекрашиваются ЛОКАЛЬНО (изменения видит только он):
--   🔒 закрыто — серое, ▶ доступно — цвет мира, ✅ пройдено — зелёное.
-- Ещё: открывает окна, когда игрок подходит к стойке в хабе (OpenPanel),
-- и показывает название текущего мира.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Remotes = require(Shared.Remotes)
local Levels = require(Shared.Config.Levels)
local Worlds = require(Shared.Config.Worlds)
local Widgets = require(script.Parent.Widgets)
local State = require(script.Parent.State)

local MapController = {}

local LOCKED_COLOR = Color3.fromRGB(110, 110, 120)
local CLEARED_COLOR = Color3.fromRGB(90, 220, 120)
local BOSS_COLOR = Color3.fromRGB(255, 70, 70)

local worldLabel
local original = {} -- [part] = исходный цвет

local function setSign(part, text, color)
	local sign = part:FindFirstChild("Sign")
	local label = sign and sign:FindFirstChild("Label")
	if label then
		label.Text = text
		label.TextColor3 = color
	end
end

local function setPrompt(part, actionText)
	local prompt = part:FindFirstChild("Prompt")
	if prompt and prompt:IsA("ProximityPrompt") then
		prompt.ActionText = actionText
	end
end

local function styleLevelPortal(part)
	local data = State.data
	local level = part:GetAttribute("LevelIndex")
	local cfg = level and Levels.list[level]
	if not data or not cfg then
		return
	end
	original[part] = original[part] or part.Color
	local isFinal = part:GetAttribute("IsFinal") == true
	local title = string.format("%sУровень %d: %s", isFinal and "👑 " or "", level, cfg.name)

	if level <= data.highestLevelCleared then
		part.Color = CLEARED_COLOR
		part.Transparency = 0.45
		setSign(part, "✅ " .. title, CLEARED_COLOR)
		setPrompt(part, "Пройти снова")
	elseif level == data.highestLevelCleared + 1 then
		part.Color = original[part]
		part.Transparency = 0.25
		setSign(part, "▶ " .. title, isFinal and BOSS_COLOR or original[part])
		setPrompt(part, "Начать уровень")
	else
		part.Color = LOCKED_COLOR
		part.Transparency = 0.6
		setSign(part, "🔒 " .. title, LOCKED_COLOR)
		setPrompt(part, "Закрыто")
	end
end

local function styleGate(part)
	local data = State.data
	local targetId = part:GetAttribute("TargetWorld")
	local target = targetId and Worlds.get(targetId)
	if not data or not target then
		return
	end
	original[part] = original[part] or part.Color
	local title = string.format("🌍 Мир %d: %s", targetId, target.name)
	if Worlds.isUnlocked(targetId, data.highestLevelCleared) then
		part.Color = original[part]
		part.Transparency = 0.2
		setSign(part, title, target.theme.accent)
		setPrompt(part, "Перейти")
	else
		part.Color = LOCKED_COLOR
		part.Transparency = 0.6
		local required = part:GetAttribute("RequiredLevel") or Worlds.lastLevel(targetId - 1)
		setSign(part, string.format("🔒 %s\nПобеди босса уровня %d", title, required), LOCKED_COLOR)
		setPrompt(part, "Закрыто")
	end
end

local function restyleAll()
	for _, part in ipairs(CollectionService:GetTagged("LevelPortal")) do
		styleLevelPortal(part)
	end
	for _, part in ipairs(CollectionService:GetTagged("WorldGate")) do
		styleGate(part)
	end
	local computed = State.computed()
	local world = Worlds.get(computed.currentWorld or 1)
	if worldLabel and world then
		worldLabel.Text = string.format("🌍 Мир %d: %s", world.id, world.name)
		worldLabel.TextColor3 = world.theme.accent
	end
end

function MapController.init()
	worldLabel = Widgets.label({
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 12, 1, -12),
		Size = UDim2.fromOffset(320, 28),
		TextSize = 20,
		TextStrokeTransparency = 0.3,
		Text = "",
		Parent = Widgets.getScreenGui(),
	})

	State.onChange(restyleAll)
	-- При StreamingEnabled части карты подгружаются позже
	CollectionService:GetInstanceAddedSignal("LevelPortal"):Connect(styleLevelPortal)
	CollectionService:GetInstanceAddedSignal("WorldGate"):Connect(styleGate)
	CollectionService:GetInstanceRemovedSignal("LevelPortal"):Connect(function(part)
		original[part] = nil
	end)
	CollectionService:GetInstanceRemovedSignal("WorldGate"):Connect(function(part)
		original[part] = nil
	end)

	Remotes.get("OpenPanel").OnClientEvent:Connect(function(panelName)
		if type(panelName) == "string" then
			Widgets.openPanel(panelName)
		end
	end)
end

return MapController
