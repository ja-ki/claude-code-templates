-- Мультяшные эффекты из Part'ов (заглушки вместо частиц и анимаций).
-- Создаются на сервере, поэтому их видят все игроки. Без крови и жестокости.

local TweenService = game:GetService("TweenService")
local Debris = game:GetService("Debris")

local Fx = {}

local function getFolder(name)
	local folder = workspace:FindFirstChild(name)
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = name
		folder.Parent = workspace
	end
	return folder
end

function Fx.getFolder()
	return getFolder("Fx")
end

-- Ледяные стены лежат отдельно: они блокируют врагов и рывки
function Fx.getWallsFolder()
	return getFolder("IceWalls")
end

local function newPart(props)
	local part = Instance.new("Part")
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Material = Enum.Material.Neon
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	for key, value in pairs(props) do
		part[key] = value
	end
	part.Parent = Fx.getFolder()
	return part
end

local function fadeOut(part, duration, goal)
	goal = goal or {}
	goal.Transparency = 1
	TweenService:Create(part, TweenInfo.new(duration, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), goal):Play()
	Debris:AddItem(part, duration + 0.1)
end

-- Расширяющийся шар (взрыв, удар)
function Fx.burst(position, radius, color, duration)
	duration = duration or 0.35
	local part = newPart({
		Shape = Enum.PartType.Ball,
		Size = Vector3.one * 0.5,
		Position = position,
		Color = color or Color3.new(1, 1, 1),
		Transparency = 0.25,
	})
	fadeOut(part, duration, { Size = Vector3.one * math.max(0.5, radius * 2) })
end

-- Плоский круг на земле: предупреждение об атаке босса
function Fx.ring(groundPosition, radius, color, duration)
	local part = newPart({
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.2, radius * 2, radius * 2),
		CFrame = CFrame.new(groundPosition + Vector3.new(0, 0.15, 0)) * CFrame.Angles(0, 0, math.rad(90)),
		Color = color or Color3.fromRGB(255, 60, 60),
		Transparency = 0.6,
	})
	TweenService:Create(part, TweenInfo.new(duration, Enum.EasingStyle.Linear), { Transparency = 0.25 }):Play()
	Debris:AddItem(part, duration)
	return part
end

-- Плоский прямоугольник на земле (предупреждение о рывке)
function Fx.rect(groundCenter, direction, length, width, color, duration)
	local part = newPart({
		Size = Vector3.new(width, 0.2, length),
		CFrame = CFrame.lookAt(groundCenter + Vector3.new(0, 0.15, 0), groundCenter + Vector3.new(direction.X, 0.15, direction.Z)),
		Color = color or Color3.fromRGB(255, 60, 60),
		Transparency = 0.6,
	})
	TweenService:Create(part, TweenInfo.new(duration, Enum.EasingStyle.Linear), { Transparency = 0.25 }):Play()
	Debris:AddItem(part, duration)
	return part
end

-- Луч/след между двумя точками
function Fx.line(from, to, color, width, duration)
	local distance = (to - from).Magnitude
	if distance < 0.05 then
		return
	end
	width = width or 0.6
	local part = newPart({
		Size = Vector3.new(width, width, distance),
		CFrame = CFrame.lookAt(from, to) * CFrame.new(0, 0, -distance / 2),
		Color = color or Color3.new(1, 1, 1),
		Transparency = 0.2,
	})
	fadeOut(part, duration or 0.3)
end

-- Зигзаг-молния сверху вниз
function Fx.lightning(from, to, color)
	local segments = 5
	local previous = from
	for i = 1, segments do
		local point = from:Lerp(to, i / segments)
		if i < segments then
			point += Vector3.new(math.random(-15, 15) / 10, 0, math.random(-15, 15) / 10)
		end
		Fx.line(previous, point, color, 0.5, 0.25)
		previous = point
	end
	Fx.burst(to, 2.5, color, 0.3)
end

-- Летящий шар (снаряд). Только визуал — попадание считает сервер заранее.
function Fx.projectile(from, to, color, size, travelTime)
	local part = newPart({
		Shape = Enum.PartType.Ball,
		Size = Vector3.one * (size or 1.2),
		Position = from,
		Color = color or Color3.new(1, 1, 1),
		Transparency = 0.1,
	})
	TweenService:Create(part, TweenInfo.new(math.max(0.05, travelTime), Enum.EasingStyle.Linear), { Position = to }):Play()
	Debris:AddItem(part, travelTime + 0.05)
end

-- Всплывающая цифра урона
function Fx.damageNumber(position, amount, color)
	local anchor = newPart({
		Size = Vector3.one * 0.2,
		Position = position + Vector3.new(math.random(-10, 10) / 10, 1, math.random(-10, 10) / 10),
		Transparency = 1,
	})

	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromOffset(90, 40)
	gui.AlwaysOnTop = true
	gui.StudsOffset = Vector3.new(0, 2, 0)
	gui.MaxDistance = 120
	gui.Parent = anchor

	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Font = Enum.Font.FredokaOne
	label.TextScaled = true
	label.Text = tostring(math.floor(amount + 0.5))
	label.TextColor3 = color or Color3.new(1, 1, 1)
	label.TextStrokeTransparency = 0
	label.Parent = gui

	local info = TweenInfo.new(0.8, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	TweenService:Create(gui, info, { StudsOffset = Vector3.new(0, 4.5, 0) }):Play()
	TweenService:Create(label, info, { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
	Debris:AddItem(anchor, 0.9)
end

return Fx
