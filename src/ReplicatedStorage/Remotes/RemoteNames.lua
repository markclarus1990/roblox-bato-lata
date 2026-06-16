--!strict
-- RemoteNames.lua
-- Single source of truth for remote event/function names.
-- Both server and client require this module so names never drift.

local RemoteNames = {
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
} :: { [string]: string }

return RemoteNames
