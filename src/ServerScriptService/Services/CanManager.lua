--!strict
-- CanManager.lua
-- Server-authoritative can state machine.
-- Owns can registry, per-can state transitions, and validation logic.
-- Does NOT broadcast remotes — CanController handles all networking.
-- Pure state: all methods return data; nothing is fired globally from this module.

local SharedConstants = require(script.Parent.Parent.Parent.ReplicatedStorage.Modules.SharedConstants)

local CanState = SharedConstants.CanState
local CanConfig = SharedConstants.CanConfig
local CanTypes = SharedConstants.CanTypes

local availableCanTypes: { string } = { CanTypes.Standard, CanTypes.Standard, CanTypes.Golden, CanTypes.Standard, CanTypes.Standard, CanTypes.Explosive }

export type CanManagerModule = {
	Cans: { [number]: SharedConstants.CanData },
	NextCanId: number,
	IsInitialized: boolean,

	Init: (spawnPositions: { CFrame }) -> (),
	Cleanup: () -> (),
	SpawnCans: (roundContext: SharedConstants.RoundContext) -> { SharedConstants.CanData },
	DespawnCans: () -> (),
	HitCan: (hitterUserId: number, canId: number, hitPosition: Vector3?) -> (boolean, string?),
	TryStartReset: (playerUserId: number, canId: number) -> (boolean, string?),
	TryCancelReset: (canId: number) -> (boolean, string?),
	Tick: (dt: number) -> { SharedConstants.CanTransition },
	GetCanData: (canId: number) -> SharedConstants.CanData?,
	GetAllCanData: () -> { SharedConstants.CanData },
	GetCansByState: (state: SharedConstants.CanState) -> { SharedConstants.CanData },
}

local CanManager: CanManagerModule = {
	Cans = {},
	NextCanId = 1,
	IsInitialized = false,
} :: CanManagerModule

local spawnPositions: { CFrame } = {}

-- Private helpers

local function findCan(canId: number): SharedConstants.CanData?
	return CanManager.Cans[canId]
end

local function getCanTypeByIndex(index: number): string
	local typeIndex: number = (index - 1) % #availableCanTypes + 1
	return availableCanTypes[typeIndex]
end

-- Public API

function CanManager.Init(positions: { CFrame }): ()
	spawnPositions = positions
	CanManager.Cans = {}
	CanManager.NextCanId = 1
	CanManager.IsInitialized = true
end

function CanManager.Cleanup(): ()
	CanManager.Cans = {}
	CanManager.NextCanId = 1
	CanManager.IsInitialized = false
end

function CanManager.SpawnCans(roundContext: SharedConstants.RoundContext): { SharedConstants.CanData }
	local spawned: { SharedConstants.CanData } = {}
	local canCount: number = math.min(CanConfig.MaxCans, #spawnPositions)

	for i: number = 1, canCount do
		local canId: number = CanManager.NextCanId
		CanManager.NextCanId += 1

		local canData: SharedConstants.CanData = {
			CanId = canId,
			Position = spawnPositions[i],
			CanType = getCanTypeByIndex(i),
			State = CanState.Standing,
			KnockedDownByUserId = 0,
			ResetterUserId = 0,
			ResetTimer = 0,
			LastStateChangeTime = os.clock(),
		}

		CanManager.Cans[canId] = canData
		table.insert(spawned, canData)
	end

	return spawned
end

function CanManager.DespawnCans(): ()
	CanManager.Cans = {}
	CanManager.NextCanId = 1
end

function CanManager.HitCan(hitterUserId: number, canId: number, hitPosition: Vector3?): (boolean, string?)
	local can: SharedConstants.CanData? = findCan(canId)
	if not can then
		return false, "Can not found"
	end

	if can.State ~= CanState.Standing then
		return false, "Can is not Standing"
	end

	if hitPosition then
		local distance: number = (hitPosition - can.Position.Position).Magnitude
		if distance > CanConfig.HitRange then
			return false, "Hit too far from can"
		end
	end

	can.State = CanState.KnockedDown
	can.KnockedDownByUserId = hitterUserId
	can.LastStateChangeTime = os.clock()

	return true, nil
end

function CanManager.TryStartReset(playerUserId: number, canId: number): (boolean, string?)
	local can: SharedConstants.CanData? = findCan(canId)
	if not can then
		return false, "Can not found"
	end

	if can.State ~= CanState.KnockedDown then
		return false, "Can is not KnockedDown"
	end

	can.State = CanState.Resetting
	can.ResetterUserId = playerUserId
	can.ResetTimer = CanConfig.ResetTime
	can.LastStateChangeTime = os.clock()

	return true, nil
end

function CanManager.TryCancelReset(canId: number): (boolean, string?)
	local can: SharedConstants.CanData? = findCan(canId)
	if not can then
		return false, "Can not found"
	end

	if can.State ~= CanState.Resetting then
		return false, "Can is not Resetting"
	end

	can.State = CanState.KnockedDown
	can.ResetterUserId = 0
	can.ResetTimer = 0
	can.LastStateChangeTime = os.clock()

	return true, nil
end

function CanManager.Tick(dt: number): { SharedConstants.CanTransition }
	local transitions: { SharedConstants.CanTransition } = {}

	for canId: number, can: SharedConstants.CanData in CanManager.Cans do
		if can.State == CanState.Resetting then
			can.ResetTimer -= dt

			if can.ResetTimer <= 0 then
				local transition: SharedConstants.CanTransition = {
					CanId = canId,
					FromState = CanState.Resetting,
					ToState = CanState.Standing,
					Reason = "ResetComplete",
				}
				table.insert(transitions, transition)

				can.State = CanState.Standing
				can.ResetterUserId = 0
				can.ResetTimer = 0
				can.LastStateChangeTime = os.clock()
			end
		end
	end

	return transitions
end

function CanManager.GetCanData(canId: number): SharedConstants.CanData?
	return findCan(canId)
end

function CanManager.GetAllCanData(): { SharedConstants.CanData }
	local all: { SharedConstants.CanData } = {}
	for _, can: SharedConstants.CanData in CanManager.Cans do
		table.insert(all, can)
	end
	return all
end

function CanManager.GetCansByState(state: SharedConstants.CanState): { SharedConstants.CanData }
	local matches: { SharedConstants.CanData } = {}
	for _, can: SharedConstants.CanData in CanManager.Cans do
		if can.State == state then
			table.insert(matches, can)
		end
	end
	return matches
end

return CanManager
