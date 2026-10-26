-- Проверка аргументов, пришедших с клиента. Клиенту не доверяем ни в чём.

local Validate = {}

function Validate.number(value)
	return type(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge
end

function Validate.integer(value, min, max)
	if not Validate.number(value) or value % 1 ~= 0 then
		return false
	end
	if min and value < min then
		return false
	end
	if max and value > max then
		return false
	end
	return true
end

function Validate.string(value, maxLength)
	return type(value) == "string" and #value > 0 and #value <= (maxLength or 64)
end

function Validate.boolean(value)
	return type(value) == "boolean"
end

function Validate.vector3(value)
	return typeof(value) == "Vector3" and Validate.number(value.X) and Validate.number(value.Y) and Validate.number(value.Z)
end

return Validate
