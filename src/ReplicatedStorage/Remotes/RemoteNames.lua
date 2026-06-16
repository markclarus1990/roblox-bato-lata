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
	PlayerTagged = "PlayerTagged",
	PlayerFreed = "PlayerFreed",
	CanKicked = "CanKicked",
	ClientPing = "ClientPing",
	ServerPong = "ServerPong",
} :: { [string]: string }

return RemoteNames
