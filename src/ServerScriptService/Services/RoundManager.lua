--!strict
-- RoundManager.lua
-- Server-authoritative round state machine.
-- Manages participant/spectator registry, round lifecycle,
-- timer-driven transitions, and lifecycle hooks for external systems.
-- All remote events are validated server-side before state changes.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local SharedConstants = require(script.Parent.Parent.Parent.ReplicatedStorage.Modules.SharedConstants)
local RemoteController = require(script.Parent.Parent.Parent.ReplicatedStorage.Remotes.RemoteController)
local TayaSelector = require(script.Parent.TayaSelector)

local RoundState = SharedConstants.RoundState
local RemoteNames = SharedConstants.RemoteNames
local RoundEndReason = SharedConstants.RoundEndReason
local Config = SharedConstants.Config

export type RoundManagerModule = {
	CurrentState: SharedConstants.RoundState,
	Players: SharedConstants.PlayerMap,
	Spectators: SharedConstants.PlayerMap,
	Context: SharedConstants.RoundContext,
	IsRunning: boolean,
	lastCountdownValue: number,

	OnRoundStarted: ((context: SharedConstants.RoundContext) -> ())?,
	OnRoundEnded: ((reason: SharedConstants.RoundEndReason) -> ())?,

	Init: () -> (),
	AddPlayer: (playerId: number, playerName: string) -> (boolean, string?),
	RemovePlayer: (playerId: number) -> (boolean, string?),
	GetPlayerData: (playerId: number) -> SharedConstants.PlayerData?,
	Tick: (dt: number) -> (),
}

local RoundManager: RoundManagerModule = {
	CurrentState = RoundState.WaitingForPlayers,
	Players = {},
	Spectators = {},
	Context = {
		RoundNumber = 0,
		StartTime = 0,
		Timer = 0,
		RoundTimer = 0,
		SelectedTayaUserId = -1,
		EndReason = "TimeUp",
		ParticipantIds = {},
		ParticipantCount = 0,
	},
	IsRunning = false,
	lastCountdownValue = 0,

	OnRoundStarted = nil,
	OnRoundEnded = nil,
} :: RoundManagerModule

-- States where joining places the player in the spectator pool instead of active participation.
local JoinLockedStates: { [string]: boolean } = {
	[RoundState.SelectingTaya] = true,
	[RoundState.RoundStarting] = true,
	[RoundState.RoundActive] = true,
	[RoundState.RoundEnding] = true,
}

-- Private helpers

local function broadcast(name: string, ...: any): ()
	local remote: RemoteEvent? = RemoteController.cache[name]
	if remote then
		remote:FireAllClients(...)
	end
end

local function getParticipantIds(): { number }
	local ids: { number } = {}
	for id: number in RoundManager.Players do
		table.insert(ids, id)
	end
	return ids
end

local function getParticipantCount(): number
	local count: number = 0
	for _: number in RoundManager.Players do
		count += 1
	end
	return count
end

local function getTotalPlayerCount(): number
	local count: number = getParticipantCount()
	for _: number in RoundManager.Spectators do
		count += 1
	end
	return count
end

local function resetPlayerStates(): ()
	for _, data: SharedConstants.PlayerData in RoundManager.Players do
		data.IsTaya = false
		data.IsTagged = false
	end
end

local function promoteSpectators(): ()
	for id: number, data: SharedConstants.PlayerData in RoundManager.Spectators do
		data.IsSpectator = false
		RoundManager.Players[id] = data
		RoundManager.Spectators[id] = nil
	end
end

local function setState(newState: SharedConstants.RoundState): ()
	RoundManager.CurrentState = newState
	broadcast(RemoteNames.RoundStateChanged, newState)
end

-- State tick functions

local function tickWaitingForPlayers(dt: number): ()
	RoundManager.Context.Timer -= dt

	if RoundManager.Context.Timer <= 0 and getParticipantCount() >= Config.MinPlayers then
		setState(RoundState.Intermission)
		RoundManager.Context.Timer = Config.IntermissionTime
	elseif RoundManager.Context.Timer <= 0 then
		RoundManager.Context.Timer = Config.WaitingTime
	end
end

