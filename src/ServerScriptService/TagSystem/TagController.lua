--!strict
-- TagController.lua [STUB]
-- Phase 1 placeholder for the tag / capture system.
-- Will handle tag detection, player capture, and freeing in Phase 2.

local SharedConstants = require(script.Parent.Parent.Parent.ReplicatedStorage.Modules.SharedConstants)
local RemoteController = require(script.Parent.Parent.Parent.ReplicatedStorage.Remotes.RemoteController)

local TagController = {
	IsInitialized = false,

	Start = function(): ()
		warn("TagController: Phase 1 stub — no tag logic loaded")
		TagController.IsInitialized = true
	end,

	Stop = function(): ()
		TagController.IsInitialized = false
	end,
}

return TagController
