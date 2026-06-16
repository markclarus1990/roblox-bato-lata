--!strict
-- SlipperController.lua
-- Orchestration layer for the slipper throwing system.
-- Owns projectile Part creation/destruction, remote handling,
-- collision detection (Touched + distance), velocity monitoring,
-- and all broadcasting. SlipperManager handles pure state only.

local Workspace = game:GetService("Workspace")
local RunService = game:GetService("RunService")
local Players = game:GetService("Players")

local SharedConstants = require(script.Parent.Parent.Parent.ReplicatedStorage.Modules.SharedConstants)
local RemoteController = require(script.Parent.Parent.Parent.ReplicatedStorage.Remotes.RemoteController)
local RoundManager = require(script.Parent.Parent.Services.RoundManager)
local SlipperManager = require(script.Parent.Parent.Services.SlipperManager)
local CanManager = require(script.Parent.Parent.Services.CanManager)

local RemoteNames = SharedConstants.RemoteNames
local SlipperConfig = SharedConstants.SlipperConfig
local SlipperState = SharedConstants.SlipperState
local CanConfig = SharedConstants.CanConfig
local CanState = SharedConstants.CanState

-- Rate limiting
local throwCooldowns: { [number]: number } = {}
local THROW_COOLDOWN = 2

local retrieveCooldowns: { [number]: number } = {}
local RETRIEVE_COOLDOWN = 1

-- Projectile Part registry (SlipperManager stays pure; Parts live here)
local projectileParts: { [number]: BasePart } = {}

-- Velocity monitoring
local lowVelocityTicks: { [number]: number } = {}
local VELOCITY_LAND_THRESHOLD = 1
local VELOCITY_LAND_TICK_REQUIRED = 3

-- Throw line positions loaded from Workspace.ThrowLine/
local throwLinePositions: { Vector3 } = {}

-- Heartbeat connection
local heartbeatConnection: RBXScriptConnection? = nil

-- Broadcast helper
local function broadcast(name: string, ...: any): ()
	local remote: RemoteEvent? = RemoteController.cache[name]
	if remote then
		remote:FireAllClients(...)
	end
end

-- Load throw line positions from Workspace.ThrowLine/ Parts
local function loadThrowLinePositions(): { Vector3 }
	local positions: { Vector3 } = {}
	local throwLineFolder: Folder? = Workspace:FindFirstChild("ThrowLine") :: Folder?
	if not throwLineFolder then
		warn("SlipperController: Workspace.ThrowLine folder not found")
		return positions
	end

	for _, child: Instance in throwLineFolder:GetChildren() do
		if child:IsA("BasePart") then
			table.insert(positions, child.Position)
		end
	end

	if #positions == 0 then
		warn("SlipperController: No Parts found in Workspace.ThrowLine")
	end

	return positions
end

-- Find minimum distance from a position to any throw line Part
local function getMinDistanceToThrowLine(position: Vector3): number
	local minDist: number = math.huge
	for _, linePos: Vector3 in throwLinePositions do
		local dist: number = (position - linePos).Magnitude
		if dist < minDist then
			minDist = dist
		end
	end
	return minDist
end

-- Find the closest Standing can within HitRange of a hit position
local function findHitCan(hitPosition: Vector3): number?
	local cans: { SharedConstants.CanData } = CanManager.GetCansByState(CanState.Standing)
	for _, can: SharedConstants.CanData in cans do
		local distance: number = (hitPosition - can.Position.Position).Magnitude
		if distance <= CanConfig.HitRange then
			return can.CanId
		end
	end
	return nil
end

-- Land a slipper: update state, destroy Part, broadcast
local function landSlipper(slipperId: number, position: Vector3): ()
	local success: boolean = SlipperManager.LandSlipper(slipperId, position)
	if not success then
		return
	end

	local part: BasePart? = projectileParts[slipperId]
	if part and part.Parent then
		part:Destroy()
	end
	projectileParts[slipperId] = nil
	lowVelocityTicks[slipperId] = nil

	broadcast(RemoteNames.SlipperLanded, {
		SlipperId = slipperId,
		Position = position,
	})
end