local function tickIntermission(dt: number): ()
	RoundManager.Context.Timer -= dt

	if RoundManager.Context.Timer <= 0 then
		setState(RoundState.SelectingTaya)
	end
end

local function tickSelectingTaya(): ()
	local participantIds: { number } = getParticipantIds()
	if #participantIds < Config.MinPlayers then
		setState(RoundState.Intermission)
		RoundManager.Context.Timer = Config.IntermissionTime
		return
	end

	local tayaId: number, err: string? = TayaSelector.SelectTaya(participantIds, Config.TayaSelectionMethod :: any)
	if err then
		warn(("Taya selection failed: %s"):format(err))
		setState(RoundState.Intermission)
		RoundManager.Context.Timer = Config.IntermissionTime
		return
	end

	RoundManager.Context.SelectedTayaUserId = tayaId
	if RoundManager.Players[tayaId] then
		RoundManager.Players[tayaId].IsTaya = true
	end

	setState(RoundState.RoundStarting)
	RoundManager.Context.Timer = Config.RoundStartingTime
	RoundManager.lastCountdownValue = math.ceil(RoundManager.Context.Timer) + 1
	broadcast(RemoteNames.TayaSelected, tayaId)
end

local function tickRoundStarting(dt: number): ()
	RoundManager.Context.Timer -= dt

	local currentTick: number = math.ceil(math.max(RoundManager.Context.Timer, 0))
	if currentTick ~= RoundManager.lastCountdownValue then
		RoundManager.lastCountdownValue = currentTick
		if currentTick > 0 then
			broadcast(RemoteNames.RoundCountdown, { TimeLeft = currentTick })
		end
	end

	if RoundManager.Context.Timer <= 0 then
		RoundManager.Context.RoundTimer = Config.RoundTime
		RoundManager.Context.StartTime = os.clock()
		RoundManager.Context.ParticipantIds = getParticipantIds()
		RoundManager.Context.ParticipantCount = #RoundManager.Context.ParticipantIds

		setState(RoundState.RoundActive)
		broadcast(RemoteNames.RoundStart, { RoundTime = Config.RoundTime })

		if RoundManager.OnRoundStarted then
			local ok: boolean, hookErr: string = pcall(RoundManager.OnRoundStarted, RoundManager.Context)
			if not ok then
				warn(("OnRoundStarted hook error: %s"):format(tostring(hookErr)))
			end
		end
	end
end

local function tickRoundActive(dt: number): ()
	RoundManager.Context.RoundTimer -= dt

	if RoundManager.Context.RoundTimer <= 0 then
		resetPlayerStates()
		TayaSelector.ClearTaya()
		RoundManager.Context.SelectedTayaUserId = -1
		RoundManager.Context.EndReason = RoundEndReason.TimeUp

		setState(RoundState.RoundEnding)
		RoundManager.Context.Timer = Config.EndTime
		broadcast(RemoteNames.RoundEnd, { Reason = RoundManager.Context.EndReason })

		if RoundManager.OnRoundEnded then
			local ok: boolean, hookErr: string = pcall(RoundManager.OnRoundEnded, RoundManager.Context.EndReason)
			if not ok then
				warn(("OnRoundEnded hook error: %s"):format(tostring(hookErr)))
			end
		end
	end
end

local function tickRoundEnding(dt: number): ()
	RoundManager.Context.Timer -= dt

	if RoundManager.Context.Timer <= 0 then
		promoteSpectators()

		RoundManager.Context.RoundNumber += 1
		RoundManager.Context.StartTime = 0
		RoundManager.Context.Timer = Config.WaitingTime
		RoundManager.Context.RoundTimer = 0
		RoundManager.Context.SelectedTayaUserId = -1
		RoundManager.Context.EndReason = "TimeUp"
		RoundManager.Context.ParticipantIds = {}
		RoundManager.Context.ParticipantCount = 0

		setState(RoundState.WaitingForPlayers)
	end
end

-- Public API

