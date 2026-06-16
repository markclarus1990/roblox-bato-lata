--!strict
-- RoundController.lua
-- Glue between Roblox engine lifecycle and the RoundManager.
-- Handles PlayerAdded/PlayerRemoving, runs the heartbeat tick,
-- and wires up the RequestJoin RemoteEvent.
-- RoundManager handles participant vs spectator routing internally.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local SharedConstants = require(script.Parent.Parent.Parent.ReplicatedStorage.Modules.SharedConstants)
local RemoteController = require(script.Parent.Parent.Parent.ReplicatedStorage.Remotes.RemoteController)
local RoundManager = require(script.Parent.Parent.Services.RoundManager)

local RemoteNames = SharedConstants.RemoteNames

-- Rate limiting applies to all join attempts regardless of spectator/participant routing.
local joinCooldowns: { [number]: number } = {}
local JOIN_COOLDOWN = 2

local function onPlayerAdded(player: Player): ()
	RoundManager.AddPlayer(player.UserId, player.Name)
end

local function onPlayerRemoving(player: Player): ()
	RoundManager.RemovePlayer(player.UserId)
	joinCooldowns[player.UserId] = nil
end

local function onRequestJoin(player: Player, ...: any): ()
	local args: { any } = { ... }
	local payload: { UserId: number }? = args[1]

	if not payload or type(payload) ~= "table" then
		return
	end

	local requestedId: number? = payload.UserId
	if not requestedId or type(requestedId) ~= "number" then
		return
	end

	-- Validate the requesting player matches the claimed UserId
	if player.UserId ~= requestedId then
		return
	end

	-- Rate limit
	local now: number = tick()
	local lastJoin: number? = joinCooldowns[player.UserId]
	if lastJoin and (now - lastJoin) < JOIN_COOLDOWN then
		return
	end
	joinCooldowns[player.UserId] = now

	-- Validate player is still in the game
	if not player.Parent then
		return
	end

	local success: boolean, err: string? = RoundManager.AddPlayer(player.UserId, player.Name)
	if not success and err then
		warn(("Join rejected for %s: %s"):format(player.Name, err))
	end
end

local heartbeatConnection: RBXScriptConnection? = nil

local function onHeartbeat(dt: number): ()
	RoundManager.Tick(dt)
end

-- Public start function

local RoundController = {
	Start = function(): ()
		RoundManager.Init()

		for _, player in Players:GetPlayers() do
			RoundManager.AddPlayer(player.UserId, player.Name)
		end

		Players.PlayerAdded:Connect(onPlayerAdded)
		Players.PlayerRemoving:Connect(onPlayerRemoving)

		local joinRemote: RemoteEvent = RemoteController.Get(RemoteNames.RequestJoin)
		joinRemote.OnServerEvent:Connect(onRequestJoin)

		heartbeatConnection = RunService.Heartbeat:Connect(onHeartbeat)
	end,

	Stop = function(): ()
		if heartbeatConnection then
			heartbeatConnection:Disconnect()
			heartbeatConnection = nil
		end
	end,
}

return RoundController
