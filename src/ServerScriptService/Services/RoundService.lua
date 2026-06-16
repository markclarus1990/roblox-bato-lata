--!strict
-- RoundService.lua
-- Top-level entry point for the Bato Lata game systems.
-- Place this Script in ServerScriptService to boot the game.
-- Initializes all systems in order: remotes → round → can → tag.

local RemoteController = require(script.Parent.Parent.Parent.ReplicatedStorage.Remotes.RemoteController)
local RoundController = require(script.Parent.Parent.RoundSystem.RoundController)
local CanController = require(script.Parent.Parent.CanSystem.CanController)
local SlipperController = require(script.Parent.Parent.SlipperSystem.SlipperController)
local TagController = require(script.Parent.Parent.TagSystem.TagController)

-- 1. Create all RemoteEvent instances
RemoteController.Init()

-- 2. Start round system (includes player lifecycle and state machine)
RoundController.Start()

-- 3. Start can system
CanController.Start()

-- 4. Start slipper throwing system
SlipperController.Start()

-- 5. Start tag system (stub in Phase 1)
TagController.Start()

print("Bato Lata — all systems initialized")
