--!strict
-- ClientController.lua
-- Client-side script placed in StarterPlayerScripts.
-- Listens for all server RemoteEvents and updates local state.
-- Never holds authoritative game state; purely reactive.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local SharedConstants = require(ReplicatedStorage.Modules.SharedConstants)
local RemoteNames = require(ReplicatedStorage.Remotes.RemoteNames)

local player: Player = Players.LocalPlayer
if not player then
	return
end

local RemoteFolder: Folder? = ReplicatedStorage:FindFirstChild("Remotes")
if not RemoteFolder then
	return
end

local function getRemote(name: string): RemoteEvent?
	local remote: Instance? = RemoteFolder:FindFirstChild(name)
	if remote and remote:IsA("RemoteEvent") then
		return remote :: RemoteEvent
	end
	return nil
end

-- Client-local state tracking
local currentState: string = SharedConstants.RoundState.WaitingForPlayers
local isSpectator: boolean = false

-- Client-local can state (purely reactive display view)
local cans: { [number]: { Position: CFrame, State: string, CanType: string } } = {}

-- Client-local slipper state (purely reactive display view)
local slippers: { [number]: { State: string, Position: Vector3? } } = {}

-- Event handlers

local function onRoundStart(config: { RoundTime: number }): ()
	print("Round active! Time limit:", config.RoundTime)
end

local function onRoundEnd(data: { Reason: string }): ()
	print("Round ended:", data.Reason)
end

local function onRoundStateChanged(state: string): ()
	currentState = state
	print("Round state changed:", state)
end

local function onTayaSelected(tayaUserId: number): ()
	local taya: Player? = Players:GetPlayerByUserId(tayaUserId)
	if taya then
		print("Taya selected:", taya.Name)
	end
end

local function onRoundCountdown(data: { TimeLeft: number }): ()
	print("Round starts in:", data.TimeLeft)
end

local function onCanSpawned(data: { CanId: number, Position: CFrame, CanType: string }): ()
	cans[data.CanId] = {
		Position = data.Position,
		State = "Standing",
		CanType = data.CanType,
	}
	print("Can spawned:", data.CanId)
end

local function onCanKnockedDown(data: { CanId: number, KnockedDownByUserId: number }): ()
	if cans[data.CanId] then
		cans[data.CanId].State = "KnockedDown"
	end
	print("Can knocked down:", data.CanId, "by", data.KnockedDownByUserId)
end

local function onCanResetStarted(data: { CanId: number, ResetterUserId: number, ResetDuration: number }): ()
	if cans[data.CanId] then
		cans[data.CanId].State = "Resetting"
	end
	print("Can reset started:", data.CanId, "by", data.ResetterUserId, "duration:", data.ResetDuration)
end

local function onCanResetCompleted(data: { CanId: number }): ()
	if cans[data.CanId] then
		cans[data.CanId].State = "Standing"
	end
	print("Can reset completed:", data.CanId)
end

local function onCanResetCancelled(data: { CanId: number, Reason: string }): ()
	if cans[data.CanId] then
		cans[data.CanId].State = "KnockedDown"
	end
	print("Can reset cancelled:", data.CanId, data.Reason)
end

local function onSlipperThrown(data: { SlipperId: number, ThrowerUserId: number, Origin: Vector3, Direction: Vector3 }): ()
	slippers[data.SlipperId] = {
		State = "Thrown",
		Position = data.Origin,
	}
	print("Slipper thrown:", data.SlipperId, "by", data.ThrowerUserId)
end

local function onSlipperLanded(data: { SlipperId: number, Position: Vector3 }): ()
	if slippers[data.SlipperId] then
		slippers[data.SlipperId].State = "Landed"
		slippers[data.SlipperId].Position = data.Position
	end
	print("Slipper landed:", data.SlipperId)
end

local function onSlipperRetrieved(data: { SlipperId: number, PlayerUserId: number }): ()
	if slippers[data.SlipperId] then
		slippers[data.SlipperId].State = "Retrieved"
	end
	print("Slipper retrieved:", data.SlipperId, "by", data.PlayerUserId)