-- Projectile collision handler: Touched + distance validation
local function onProjectileTouched(slipperId: number, hit: Instance): ()
	if not hit:IsA("BasePart") then
		return
	end

	local slipperData: SharedConstants.SlipperData? = SlipperManager.GetSlipperData(slipperId)
	if not slipperData or slipperData.State ~= SlipperState.Thrown then
		return
	end

	local projectilePart: BasePart? = projectileParts[slipperId]
	if not projectilePart or not projectilePart.Parent then
		return
	end

	local hitPosition: Vector3 = projectilePart.Position

	-- Can collision: Touched + distance validation
	local canId: number? = findHitCan(hitPosition)
	if canId then
		local hitOk: boolean = CanManager.HitCan(slipperData.OwnerUserId, canId, hitPosition)
		if hitOk then
			broadcast(RemoteNames.CanKnockedDown, {
				CanId = canId,
				KnockedDownByUserId = slipperData.OwnerUserId,
			})
		end
	end

	-- Land the slipper on any collision
	landSlipper(slipperId, hitPosition)
end

-- RequestThrow remote handler
local function onRequestThrow(player: Player, ...: any): ()
	local args: { any } = { ... }
	local payload: { ChargePower: number }? = args[1]

	if not payload or type(payload) ~= "table" then
		return
	end

	local chargePower: number? = payload.ChargePower
	if not chargePower or type(chargePower) ~= "number" then
		return
	end

	-- Rate limit
	local now: number = tick()
	local lastThrow: number? = throwCooldowns[player.UserId]
	if lastThrow and (now - lastThrow) < THROW_COOLDOWN then
		return
	end
	throwCooldowns[player.UserId] = now

	-- Validate player is still in the game
	if not player.Parent then
		return
	end

	-- Validate round is active
	if RoundManager.CurrentState ~= SharedConstants.RoundState.RoundActive then
		return
	end

	-- Validate player is a participant (not spectator)
	local playerData: SharedConstants.PlayerData? = RoundManager.GetPlayerData(player.UserId)
	if not playerData or playerData.IsSpectator then
		return
	end

	-- Capture throw position server-side from HumanoidRootPart
	local character: Model? = player.Character
	if not character then
		return
	end

	local rootPart: BasePart? = character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not rootPart then
		return
	end

	local throwOrigin: Vector3 = rootPart.Position

	-- Validate thrower is near a throw line
	if #throwLinePositions > 0 then
		local minDist: number = getMinDistanceToThrowLine(throwOrigin)
		if minDist > SlipperConfig.ThrowRange then
			return
		end
	end

	-- Clamp charge power
	local clampedCharge: number = math.clamp(chargePower, SlipperConfig.MinCharge, SlipperConfig.MaxCharge)

	-- Validate no active slipper for this player
	local activeSlipper: SharedConstants.SlipperData? = SlipperManager.GetPlayerActiveSlipper(player.UserId)
	if activeSlipper then
		return
	end

	-- Calculate throw direction: horizontal LookVector (XZ plane)
	local direction: Vector3 = rootPart.CFrame.LookVector
	direction = Vector3.new(direction.X, 0, direction.Z).Unit
	if direction.Magnitude < 0.001 then
		direction = Vector3.new(0, 0, -1)
	end

	-- Create slipper in state machine
	local createOk: boolean, createErr: string?, slipperData: SharedConstants.SlipperData? = SlipperManager.CreateSlipper(
		player.UserId, throwOrigin, direction, clampedCharge
	)
	if not createOk or not slipperData then
		return
	end

	local slipperId: number = slipperData.SlipperId

	-- Create projectile Part (server-owned — no SetNetworkOwner call)
	local projectile: Part = Instance.new("Part")
	projectile.Name = ("Slipper_%d"):format(slipperId)
	projectile.Size = Vector3.new(1, 0.4, 0.8)
	projectile.Shape = Enum.PartType.Block
	projectile.Anchored = false
	projectile.CanCollide = true
	projectile.Material = Enum.Material.SmoothPlastic
	projectile.CFrame = CFrame.new(throwOrigin + direction * 2, throwOrigin + direction)
	projectile.Parent = Workspace

	-- Set velocity server-side using standard Roblox gravity
	local speed: number = SlipperConfig.BaseSpeed * (clampedCharge / SlipperConfig.MaxCharge)
	projectile.AssemblyLinearVelocity = direction * speed

	-- Store Part reference in Controller-owned map
	projectileParts[slipperId] = projectile
	lowVelocityTicks[slipperId] = 0

	-- Wire Touched for collision detection
	local touchedConnection: RBXScriptConnection = projectile.Touched:Connect(function(hit: Instance)
		onProjectileTouched(slipperId, hit)
	end)

	-- Broadcast thrown event
	broadcast(RemoteNames.SlipperThrown, {
		SlipperId = slipperId,
		ThrowerUserId = player.UserId,
		Origin = throwOrigin,
		Direction = direction,
	})
end

