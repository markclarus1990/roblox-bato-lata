--!strict
-- SlipperManager.lua
-- Pure state machine for the slipper lifecycle.
-- No remotes, no networking, no BasePart references.
-- SlipperController owns projectile Part creation, destruction, and broadcasting.

local SharedConstants = require(script.Parent.Parent.Parent.ReplicatedStorage.Modules.SharedConstants)

local SlipperState = SharedConstants.SlipperState

export type SlipperManagerModule = {
	Slippers: { [number]: SharedConstants.SlipperData },
	NextSlipperId: number,
	IsInitialized: boolean,

	Init: () -> (),
	Cleanup: () -> (),
	CreateSlipper: (ownerUserId: number, origin: Vector3, direction: Vector3, chargePower: number) -> (boolean, string?, SharedConstants.SlipperData?),
	LandSlipper: (slipperId: number, position: Vector3) -> (boolean, string?),
	RetrieveSlipper: (playerUserId: number, slipperId: number) -> (boolean, string?),
	GetPlayerActiveSlipper: (playerUserId: number) -> SharedConstants.SlipperData?,
	GetSlipperData: (slipperId: number) -> SharedConstants.SlipperData?,
	GetAllSlipperData: () -> { SharedConstants.SlipperData },
}

local SlipperManager: SlipperManagerModule = {
	Slippers = {},
	NextSlipperId = 1,
	IsInitialized = false,
} :: SlipperManagerModule

-- Private helpers

local function findSlipper(slipperId: number): SharedConstants.SlipperData?
	return SlipperManager.Slippers[slipperId]
end

-- Public API

function SlipperManager.Init(): ()
	SlipperManager.Slippers = {}
	SlipperManager.NextSlipperId = 1
	SlipperManager.IsInitialized = true
end

function SlipperManager.Cleanup(): ()
	SlipperManager.Slippers = {}
	SlipperManager.NextSlipperId = 1
	SlipperManager.IsInitialized = false
end

function SlipperManager.CreateSlipper(ownerUserId: number, origin: Vector3, direction: Vector3, chargePower: number): (boolean, string?, SharedConstants.SlipperData?)
	for _, slipper: SharedConstants.SlipperData in SlipperManager.Slippers do
		if slipper.OwnerUserId == ownerUserId and (slipper.State == SlipperState.Thrown or slipper.State == SlipperState.Landed) then
			return false, "Player already has an active slipper", nil
		end
	end

	local slipperId: number = SlipperManager.NextSlipperId
	SlipperManager.NextSlipperId += 1

	local slipperData: SharedConstants.SlipperData = {
		SlipperId = slipperId,
		OwnerUserId = ownerUserId,
		State = SlipperState.Thrown :: SharedConstants.SlipperState,
		Origin = origin,
		Direction = direction,
		ChargePower = chargePower,
		LandedPosition = nil,
		LastActiveTime = os.clock(),
	}

	SlipperManager.Slippers[slipperId] = slipperData
	return true, nil, slipperData
end

function SlipperManager.LandSlipper(slipperId: number, position: Vector3): (boolean, string?)
	local slipper: SharedConstants.SlipperData? = findSlipper(slipperId)
	if not slipper then
		return false, "Slipper not found"
	end

	if slipper.State ~= SlipperState.Thrown then
		return false, "Slipper is not Thrown"
	end

	slipper.State = SlipperState.Landed
	slipper.LandedPosition = position
	slipper.LastActiveTime = os.clock()

	return true, nil
end

function SlipperManager.RetrieveSlipper(playerUserId: number, slipperId: number): (boolean, string?)
	local slipper: SharedConstants.SlipperData? = findSlipper(slipperId)
	if not slipper then
		return false, "Slipper not found"
	end

	if slipper.State ~= SlipperState.Landed then
		return false, "Slipper is not Landed"
	end

	if slipper.OwnerUserId ~= playerUserId then
		return false, "Player does not own this slipper"
	end

	slipper.State = SlipperState.Retrieved
	slipper.LastActiveTime = os.clock()

	return true, nil
end

function SlipperManager.GetPlayerActiveSlipper(playerUserId: number): SharedConstants.SlipperData?
	for _, slipper: SharedConstants.SlipperData in SlipperManager.Slippers do
		if slipper.OwnerUserId == playerUserId and (slipper.State == SlipperState.Thrown or slipper.State == SlipperState.Landed) then
			return slipper
		end
	end
	return nil
end

function SlipperManager.GetSlipperData(slipperId: number): SharedConstants.SlipperData?
	return findSlipper(slipperId)
end

function SlipperManager.GetAllSlipperData(): { SharedConstants.SlipperData }
	local all: { SharedConstants.SlipperData } = {}
	for _, slipper: SharedConstants.SlipperData in SlipperManager.Slippers do
		table.insert(all, slipper)
	end
	return all
end

return SlipperManager
