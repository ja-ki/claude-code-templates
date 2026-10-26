-- Текущая активность игрока: Lobby / Level / Duel / WorldBoss.
-- Хранится в атрибуте "Activity" на Player (клиент тоже его видит).

local PlayerState = {}

function PlayerState.get(player)
	return player:GetAttribute("Activity") or "Lobby"
end

function PlayerState.set(player, activity)
	player:SetAttribute("Activity", activity)
end

-- Возвращает character, root, humanoid — только если персонаж жив
function PlayerState.getCharacter(player)
	local character = player.Character
	if not character or not character.Parent then
		return nil
	end
	local root = character:FindFirstChild("HumanoidRootPart")
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not root or not humanoid or humanoid.Health <= 0 then
		return nil
	end
	return character, root, humanoid
end

-- Свободен ли игрок для нового занятия (уровень, дуэль, босс)
function PlayerState.isFree(player)
	return PlayerState.get(player) == "Lobby" and PlayerState.getCharacter(player) ~= nil
end

return PlayerState
