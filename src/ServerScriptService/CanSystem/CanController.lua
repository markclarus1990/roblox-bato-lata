--!strict
-- CanController.lua
-- Orchestration layer for the can system.
-- Owns all networking: reads spawn positions from workspace Parts,
-- wires RoundManager lifecycle hooks, handles RequestCanReset remote,
-- and drives CanManager.Tick via Heartbeat.
-- CanManager handles pure state and validation; CanController broadcasts results.

local Workspace = game:GetService("Workspace")
local RunService = game:GetService("RunService")
local Players = game:GetService("Players")

local SharedConstants = require(script.Parent.Parent.Parent.ReplicatedStorage.Modules.SharedConstants)
local RemoteController = require(script.Parent.Parent.Parent.ReplicatedStorage.Remotes.RemoteController)
local RoundManager = require(script.Parent.Parent.Services.RoundManager)
local CanManager = require(script.Parent.Parent.Services.CanManager)
local TayaSelector = require(script.Parent.Parent.Services.TayaSelector)

local RemoteNames = SharedConstants.RemoteNames
local CanConfig = SharedConstants.CanConfig
local CanState = SharedConstants.CanState

-- Rate limiting for RequestCanReset
local resetCooldowns: { [number]: number } = {}
local RESET_COOLDOWN = 1

-- Heartbeat connection
local heartbeatConnection: RBXScriptConnection? = nil

-- Broadcast helper
local function broadcast(name: string, ...: any): ()
	local remote: RemoteEvent? = RemoteController.cache[name]
	if remote then
		remote:FireAllClients(...)
	end
end

-- Round lifecycle handlers

local function handleRoundStarted(context: SharedConstants.RoundContext): ()
	local spawnedCans: { SharedConstants.CanData } = CanManager.SpawnCans(context)

	for _, canData: SharedConstants.CanData in spawnedCans do
		broadcast(RemoteNames.CanSpawned, {
			CanId = canData.CanId,
			Position = canData.Position,
			CanType = canData.CanType,
		})
	end
end

local function handleRoundEnded(reason: SharedConstants.RoundEndReason): ()
	CanManager.DespawnCans()
end

-- Tick handler for can reset timers

local function handleTick(dt: number): ()
	local transitions: { SharedConstants.CanTransition } = CanManager.Tick(dt)

	for _, transition: SharedConstants.CanTransition in transitions do
		if transition.ToState == CanState.Standing then
			broadcast(RemoteNames.CanResetCompleted, {
				CanId = transition.CanId,
			})
		elseif transition.ToState == CanState.KnockedDown then
			broadcast(RemoteNames.CanResetCancelled, {
				CanId = transition.CanId,
				Reason = transition.Reason,
			})
		end
	end
end

-- RequestCanReset remote handler

local function onRequestCanReset(player: Player, ...: any): ()
	local args: { any } = { ... }
	local payload: { CanId: number }? = args[1]

	if not payload or type(payload) ~= "table" then
		return
	end

	local canId: number? = payload.CanId
	if not canId or type(canId) ~= "number" then
		return
	end

	-- Rate limit
	local now: number = tick()
	local lastReset: number? = resetCooldowns[player.UserId]
	if lastReset and (now - lastReset) < RESET_COOLDOWN then
		return
	end
	resetCooldowns[player.UserId] = now

	-- Validate player is still in the game
	if not player.Parent then
		return
	end

	-- Validate player is a participant (not spectator)
	local playerData: SharedConstants.PlayerData? = RoundManager.GetPlayerData(player.UserId)
	if not playerData or playerData.IsSpectator then
		return
	end

	-- Validate round is active
	if RoundManager.CurrentState ~= SharedConstants.RoundState.RoundActive then
		return
	end

	-- Validate player is the Taya
	if TayaSelector.CurrentTayaUserId ~= player.UserId then
		return
	end

	-- Validate distance to can
	local canData: SharedConstants.CanData? = CanManager.GetCanData(canId)
	if not canData then
		return
	end

	local character: Model? = player.Character
	if not character then
		return
	end

	local rootPart: BasePart? = character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not rootPart then
		return
	end

	local distance: number = (rootPart.Position - canData.Position.Position).Magnitude
	if distance > CanConfig.ResetRange then
		return
	end

	-- Attempt reset (CanManager validates state == KnockedDown internally)
	local success: boolean, err: string? = CanManager.TryStartReset(player.UserId, canId)
	if not success then
		if err then
			warn(("Can reset rejected for %s can %d: %s"):format(player.Name, canId, err))
		end
		return
	end

	broadcast(RemoteNames.CanResetStarted, {
		CanId = canId,
		ResetterUserId = player.UserId,
		ResetDuration = CanConfig.ResetTime,
	})
end

-- Spawn position loader

local function loadSpawnPositions(): { CFrame }
	local positions: { CFrame } = {}
	local canSpawnFolder: Folder? = Workspace:FindFirstChild("CanSpawn") :: Folder?
	if not canSpawnFolder then
		warn("CanController: Workspace.CanSpawn folder not found — no can spawn positions")
		return positions
	end

	for _, child: Instance in canSpawnFolder:GetChildren() do
		if child:IsA("Part") then
			table.insert(positions, child.CFrame)
		end
	end

	if #positions == 0 then
		warn("CanController: No Parts found in Workspace.CanSpawn")
	end

	return positions
end

-- Public start function

local CanController = {
	IsInitialized = false,

	Start = function(): ()
		if CanController.IsInitialized then
			return
		end

		local positions: { CFrame } = loadSpawnPositions()
		CanManager.Init(positions)

		-- Wire RoundManager lifecycle hooks
		RoundManager.OnRoundStarted = handleRoundStarted
		RoundManager.OnRoundEnded = handleRoundEnded

		-- Wire RequestCanReset remote
		local resetRemote: RemoteEvent = RemoteController.Get(RemoteNames.RequestCanReset)
		resetRemote.OnServerEvent:Connect(onRequestCanReset)

		-- Connect heartbeat for tick-driven transitions
		heartbeatConnection = RunService.Heartbeat:Connect(handleTick)

		CanController.IsInitialized = true
		print("CanController: initialized with", #positions, "spawn positions")
	end,

	Stop = function(): ()
		-- Unwire lifecycle hooks
		if RoundManager.OnRoundStarted == handleRoundStarted then
			RoundManager.OnRoundStarted = nil
		end
		if RoundManager.OnRoundEnded == handleRoundEnded then
			RoundManager.OnRoundEnded = nil
		end

		-- Disconnect heartbeat
		if heartbeatConnection then
			heartbeatConnection:Disconnect()
			heartbeatConnection = nil
		end

		CanManager.Cleanup()
		CanController.IsInitialized = false
	end,
}

return CanController
