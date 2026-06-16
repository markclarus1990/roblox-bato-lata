# BATO LATA

A Roblox implementation of the classic Filipino kick-the-can game.

## Overview

**Bato Lata** (Tumbang Preso / Kick the Can) is a traditional Filipino outdoor game. One player is chosen as **Taya** (it) and guards a can placed in the center of the playing area. The other players attempt to knock the can over without being tagged by Taya.

### Core Loop

1. **Taya** patrols near the can inside a designated circle.
2. **Players** outside the circle try to hit the can with throwable objects (slippers, etc.).
3. If a player is tagged by Taya, they become the new **Taya** or are captured.
4. If the can is knocked over, all captured players are freed.
5. The game resets and continues until a win condition is met.

## Phase 1 – MVP

The goal of Phase 1 is a bootable round loop with player join, taya selection, and round state management. Can/tag/physics systems are stubbed.

### In Scope

- Project scaffolding (Rojo, folder structure)
- Shared type definitions and constants
- Round lifecycle (WaitingForPlayers → Playing → Ended)
- Taya selection (random pick)
- Remote event skeleton for client-server communication
- Server-authoritative architecture with anti-exploit hooks
- Player data tracking

### Out of Scope (Phase 2+)

- Can physics / kicking
- Tagging collision detection
- Throw line mechanics
- Map voting
- GUI / UI screens
- Power-ups or fire variants
- Leaderboard / stats persistence

## Project Structure

```
BatoLata/
├── default.project.json          # Rojo build map
├── PROJECT.md
├── ARCHITECTURE.md
└── src/
    ├── ReplicatedStorage/
    │   ├── Modules/
    │   │   └── SharedConstants.lua   # Types, enums, config
    │   └── Remotes/
    │       ├── RemoteNames.lua        # Remote event name constants
    │       └── RemoteController.lua   # Creates / wraps remotes
    ├── ServerScriptService/
    │   ├── Services/
    │   │   ├── RoundManager.lua       # Round state machine
    │   │   └── TayaSelector.lua       # Taya pick logic + validation
    │   ├── RoundSystem/
    │   │   └── RoundController.lua    # Binds manager to game lifecycle
    │   ├── CanSystem/
    │   │   └── CanController.lua      # Stub for can mechanics
    │   └── TagSystem/
    │       └── TagController.lua      # Stub for tag mechanics
    ├── StarterPlayer/
    │   └── StarterPlayerScripts/
    │       └── ClientController.lua   # Client-side remote listeners
    ├── StarterGui/                    # Reserved for UI (Phase 2)
    └── Workspace/
        ├── Maps/                      # Reserved
        ├── SpawnPoints/               # Reserved
        ├── CanSpawn/                  # Reserved
        └── ThrowLine/                 # Reserved
```

## Tech Stack

- **Runtime**: Roblox Luau
- **Tooling**: Rojo 7.x
- **Typing**: `--!strict` everywhere
- **Architecture**: Server-authoritative; clients are input-only
- **Anti-exploit**: Server-side validation on every remote invocation

## Running the Project

1. Install [Rojo](https://rojo.space)
2. Open `default.project.json` in Rojo or run `rojo build` to produce an `rbxlx`
3. Insert the produced place file into Roblox Studio
4. Test-play from Studio

## Development Workflow

```bash
rojo build -o BatoLata.rbxlx    # Build the place file
rojo serve                       # Live-sync to Studio
```
