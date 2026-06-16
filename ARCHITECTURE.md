# Architecture Documentation

## 1. Design Principles

| Principle          | Description |
|--------------------|-------------|
| Server-authoritative | All game state lives on the server. Clients are display-only. |
| Strict typing       | Every module uses `--!strict` Luau for compile-time safety. |
| Separation of concerns | Systems (Round, Can, Tag) are independent controllers. |
| Anti-exploit first  | Every remote event handler validates inputs server-side. |
| Minimal Phase 1     | No system is built before its need is proven. |

## 2. Service Architecture

```
Game Script (RunService.Heartbeat)
    │
    ├── RoundController         (ServerScriptService/RoundSystem)
    │   └── RoundManager        (ServerScriptService/Services)
    │       └── TayaSelector    (ServerScriptService/Services)
    │
    ├── CanController           (ServerScriptService/CanSystem)    [stub]
    │
    └── TagController           (ServerScriptService/TagSystem)    [stub]
            │
            └── RemoteController (ReplicatedStorage/Remotes)
                    │
                    └── ClientController (StarterPlayerScripts)
```

### Data Flow

```
Client action
    → RemoteEvent.FireServer(payload)
    → Server handler validates payload
    → Server updates game state
    → Server fires RemoteEvent to all clients
    → ClientController updates local representation
```

## 3. Module Responsibilities

### SharedConstants (`ReplicatedStorage/Modules`)
- Type definitions (`PlayerData`, `RoundState`, etc.)
- Enum-like string tables (`RoundState`, `RemoteNames`)
- Game configuration constants
- No runtime logic — pure data

### RemoteController (`ReplicatedStorage/Remotes`)
- Creates all RemoteEvent/RemoteFunction instances at startup
- Provides getter functions for both server and client
- Single source of truth for remote references

### RoundManager (`ServerScriptService/Services`)
- Round state machine (Waiting → Playing → Ended)
- Player registry (join/leave tracking)
- Timer management
- Event dispatching (RoundStart, RoundEnd, RoundStateChanged)
- Anti-exploit: validates player count, state transitions, timing

### TayaSelector (`ServerScriptService/Services`)
- Implements taya selection strategies (Random, FirstTagged, Volunteer)
- Validates selected player is still in the game
- Provides query functions for current taya

### RoundController (`ServerScriptService/RoundSystem`)
- Glue between RunService heartbeats and RoundManager
- Handles PlayerAdded/PlayerRemoving lifecycle
- Starts the round loop

### CanController / TagController (`ServerScriptService/*/System`)
- Phase 1 stubs that log their interface
- Ready for Phase 2 implementation

### ClientController (`StarterPlayer/StarterPlayerScripts`)
- Connects to all RemoteEvents
- Minimal display logic
- Never holds authoritative game state

## 4. Anti-Exploit Strategy

| Vector                     | Mitigation |
|----------------------------|------------|
| R猛然发送RequestJoin        | Validate player exists in game, not already in round, rate-limit |
| Spam remote events         | Per-player cooldown on each remote |
| State transition cheating  | Server only transitions state; client cannot force changes |
| Speed / position hacks     | (Phase 2) Server validates movement via heartbeats |
| Teleport/distance abuse    | (Phase 2) Distance checks on tag/can interactions |

## 5. Round State Machine

```
                  PlayerAdded
                      │
                      ▼
        ┌─────────────────────────┐
        │   WaitingForPlayers     │ ◄──── PlayerRemoving (if < MinPlayers)
        └─────────┬───────────────┘
                  │ MinPlayers reached + timer expires
                  ▼
        ┌─────────────────────────┐
        │        Playing           │ ──── RoundTime expires → End
        └─────────┬───────────────┘
                  │ Win condition or timeout
                  ▼
        ┌─────────────────────────┐
        │         Ended           │ ──── EndTimer expires → WaitingForPlayers
        └─────────────────────────┘
```

## 6. Type Definitions

```luau
type PlayerData = {
    UserId: number,
    Name: string,
    Team: string,
    IsTaya: boolean,
    IsAlive: boolean,
    IsTagged: boolean,
}

type RoundState = "WaitingForPlayers" | "Playing" | "Ended"

type RoundConfig = {
    MinPlayers: number,
    MaxPlayers: number,
    RoundTime: number,
    WaitingTime: number,
    EndTime: number,
    TayaSelectionMethod: "Random" | "FirstTagged" | "Volunteer",
}
```

## 7. Remote Events Summary

| Name              | Direction      | Payload              | Purpose |
|-------------------|----------------|----------------------|---------|
| RequestJoin       | Client → Server| `UserId`             | Player requests to join |
| RoundStart        | Server → All   | `RoundConfig`        | Round has begun |
| RoundEnd          | Server → All   | `WinnerUserId`       | Round has ended |
| RoundStateChanged | Server → All   | `RoundState`         | Generic state broadcast |
| TayaSelected      | Server → All   | `TayaUserId`         | New taya announced |
| CanKicked         | Client → Server| `Position`           | Player kicked can (Phase 2) |
| PlayerTagged      | Server → All   | `TaggedUserId, TaggerUserId` | Tag event |
| PlayerFreed       | Server → All   | `FreedUserIds`       | Captured players freed |