-- RequestRetrieve remote handler
local function onRequestRetrieve(player: Player, ...: any): ()
	local args: { any } = { ... }
	local payload: { SlipperId: number }? = args[1]

	if not payload or type(payload) ~= "table" then
		return
	end

	local slipperId: number? = payload.SlipperId
	if not slipperId or type(slipperId) ~= "number" then
		return
	end

	-- Rate limit
	local now: number = tick()
	local lastRetrieve: number? = retrieveCooldowns[player.UserId]
	if lastRetrieve and (now - lastRetrieve) < RETRIEVE_COOLDOWN then
		return
	end
	retrieveCooldowns[player.UserId] = now

	-- Validate player exists
	if not player.Parent then
		return
	end

	-- Get slipper data
	local slipperData: SharedConstants.SlipperData? = SlipperManager.GetSlipperData(slipperId)
	if not slipperData then
		return
	end

	-- Validation 1: OwnerUserId match
	if slipperData.OwnerUserId ~= player.UserId then
		return
	end

	-- Validation 2: State == Landed
	if slipperData.State ~= SlipperState.Landed then
		return
	end

	-- Validation 3: Distance <= RetrieveRange
	local character: Model? = player.Character
	if not character then
		return
	end

	local rootPart: BasePart? = character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not rootPart then
		return
	end

	local landedPosition: Vector3 = slipperData.LandedPosition or slipperData.Origin
	local distance: number = (rootPart.Position - landedPosition).Magnitude
	if distance > SlipperConfig.RetrieveRange then
		return
	end

	-- Attempt retrieval
	local success: boolean = SlipperManager.RetrieveSlipper(player.UserId, slipperId)
	if not success then
		return
	end

	-- Destroy projectile Part
	local part: BasePart? = projectileParts[slipperId]
	if part and part.Parent then
		part:Destroy()
	end
	projectileParts[slipperId] = nil
	lowVelocityTicks[slipperId] = nil

	-- Broadcast retrieved event
	broadcast(RemoteNames.SlipperRetrieved, {
		SlipperId = slipperId,
		PlayerUserId = player.UserId,
	})
end

-- Heartbeat handler: velocity monitoring
local function handleTick(dt: number): ()
	for slipperId: number, part: BasePart in projectileParts do
		local slipperData: SharedConstants.SlipperData? = SlipperManager.GetSlipperData(slipperId)
		if not slipperData or slipperData.State ~= SlipperState.Thrown then
			continue
		end

		if not part.Parent then
			landSlipper(slipperId, slipperData.Origin)
			continue
		end

		local speed: number = part.Velocity.Magnitude

		if speed > SlipperConfig.MaxVelocity then
			landSlipper(slipperId, part.Position)
			continue
		end

		if speed < VELOCITY_LAND_THRESHOLD then
			local ticks: number = (lowVelocityTicks[slipperId] or 0) + 1
			lowVelocityTicks[slipperId] = ticks

			if ticks >= VELOCITY_LAND_TICK_REQUIRED then
				landSlipper(slipperId, part.Position)
			end
		else
			lowVelocityTicks[slipperId] = 0
		end
	end
end

-- Public API

local SlipperController = {
	IsInitialized = false,

	Start = function(): ()
		if SlipperController.IsInitialized then
			return
		end

		-- Load throw line positions
		throwLinePositions = loadThrowLinePositions()

		-- Initialize SlipperManager
		SlipperManager.Init()

		-- Wire RequestThrow remote
		local throwRemote: RemoteEvent = RemoteController.Get(RemoteNames.RequestThrow)
		throwRemote.OnServerEvent:Connect(onRequestThrow)

		-- Wire RequestRetrieve remote
		local retrieveRemote: RemoteEvent = RemoteController.Get(RemoteNames.RequestRetrieve)
		retrieveRemote.OnServerEvent:Connect(onRequestRetrieve)

		-- Connect heartbeat for velocity monitoring
		heartbeatConnection = RunService.Heartbeat:Connect(handleTick)

		SlipperController.IsInitialized = true
		print("SlipperController: initialized with", #throwLinePositions, "throw line positions")
	end,

	Stop = function(): ()
		if heartbeatConnection then
			heartbeatConnection:Disconnect()
			heartbeatConnection = nil
		end

		for _, part: BasePart in projectileParts do
			if part.Parent then
				part:Destroy()
			end
		end
		projectileParts = {}
		lowVelocityTicks = {}

		SlipperManager.Cleanup()
		SlipperController.IsInitialized = false
	end,
}

return SlipperController
