--!strict
-- CanController.lua [STUB]
-- Phase 1 placeholder for the can physics system.
-- Will handle can spawning, kick detection, and can reset in Phase 2.

local SharedConstants = require(script.Parent.Parent.Parent.ReplicatedStorage.Modules.SharedConstants)
local RemoteController = require(script.Parent.Parent.Parent.ReplicatedStorage.Remotes.RemoteController)

local CanController = {
	IsInitialized = false,

	Start = function(): ()
		warn("CanController: Phase 1 stub — no can logic loaded")
		CanController.IsInitialized = true
	end,

	Stop = function(): ()
		CanController.IsInitialized = false
	end,
}

return CanController