function RoundManager.Init(): ()
	RoundManager.CurrentState = RoundState.WaitingForPlayers
	RoundManager.Players = {}
	RoundManager.Spectators = {}
	RoundManager.Context.RoundNumber = 1
	RoundManager.Context.StartTime = 0
	RoundManager.Context.Timer = Config.WaitingTime
	RoundManager.Context.RoundTimer = 0
	RoundManager.Context.SelectedTayaUserId = -1
	RoundManager.Context.EndReason = "TimeUp"
	RoundManager.Context.ParticipantIds = {}
	RoundManager.Context.ParticipantCount = 0
	RoundManager.lastCountdownValue = 0
	RoundManager.IsRunning = true
end

function RoundManager.AddPlayer(playerId: number, playerName: string): (boolean, string?)
	if RoundManager.Players[playerId] ~= nil or RoundManager.Spectators[playerId] ~= nil then
		return false, "Player already in the game"
	end

	if getTotalPlayerCount() >= Config.MaxPlayers then
		return false, "Game is full"
	end

	if JoinLockedStates[RoundManager.CurrentState] then
		RoundManager.Spectators[playerId] = {
			UserId = playerId,
			Name = playerName,
			Team = "",
			IsTaya = false,
			IsAlive = true,
			IsTagged = false,
			IsSpectator = true,
		}
		return true, nil
	end

	RoundManager.Players[playerId] = {
		UserId = playerId,
		Name = playerName,
		Team = "",
		IsTaya = false,
		IsAlive = true,
		IsTagged = false,
		IsSpectator = false,
	}

	return true, nil
end

function RoundManager.RemovePlayer(playerId: number): (boolean, string?)
	local playerData: SharedConstants.PlayerData? = RoundManager.Players[playerId]
	if playerData then
		RoundManager.Players[playerId] = nil

		if TayaSelector.CurrentTayaUserId == playerId then
			RoundManager.Context.SelectedTayaUserId = -1
			TayaSelector.ClearTaya()
		end

		local remainingParticipants: number = getParticipantCount()
		if remainingParticipants < Config.MinPlayers then
			if RoundManager.CurrentState == RoundState.Intermission then
				setState(RoundState.WaitingForPlayers)
				RoundManager.Context.Timer = Config.WaitingTime
			elseif RoundManager.CurrentState ~= RoundState.WaitingForPlayers then
				resetPlayerStates()
				TayaSelector.ClearTaya()
				RoundManager.Context.SelectedTayaUserId = -1
				RoundManager.Context.EndReason = RoundEndReason.NotEnoughPlayers

				setState(RoundState.RoundEnding)
				RoundManager.Context.Timer = Config.EndTime
				broadcast(RemoteNames.RoundEnd, { Reason = RoundManager.Context.EndReason })

				if RoundManager.OnRoundEnded then
					local ok: boolean, hookErr: string = pcall(RoundManager.OnRoundEnded, RoundManager.Context.EndReason)
					if not ok then
						warn(("OnRoundEnded hook error: %s"):format(tostring(hookErr)))
					end
				end
			end
		end

		return true, nil
	end

	local spectatorData: SharedConstants.PlayerData? = RoundManager.Spectators[playerId]
	if spectatorData then
		RoundManager.Spectators[playerId] = nil
		return true, nil
	end

	return false, "Player not found"
end

function RoundManager.GetPlayerData(playerId: number): SharedConstants.PlayerData?
	local data: SharedConstants.PlayerData? = RoundManager.Players[playerId]
	if data then
		return data
	end
	return RoundManager.Spectators[playerId]
end

function RoundManager.Tick(dt: number): ()
	if not RoundManager.IsRunning then
		return
	end

	if RoundManager.CurrentState == RoundState.WaitingForPlayers then
		tickWaitingForPlayers(dt)
	elseif RoundManager.CurrentState == RoundState.Intermission then
		tickIntermission(dt)
	elseif RoundManager.CurrentState == RoundState.SelectingTaya then
		tickSelectingTaya()
	elseif RoundManager.CurrentState == RoundState.RoundStarting then
		tickRoundStarting(dt)
	elseif RoundManager.CurrentState == RoundState.RoundActive then
		tickRoundActive(dt)
	elseif RoundManager.CurrentState == RoundState.RoundEnding then
		tickRoundEnding(dt)
	end
end

return RoundManager
