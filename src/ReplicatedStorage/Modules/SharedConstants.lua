--!strict

export type PlayerData = {
	UserId: number,
	Name: string,
	Team: string,
	IsTaya: boolean,
	IsAlive: boolean,
	IsTagged: boolean,
	IsSpectator: boolean,
}

export type PlayerMap = { [number]: PlayerData }

export type RoundState = "WaitingForPlayers" | "Intermission" | "SelectingTaya" | "RoundStarting" | "RoundActive" | "RoundEnding"

export type TayaSelectionMethod = "Random" | "FirstTagged" | "Volunteer"

export type RoundEndReason = "TimeUp" | "NotEnoughPlayers" | "TayaTagged" | "AllFreed" | "ForceEnded"

export type RoundContext = {
	RoundNumber: number,
	StartTime: number,
	Timer: number,
	RoundTimer: number,
	SelectedTayaUserId: number,
	EndReason: RoundEndReason,
	ParticipantIds: { number },
	ParticipantCount: number,
}

export type GameConfig = {
	MinPlayers: number,
	MaxPlayers: number,
	RoundTime: number,
	WaitingTime: number,
	IntermissionTime: number,
	RoundStartingTime: number,
	EndTime: number,
	HeartbeatRate: number,
	TayaSelectionMethod: TayaSelectionMethod,
}

export type CanState = "Standing" | "KnockedDown" | "Resetting"

export type CanData = {
	CanId: number,
	Position: CFrame,
	CanType: string,
	State: CanState,
	KnockedDownByUserId: number,
	ResetterUserId: number,
	ResetTimer: number,
	LastStateChangeTime: number,
}

export type CanTransition = {
	CanId: number,
	FromState: CanState,
	ToState: CanState,
	Reason: string,
}

export type CanConfig = {
	ResetTime: number,
	ResetRange: number,
	HitRange: number,
	MaxCans: number,
}

export type SlipperState = "Thrown" | "Landed" | "Retrieved"

export type SlipperData = {
	SlipperId: number,
	OwnerUserId: number,
	State: SlipperState,
	Origin: Vector3,
	Direction: Vector3,
	ChargePower: number,
	LandedPosition: Vector3?,
	LastActiveTime: number,
}

export type SlipperTransition = {
	SlipperId: number,
	FromState: SlipperState,
	ToState: SlipperState,
	Reason: string,
}

export type SlipperConfig = {
	MinCharge: number,
	MaxCharge: number,
	BaseSpeed: number,
	RetrieveRange: number,
	ThrowRange: number,
	MaxVelocity: number,
	MaxActiveThrowers: number,
}

local SharedConstants = {
	RoundState = {
		WaitingForPlayers = "WaitingForPlayers" :: RoundState,
		Intermission = "Intermission" :: RoundState,
		SelectingTaya = "SelectingTaya" :: RoundState,
		RoundStarting = "RoundStarting" :: RoundState,
		RoundActive = "RoundActive" :: RoundState,
		RoundEnding = "RoundEnding" :: RoundState,
	},

	RemoteNames = {
		RequestJoin = "RequestJoin",
		RoundStart = "RoundStart",
		RoundEnd = "RoundEnd",
		RoundStateChanged = "RoundStateChanged",
		TayaSelected = "TayaSelected",
		RoundCountdown = "RoundCountdown",
		PlayerTagged = "PlayerTagged",
		PlayerFreed = "PlayerFreed",
		CanKicked = "CanKicked",
		CanSpawned = "CanSpawned",
		RequestThrow = "RequestThrow",
		SlipperThrown = "SlipperThrown",
		SlipperLanded = "SlipperLanded",
		RequestRetrieve = "RequestRetrieve",
		SlipperRetrieved = "SlipperRetrieved",
		CanKnockedDown = "CanKnockedDown",
		CanResetStarted = "CanResetStarted",
		CanResetCompleted = "CanResetCompleted",
		CanResetCancelled = "CanResetCancelled",
		RequestCanReset = "RequestCanReset",
		ClientPing = "ClientPing",
		ServerPong = "ServerPong",
	},

	RoundEndReason = {
		TimeUp = "TimeUp" :: RoundEndReason,
		NotEnoughPlayers = "NotEnoughPlayers" :: RoundEndReason,
		TayaTagged = "TayaTagged" :: RoundEndReason,
		AllFreed = "AllFreed" :: RoundEndReason,
		ForceEnded = "ForceEnded" :: RoundEndReason,
	},

	Config = {
		MinPlayers = 2,
		MaxPlayers = 16,
		RoundTime = 300,
		WaitingTime = 30,
		IntermissionTime = 5,
		RoundStartingTime = 5,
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

	CanState = {
		Standing = "Standing" :: CanState,
		KnockedDown = "KnockedDown" :: CanState,
		Resetting = "Resetting" :: CanState,
	},

	SlipperState = {
		Thrown = "Thrown" :: SlipperState,
		Landed = "Landed" :: SlipperState,
		Retrieved = "Retrieved" :: SlipperState,
	},

	CanConfig = {
		ResetTime = 3,
		ResetRange = 10,
		HitRange = 50,
		MaxCans = 1,
	} :: CanConfig,

	SlipperConfig = {
		MinCharge = 1,
		MaxCharge = 100,
		BaseSpeed = 60,
		RetrieveRange = 10,
		ThrowRange = 5,
		MaxVelocity = 120,
		MaxActiveThrowers = 1,
	} :: SlipperConfig,
} :: {
	RoundState: { [string]: RoundState },
	RemoteNames: { [string]: string },
	RoundEndReason: { [string]: RoundEndReason },
	Config: GameConfig,
	FireVariants: { [string]: string },
	CanTypes: { [string]: string },
	CanState: { [string]: CanState },
	SlipperState: { [string]: SlipperState },
	CanConfig: CanConfig,
	SlipperConfig: SlipperConfig,
}

return SharedConstants
