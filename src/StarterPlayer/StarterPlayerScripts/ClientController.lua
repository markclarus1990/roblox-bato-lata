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

-- Event handlers

local function onRoundStart(config: { RoundTime: number }): ()
	print("Round started! Time limit:", config.RoundTime)
end

local function onRoundEnd(data: { Reason: string }): ()
	print("Round ended:", data.Reason)
end

local function onRoundStateChanged(state: string): ()
	print("Round state changed:", state)
end

local function onTayaSelected(tayaUserId: number): ()
	local taya: Player? = Players:GetPlayerByUserId(tayaUserId)
	if taya then
		print("Taya selected:", taya.Name)
	end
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
