-- Общие типы (для подсказок в редакторе). Модуль ничего не делает в рантайме.

export type OwnedPet = {
	id: string,
	uid: string,
}

export type PlayerData = {
	dataVersion: number,
	coins: number,
	crystals: number,
	ownedHeroes: { [string]: boolean },
	selectedHero: string,
	highestLevelCleared: number,
	currentWorld: number,
	heroUpgrades: { [string]: number },
	ownedPets: { OwnedPet },
	equippedPets: { string }, -- uid
	petSlots: number,
	daily: { streak: number, lastClaimDay: number },
	onlineRewardsClaimed: { [string]: boolean }, -- сбрасывается каждую сессию
	quests: {
		day: number?,
		progress: { [string]: number }?,
		claimed: { [string]: boolean }?,
	},
	stats: { bossKills: number, duelWins: number, duelLosses: number },
	gamepasses: { [string]: boolean },
	purchaseHistory: { string }, -- PurchaseId обработанных покупок (защита от двойной выдачи)
}

export type AbilityConfig = {
	id: string?,
	name: string,
	kind: string,
	cooldown: number,
	damageMult: number?,
	range: number?,
	radius: number?,
	chargeRequired: number?,
	fxColor: Color3?,
	[string]: any,
}

export type HeroConfig = {
	id: string,
	name: string,
	role: string,
	rarity: string,
	price: number,
	hp: number,
	damage: number,
	speed: number,
	color: Color3,
	accentColor: Color3,
	description: string,
	basic: AbilityConfig,
	abilities: { AbilityConfig },
	ultimate: AbilityConfig,
}

-- Цель для боевой системы
export type Target = {
	kind: "enemy" | "player",
	enemy: any?,
	player: Player?,
	position: Vector3,
}

-- Контекст, к которому принадлежат враги (сессия уровня, мировой босс)
export type EnemyContext = {
	id: string,
	getPlayers: () -> { Player },
}

-- Активность игрока (атрибут "Activity" на Player)
export type Activity = "Lobby" | "Level" | "Duel" | "WorldBoss"

return {}
