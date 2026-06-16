--!strict

export type PlayerData = {
	UserId: number,
	Name: string,
	Team: string,
	IsTaya: boolean,
	IsAlive: boolean,
	IsTagged: boolean,
}

export type PlayerMap = { [number]: PlayerData }

export type RoundState = "WaitingForPlayers" | "Playing" | "Ended"

export type TayaSelectionMethod = "Random" | "FirstTagged" | "Volunteer"

export type GameConfig = {
	MinPlayers: number,
	MaxPlayers: number,
	RoundTime: number,
	WaitingTime: number,
	EndTime: number,
	HeartbeatRate: number,
	TayaSelectionMethod: TayaSelectionMethod,
}

local SharedConstants = {
	RoundState = {
		WaitingForPlayers = "WaitingForPlayers" :: RoundState,
		Playing = "Playing" :: RoundState,
		Ended = "Ended" :: RoundState,
	},

	RemoteNames = {
		RequestJoin = "RequestJoin",
		RoundStart = "RoundStart",
		RoundEnd = "RoundEnd",
		RoundStateChanged = "RoundStateChanged",
		TayaSelected = "TayaSelected",
		PlayerTagged = "PlayerTagged",
		PlayerFreed = "PlayerFreed",
		CanKicked = "CanKicked",
		ClientPing = "ClientPing",
		ServerPong = "ServerPong",
	},

	Config = {
		MinPlayers = 2,
		MaxPlayers = 16,
		RoundTime = 300,
		WaitingTime = 30,
		EndTime = 10,
		HeartbeatRate = 0.5,
		TayaSelectionMethod = "Random",
	} :: GameConfig,

	FireVariants = {
		Standard = "Standard",
		Volcanic = "Volcanic",
		Ice = "Ice",
		Shadow = "Shadow",
	},

	CanTypes = {
		Standard = "Standard",
		Golden = "Golden",
		Explosive = "Explosive",
	},
} :: {
	RoundState: { [string]: RoundState },
	RemoteNames: { [string]: string },
	Config: GameConfig,
	FireVariants: { [string]: string },
	CanTypes: { [string]: string },
}

return SharedConstants