end

local function onPlayerTagged(data: { TaggedUserId: number, TaggerUserId: number }): ()
	print("Player tagged:", data.TaggedUserId, "by", data.TaggerUserId)
end

local function onPlayerFreed(data: { FreedUserIds: { number } }): ()
	print("Players freed:", #data.FreedUserIds)
end

-- Wire up remote events

local roundStartRemote: RemoteEvent? = getRemote(RemoteNames.RoundStart)
if roundStartRemote then
	roundStartRemote.OnClientEvent:Connect(onRoundStart)
end

local roundEndRemote: RemoteEvent? = getRemote(RemoteNames.RoundEnd)
if roundEndRemote then
	roundEndRemote.OnClientEvent:Connect(onRoundEnd)
end

local roundStateChangedRemote: RemoteEvent? = getRemote(RemoteNames.RoundStateChanged)
if roundStateChangedRemote then
	roundStateChangedRemote.OnClientEvent:Connect(onRoundStateChanged)
end

local tayaSelectedRemote: RemoteEvent? = getRemote(RemoteNames.TayaSelected)
if tayaSelectedRemote then
	tayaSelectedRemote.OnClientEvent:Connect(onTayaSelected)
end

local roundCountdownRemote: RemoteEvent? = getRemote(RemoteNames.RoundCountdown)
if roundCountdownRemote then
	roundCountdownRemote.OnClientEvent:Connect(onRoundCountdown)
end

local canSpawnedRemote: RemoteEvent? = getRemote(RemoteNames.CanSpawned)
if canSpawnedRemote then
	canSpawnedRemote.OnClientEvent:Connect(onCanSpawned)
end

local canKnockedDownRemote: RemoteEvent? = getRemote(RemoteNames.CanKnockedDown)
if canKnockedDownRemote then
	canKnockedDownRemote.OnClientEvent:Connect(onCanKnockedDown)
end

local canResetStartedRemote: RemoteEvent? = getRemote(RemoteNames.CanResetStarted)
if canResetStartedRemote then
	canResetStartedRemote.OnClientEvent:Connect(onCanResetStarted)
end

local canResetCompletedRemote: RemoteEvent? = getRemote(RemoteNames.CanResetCompleted)
if canResetCompletedRemote then
	canResetCompletedRemote.OnClientEvent:Connect(onCanResetCompleted)
end

local canResetCancelledRemote: RemoteEvent? = getRemote(RemoteNames.CanResetCancelled)
if canResetCancelledRemote then
	canResetCancelledRemote.OnClientEvent:Connect(onCanResetCancelled)
end

local slipperThrownRemote: RemoteEvent? = getRemote(RemoteNames.SlipperThrown)
if slipperThrownRemote then
	slipperThrownRemote.OnClientEvent:Connect(onSlipperThrown)
end

local slipperLandedRemote: RemoteEvent? = getRemote(RemoteNames.SlipperLanded)
if slipperLandedRemote then
	slipperLandedRemote.OnClientEvent:Connect(onSlipperLanded)
end

local slipperRetrievedRemote: RemoteEvent? = getRemote(RemoteNames.SlipperRetrieved)
if slipperRetrievedRemote then
	slipperRetrievedRemote.OnClientEvent:Connect(onSlipperRetrieved)
end

local playerTaggedRemote: RemoteEvent? = getRemote(RemoteNames.PlayerTagged)
if playerTaggedRemote then
	playerTaggedRemote.OnClientEvent:Connect(onPlayerTagged)
end

local playerFreedRemote: RemoteEvent? = getRemote(RemoteNames.PlayerFreed)
if playerFreedRemote then
	playerFreedRemote.OnClientEvent:Connect(onPlayerFreed)
end

-- Send join request after a short delay (allow remotes to replicate)
task.delay(1, function()
	local joinRemote: RemoteEvent? = getRemote(RemoteNames.RequestJoin)
	if joinRemote and player then
		joinRemote:FireServer({ UserId = player.UserId })
	end
end)
