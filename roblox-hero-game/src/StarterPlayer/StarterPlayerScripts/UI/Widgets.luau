-- Помощники для UI из кода (заглушка до настоящего UI, нарисованного в Studio).
-- Панели: одновременно открыта только одна.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Signal = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Util"):WaitForChild("Signal"))

local Widgets = {}

Widgets.FONT = Enum.Font.FredokaOne

Widgets.Colors = {
	background = Color3.fromRGB(28, 30, 46),
	panel = Color3.fromRGB(42, 46, 70),
	card = Color3.fromRGB(56, 62, 92),
	accent = Color3.fromRGB(255, 196, 0),
	text = Color3.new(1, 1, 1),
	muted = Color3.fromRGB(175, 180, 205),
	good = Color3.fromRGB(80, 200, 120),
	bad = Color3.fromRGB(230, 80, 80),
	warning = Color3.fromRGB(255, 170, 50),
	button = Color3.fromRGB(70, 110, 230),
	disabled = Color3.fromRGB(95, 95, 110),
}

Widgets.PanelOpened = Signal.new() -- (name)

local screenGui = nil
local panels = {}
local openPanelName = nil

function Widgets.getScreenGui()
	if screenGui and screenGui.Parent then
		return screenGui
	end
	local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
	screenGui = Instance.new("ScreenGui")
	screenGui.Name = "HeroGameUI"
	screenGui.ResetOnSpawn = false
	screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	screenGui.IgnoreGuiInset = false
	screenGui.Parent = playerGui
	return screenGui
end

-- Создать Instance со свойствами и детьми
function Widgets.new(className, props, children)
	local instance = Instance.new(className)
	local parent = nil
	for key, value in pairs(props or {}) do
		if key == "Parent" then
			parent = value
		else
			instance[key] = value
		end
	end
	for _, child in ipairs(children or {}) do
		child.Parent = instance
	end
	if parent then
		instance.Parent = parent
	end
	return instance
end

function Widgets.corner(parent, radius)
	return Widgets.new("UICorner", { CornerRadius = UDim.new(0, radius or 10), Parent = parent })
end

function Widgets.padding(parent, px)
	px = px or 8
	return Widgets.new("UIPadding", {
		PaddingTop = UDim.new(0, px),
		PaddingBottom = UDim.new(0, px),
		PaddingLeft = UDim.new(0, px),
		PaddingRight = UDim.new(0, px),
		Parent = parent,
	})
end

function Widgets.list(parent, spacing, direction)
	return Widgets.new("UIListLayout", {
		Padding = UDim.new(0, spacing or 6),
		FillDirection = direction or Enum.FillDirection.Vertical,
		SortOrder = Enum.SortOrder.LayoutOrder,
		Parent = parent,
	})
end

function Widgets.label(props)
	local defaults = {
		BackgroundTransparency = 1,
		Font = Widgets.FONT,
		TextColor3 = Widgets.Colors.text,
		TextSize = 18,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextWrapped = true,
		Size = UDim2.new(1, 0, 0, 24),
	}
	for key, value in pairs(props or {}) do
		defaults[key] = value
	end
	return Widgets.new("TextLabel", defaults)
end

function Widgets.button(text, onClick, props)
	local defaults = {
		Text = text,
		BackgroundColor3 = Widgets.Colors.button,
		Font = Widgets.FONT,
		TextColor3 = Widgets.Colors.text,
		TextSize = 18,
		AutoButtonColor = true,
		Size = UDim2.fromOffset(130, 36),
	}
	for key, value in pairs(props or {}) do
		defaults[key] = value
	end
	local button = Widgets.new("TextButton", defaults)
	Widgets.corner(button, 8)
	if onClick then
		button.Activated:Connect(onClick)
	end
	return button
end

-- Карточка: горизонтальный блок с текстом слева и кнопкой справа
function Widgets.card(parent, height, layoutOrder)
	local card = Widgets.new("Frame", {
		BackgroundColor3 = Widgets.Colors.card,
		Size = UDim2.new(1, 0, 0, height or 64),
		LayoutOrder = layoutOrder or 0,
		Parent = parent,
	})
	Widgets.corner(card, 10)
	Widgets.padding(card, 8)
	return card
end

function Widgets.sectionTitle(parent, text, layoutOrder)
	return Widgets.label({
		Text = text,
		TextSize = 22,
		TextColor3 = Widgets.Colors.accent,
		Size = UDim2.new(1, 0, 0, 30),
		LayoutOrder = layoutOrder or 0,
		Parent = parent,
	})
end

-- Удалить содержимое (кроме layout'ов)
function Widgets.clear(container)
	for _, child in ipairs(container:GetChildren()) do
		if not child:IsA("UIListLayout") and not child:IsA("UIPadding") and not child:IsA("UIGridLayout") then
			child:Destroy()
		end
	end
end

-- ===== Панели =====

function Widgets.createPanel(name, title)
	local gui = Widgets.getScreenGui()
	local frame = Widgets.new("Frame", {
		Name = "Panel_" .. name,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(0.62, 0.74),
		BackgroundColor3 = Widgets.Colors.panel,
		Visible = false,
		ZIndex = 5,
		Parent = gui,
	})
	Widgets.corner(frame, 14)
	Widgets.new("UISizeConstraint", { MaxSize = Vector2.new(680, 560), MinSize = Vector2.new(300, 260), Parent = frame })

	Widgets.label({
		Text = title,
		TextSize = 26,
		TextXAlignment = Enum.TextXAlignment.Center,
		Position = UDim2.fromOffset(0, 8),
		Size = UDim2.new(1, 0, 0, 32),
		ZIndex = 6,
		Parent = frame,
	})

	Widgets.button("✕", function()
		Widgets.closePanel()
	end, {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -8, 0, 8),
		Size = UDim2.fromOffset(36, 32),
		BackgroundColor3 = Widgets.Colors.bad,
		ZIndex = 6,
		Parent = frame,
	})

	local content = Widgets.new("ScrollingFrame", {
		Name = "Content",
		Position = UDim2.fromOffset(10, 48),
		Size = UDim2.new(1, -20, 1, -58),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 6,
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ZIndex = 6,
		Parent = frame,
	})
	Widgets.list(content, 8)
	Widgets.new("UIPadding", { PaddingRight = UDim.new(0, 10), Parent = content })

	panels[name] = frame
	return { frame = frame, content = content }
end

function Widgets.openPanel(name)
	for panelName, frame in pairs(panels) do
		frame.Visible = panelName == name
	end
	openPanelName = name
	Widgets.PanelOpened:Fire(name)
end

function Widgets.closePanel()
	for _, frame in pairs(panels) do
		frame.Visible = false
	end
	openPanelName = nil
	Widgets.PanelOpened:Fire(nil)
end

function Widgets.togglePanel(name)
	if openPanelName == name then
		Widgets.closePanel()
	else
		Widgets.openPanel(name)
	end
end

function Widgets.isOpen(name)
	return openPanelName == name
end

-- ===== Форматирование =====

function Widgets.formatNumber(n)
	n = math.floor(n or 0)
	if n >= 1e6 then
		return string.format("%.1fM", n / 1e6)
	elseif n >= 1e4 then
		return string.format("%.1fK", n / 1e3)
	end
	return tostring(n)
end

function Widgets.formatTime(seconds)
	seconds = math.max(0, math.floor(seconds))
	return string.format("%d:%02d", math.floor(seconds / 60), seconds % 60)
end

return Widgets
