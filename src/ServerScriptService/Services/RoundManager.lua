--!strict
-- RoundManager.lua
-- Server-authoritative round state machine.
-- Manages player registry, round lifecycle, and timer-driven transitions.
-- All remote events are validated server-side before state changes.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local SharedConstants = require(script.Parent.Parent.Parent.ReplicatedStorage.Modules.SharedConstants)
local RemoteController = require(script.Parent.Parent.Parent.ReplicatedStorage.Remotes.RemoteController)
local TayaSelector = require(script.Parent.TayaSelector)

local RemoteNames = SharedConstants.RemoteNames
local Config = SharedConstants.Config

export type RoundManagerModule = {
	CurrentState: SharedConstants.RoundState,
	Players: SharedConstants.PlayerMap,
	RoundTimer: number,
	Timer: number,
	IsRunning: boolean,

	Init: () -> (),
	StartRound: () -> (boolean, string?),
	EndRound: () -> (boolean, string?),
	AddPlayer: (playerId: number, playerName: string) -> (boolean, string?),
	RemovePlayer: (playerId: number) -> (boolean, string?),
	GetPlayerData: (playerId: number) -> SharedConstants.PlayerData?,
	Tick: (dt: number) -> (),
}

local RoundManager: RoundManagerModule = {
	CurrentState = SharedConstants.RoundState.WaitingForPlayers,
	Players = {},
	RoundTimer = 0,
	Timer = 0,
	IsRunning = false,
} :: RoundManagerModule

-- Private helpers

local function broadcast(name: string, ...: any): ()
	local remote: RemoteEvent? = RemoteController.cache[name]
	if remote then
		remote:FireAllClients(...)
	end
end

local function getAllPlayerIds(): { number }
	local ids: { number } = {}
	for id: number, _: SharedConstants.PlayerData in RoundManager.Players do
		table.insert(ids, id)
	end
	return ids
end

local function setState(newState: SharedConstants.RoundState): ()
	RoundManager.CurrentState = newState
	broadcast(RemoteNames.RoundStateChanged, newState)
end

-- Public API

function RoundManager.Init(): ()
	RoundManager.CurrentState = SharedConstants.RoundState.WaitingForPlayers
	RoundManager.Players = {}
	RoundManager.Timer = Config.WaitingTime
	RoundManager.RoundTimer = 0
	RoundManager.IsRunning = true
end

function RoundManager.AddPlayer(playerId: number, playerName: string): (boolean, string?)
	if RoundManager.Players[playerId] ~= nil then
		return false, "Player already in the game"
	end

	if #getAllPlayerIds() >= Config.MaxPlayers then
		return false, "Game is full"
	end

	RoundManager.Players[playerId] = {
		UserId = playerId,
		Name = playerName,
		Team = "",
		IsTaya = false,
		IsAlive = true,
		IsTagged = false,
	}

	return true, nil
end

function RoundManager.RemovePlayer(playerId: number): (boolean, string?)
	if RoundManager.Players[playerId] == nil then
		return false, "Player not found in game"
	end

	RoundManager.Players[playerId] = nil

	if TayaSelector.CurrentTayaUserId == playerId then
		TayaSelector.ClearTaya()
	end

	local remaining: number = #getAllPlayerIds()
	if remaining < Config.MinPlayers and RoundManager.CurrentState ~= SharedConstants.RoundState.WaitingForPlayers then
		RoundManager.EndRound()
	end

	return true, nil
end

function RoundManager.GetPlayerData(playerId: number): SharedConstants.PlayerData?
	return RoundManager.Players[playerId]
end

function RoundManager.StartRound(): (boolean, string?)
	if RoundManager.CurrentState ~= SharedConstants.RoundState.WaitingForPlayers then
		return false, "Cannot start round: current state is " .. tostring(RoundManager.CurrentState)
	end

	local playerIds: { number } = getAllPlayerIds()
	if #playerIds < Config.MinPlayers then
		return false, "Not enough players to start round"
	end

	local tayaId: number, err: string? = TayaSelector.SelectTaya(playerIds, Config.TayaSelectionMethod :: any)
	if err then
		return false, "Failed to select Taya: " .. err
	end

	if RoundManager.Players[tayaId] then
		RoundManager.Players[tayaId].IsTaya = true
	end

	setState(SharedConstants.RoundState.Playing :: any)
	RoundManager.RoundTimer = Config.RoundTime

	broadcast(RemoteNames.RoundStart, { RoundTime = Config.RoundTime })
	broadcast(RemoteNames.TayaSelected, tayaId)

	return true, nil
end

function RoundManager.EndRound(): (boolean, string?)
	if RoundManager.CurrentState == SharedConstants.RoundState.Ended then
		return false, "Round is already ended"
	end

	setState(SharedConstants.RoundState.Ended :: any)
	RoundManager.Timer = Config.EndTime

	for id: number, data: SharedConstants.PlayerData in RoundManager.Players do
		data.IsTaya = false
		data.IsTagged = false
	end

	TayaSelector.ClearTaya()

	broadcast(RemoteNames.RoundEnd, { Reason = "TimeUp" })

	return true, nil
end

function RoundManager.Tick(dt: number): ()
	if not RoundManager.IsRunning then
		return
	end

	if RoundManager.CurrentState == SharedConstants.RoundState.WaitingForPlayers then
		RoundManager.Timer -= dt
		local playerIds: { number } = getAllPlayerIds()

		if RoundManager.Timer <= 0 and #playerIds >= Config.MinPlayers then
			RoundManager.StartRound()
		elseif RoundManager.Timer <= 0 then
			RoundManager.Timer = Config.WaitingTime
		end

	elseif RoundManager.CurrentState == SharedConstants.RoundState.Playing then
		RoundManager.RoundTimer -= dt

		if RoundManager.RoundTimer <= 0 then
			RoundManager.EndRound()
		end

	elseif RoundManager.CurrentState == SharedConstants.RoundState.Ended then
		RoundManager.Timer -= dt

		if RoundManager.Timer <= 0 then
			setState(SharedConstants.RoundState.WaitingForPlayers :: any)
			RoundManager.Timer = Config.WaitingTime
			RoundManager.RoundTimer = 0
		end
	end
end

return RoundManager
