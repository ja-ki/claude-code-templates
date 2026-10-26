-- Расположение зон карты. Если в workspace.Map уже есть модель с таким
-- именем (LevelArena_1, DuelArena_1, WorldBossArena) и в ней есть Part "Floor",
-- используется она. Иначе код строит арену-заглушку.

local World = {}

-- Лобби: если в workspace нет ни одного SpawnLocation — создаём пол и спавн
World.LOBBY_CENTER = Vector3.new(0, 0, 0)
World.LOBBY_SIZE = Vector3.new(120, 1, 120)

World.ARENA_WALL_HEIGHT = 16

-- Арены уровней: по одной на игрока, который сейчас проходит уровень
World.LEVEL_ARENA_ORIGIN = Vector3.new(1000, 0, 0)
World.LEVEL_ARENA_SIZE = Vector3.new(140, 1, 140)
World.MAX_LEVEL_ARENAS = 12

-- Арены дуэлей
World.DUEL_ARENA_ORIGIN = Vector3.new(0, 0, 1000)
World.DUEL_ARENA_SIZE = Vector3.new(70, 1, 70)
World.MAX_DUEL_ARENAS = 8

-- Расстояние между аренами одного типа
World.ARENA_SPACING = 300

-- Арена мирового босса
World.WORLD_BOSS_CENTER = Vector3.new(-1000, 0, 0)
World.WORLD_BOSS_SIZE = Vector3.new(200, 1, 200)

return World
