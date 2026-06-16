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
    ├── CanController           (ServerScriptService/CanSystem)
    │   └── CanManager          (ServerScriptService/Services)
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
- Type definitions (`PlayerData`, `RoundState`, `RoundContext`, `RoundEndReason`, `CanState`, `CanData`, `CanTransition`, `CanConfig`, etc.)
- Enum-like string tables (`RoundState`, `RemoteNames`, `RoundEndReason`, `CanState`)
- Game configuration constants
- No runtime logic — pure data

### RemoteController (`ReplicatedStorage/Remotes`)
- Creates all RemoteEvent/RemoteFunction instances at startup
- Provides getter functions for both server and client
- Single source of truth for remote references

### RoundManager (`ServerScriptService/Services`)
- 6-state round state machine (WaitingForPlayers → Intermission → SelectingTaya → RoundStarting → RoundActive → RoundEnding)
- Participant registry and spectator registry (join/leave tracking)
- Timer management via `RoundContext`
- Event dispatching (`RoundStart`, `RoundEnd`, `RoundStateChanged`, `TayaSelected`, `RoundCountdown`)
- `RoundContext` structure holds round-scoped state (round number, timers, selected taya, end reason)
- `JoinLockedStates` table controls per-state join policy (active vs spectator)
- Lifecycle hooks: `OnRoundStarted(context)` and `OnRoundEnded(reason)` for external systems
- Anti-exploit: validates player count, state transitions, timing, join policy

### TayaSelector (`ServerScriptService/Services`)
- Implements taya selection strategies (Random, FirstTagged, Volunteer)
- Validates selected player is still in the game
- Provides query functions for current taya

### RoundController (`ServerScriptService/RoundSystem`)
- Glue between RunService heartbeats and RoundManager
- Handles PlayerAdded/PlayerRemoving lifecycle
- Starts the round loop
- Rate-limits join requests (2s cooldown)

### CanManager (`ServerScriptService/Services`)
- Pure can state machine — no networking or broadcasting
- Can registry: tracks all cans via `CanData` (CanId, Position, CanType, State, ResetTimer, etc.)
- Can state transitions: Standing → KnockedDown → Resetting → Standing
- `SpawnCans(context)` — creates can entries from spawn positions, returns spawned data
- `DespawnCans()` — clears can registry
- `HitCan(hitterUserId, canId, hitPosition?)` — validates and processes a can knockdown (server-only API, designed for future slipper system)
- `TryStartReset(playerUserId, canId)` — validates and begins can reset (state must be KnockedDown)
- `TryCancelReset(canId)` — aborts an active reset, returns can to KnockedDown
- `Tick(dt)` — processes per-can reset timers, returns list of `CanTransition` for completed transitions
- Query functions: `GetCanData`, `GetAllCanData`, `GetCansByState`
- Anti-exploit: validates can state at every transition, per-can state machine prevents double-reset, range validation delegated to CanController

### CanController (`ServerScriptService/CanSystem`)
- Orchestration layer — owns all networking and broadcasting
- Reads Part-based spawn positions from `Workspace.CanSpawn` folder at boot
- Wires into `RoundManager.OnRoundStarted` → calls `CanManager.SpawnCans`, broadcasts `CanSpawned` per can
- Wires into `RoundManager.OnRoundEnded` → calls `CanManager.DespawnCans`
- Handles `RequestCanReset` remote: validates payload, Taya identity, round state, distance, rate limits; calls `CanManager.TryStartReset`; broadcasts `CanResetStarted` on success
- Drives `CanManager.Tick` via Heartbeat; processes returned transitions and broadcasts `CanResetCompleted` / `CanResetCancelled`
- Rate-limits reset requests (1s cooldown per player)

### TagController (`ServerScriptService/TagSystem`)
- Phase 1 stub — ready for Phase 2 implementation
- Can wire into `RoundManager.OnRoundStarted` / `OnRoundEnded` hooks

### ClientController (`StarterPlayer/StarterPlayerScripts`)
- Connects to all RemoteEvents
- Tracks current round state, spectator status, and can state locally
- Maintains local `cans` table (purely reactive display view)
- Never holds authoritative game state

## 4. Anti-Exploit Strategy

| Vector                     | Mitigation |
|----------------------------|------------|
| Join spam                  | Validate player exists in game, not already in round/spectators, rate-limit |
| Spam remote events         | Per-player cooldown on each remote |
| State transition cheating  | Server only transitions state; client cannot force changes |
| Join during locked states  | `JoinLockedStates` table routes joining players to spectator pool |
| Fake can knockdown         | `HitCan()` is server-only API — no remote allows client-initiated knockdown. `CanKicked` is reserved but unwired. |
| Reset without being Taya   | CanController validates `TayaSelector.CurrentTayaUserId` before calling CanManager |
| Reset a Standing can       | CanManager `TryStartReset()` validates state is `KnockedDown` |
| Reset from across the map  | CanController validates distance: player RootPart to Can Position within `CanConfig.ResetRange` |
| Reset during wrong round   | CanController checks `RoundManager.CurrentState == RoundActive` |
| Spam reset requests        | Per-player 1s cooldown on `RequestCanReset` |
| Double-reset exploit       | Per-can state machine: can must be `KnockedDown` to enter `Resetting` |
| Taya leaves mid-reset      | Next Tick transitions can back to `KnockedDown` via cancel (or round ends via RemovePlayer) |
| Spectator interacts        | CanController validates player is in `Players` map (not `Spectators`) |
| Speed / position hacks     | (Phase 2) Server validates movement via heartbeats |
| Teleport/distance abuse    | (Phase 2) Distance checks on tag/can interactions |

## 5. Round State Machine

```
                  PlayerAdded
                      │
                      ▼
        ┌─────────────────────────┐
        │   WaitingForPlayers     │ ◄──── PlayerRemoving (if < MinPlayers, from Intermission)
        └─────────┬───────────────┘
                  │ MinPlayers reached + timer expires
                  ▼
        ┌─────────────────────────┐
        │      Intermission        │ ◄──── Taya selection failure
        └─────────┬───────────────┘
                  │ Timer expires
                  ▼
        ┌─────────────────────────┐
        │     SelectingTaya       │  (instant — no timer)
        └─────────┬───────────────┘
                  │ Taya selected
                  ▼
        ┌─────────────────────────┐
        │     RoundStarting       │  (countdown: 5, 4, 3, 2, 1)
        └─────────┬───────────────┘
                  │ Countdown done
                  ▼
        ┌─────────────────────────┐
        │      RoundActive        │ ──── RoundTime expires → End
        └─────────┬───────────────┘
                  │ Timeout / win condition / < MinPlayers
                  ▼
        ┌─────────────────────────┐
        │      RoundEnding        │ ──── EndTimer expires → WaitingForPlayers
        └─────────────────────────┘
```

### State Details

| State | Purpose | Join Policy | Duration |
|---|---|---|---|
| `WaitingForPlayers` | Lobby — collect players, countdown to start | Active participant | `Config.WaitingTime` (30s) |
| `Intermission` | Buffer — lobby UI, player count confirmation | Spectator | `Config.IntermissionTime` (5s) |
| `SelectingTaya` | Server selects Taya via TayaSelector, broadcast result | Locked | Instant (one tick) |
| `RoundStarting` | Pre-round countdown (3-2-1-GO!) | Locked | `Config.RoundStartingTime` (5s) |
| `RoundActive` | Core gameplay — can throwing, tagging, can reset | Locked | `Config.RoundTime` (300s) |
| `RoundEnding` | Post-round results, cleanup, promote spectators | Locked | `Config.EndTime` (10s) |

### Edge Cases

| Scenario | Behavior |
|---|---|
| Player count drops below MinPlayers during Intermission | Transition back to WaitingForPlayers |
| Player count drops below MinPlayers during RoundActive/RoundStarting/SelectingTaya/RoundEnding | End round with reason `NotEnoughPlayers` |
| Taya disconnects before RoundActive | Clear taya; round continues without taya or ends depending on count |
| Player joins during locked state | Added to `Spectators` table, promoted at next WaitingForPlayers |
| All players disconnect | State machine returns to WaitingForPlayers with empty player list |

## 6. Spectator Model

Players who join during locked states (`SelectingTaya`, `RoundStarting`, `RoundActive`, `RoundEnding`) are placed in a separate `Spectators` table rather than the active `Players` table.

| Event | Behavior |
|---|---|
| Player joins during `WaitingForPlayers` or `Intermission` | Added to `Players` map as active participant |
| Player joins during `SelectingTaya` / `RoundStarting` / `RoundActive` / `RoundEnding` | Added to `Spectators` map, `IsSpectator = true`, not in participant pool, not eligible for Taya |
| State transitions to `WaitingForPlayers` (from RoundEnding) | All spectators promoted → moved into `Players` map, `IsSpectator = false` |
| Spectator leaves | Removed from Spectators, cleaned up normally |

## 7. Type Definitions

```luau
type PlayerData = {
    UserId: number,
    Name: string,
    Team: string,
    IsTaya: boolean,
    IsAlive: boolean,
    IsTagged: boolean,
    IsSpectator: boolean,
}

type PlayerMap = { [number]: PlayerData }

type RoundState = "WaitingForPlayers" | "Intermission" | "SelectingTaya" | "RoundStarting" | "RoundActive" | "RoundEnding"

type RoundEndReason = "TimeUp" | "NotEnoughPlayers" | "TayaTagged" | "AllFreed" | "ForceEnded"

type RoundContext = {
    RoundNumber: number,
    StartTime: number,
    Timer: number,
    RoundTimer: number,
    SelectedTayaUserId: number,
    EndReason: RoundEndReason,
    ParticipantIds: { number },
    ParticipantCount: number,
}

type GameConfig = {
    MinPlayers: number,
    MaxPlayers: number,
    RoundTime: number,
    WaitingTime: number,
    IntermissionTime: number,
    RoundStartingTime: number,
    EndTime: number,
    HeartbeatRate: number,
    TayaSelectionMethod: "Random" | "FirstTagged" | "Volunteer",
}

type CanState = "Standing" | "KnockedDown" | "Resetting"

type CanData = {
    CanId: number,
    Position: CFrame,
    CanType: string,
    State: CanState,
    KnockedDownByUserId: number,
    ResetterUserId: number,
    ResetTimer: number,
    LastStateChangeTime: number,
}

type CanTransition = {
    CanId: number,
    FromState: CanState,
    ToState: CanState,
    Reason: string,
}

type CanConfig = {
    ResetTime: number,
    ResetRange: number,
    HitRange: number,
    MaxCans: number,
}
```

## 8. Can State Machine

```
                    ┌──────────┐
                    │  Spawned  │  (broadcast: CanSpawned)
                    └────┬─────┘
                         │
                         ▼
              ┌──────────────────────┐
         ┌─── │       Standing       │ ◄──── ResetTimer expires
         │    └──────────┬───────────┘        (broadcast: CanResetCompleted)
         │               │ HitCan() (server-only API, future slipper)
         │               ▼
         │    ┌──────────────────────┐
         │    │     KnockedDown      │ ◄──── CancelReset / interrupt
         │    └──────────┬───────────┘        (broadcast: CanResetCancelled)
         │               │ Taya presses interact → RequestCanReset
         │               ▼
         │    ┌──────────────────────┐
         │    │      Resetting       │ ──── Tick() → ResetTimer expires
         │    └──────────────────────┘        (broadcast: CanResetCompleted)
         │               │
         │               │ Timer expires
         │               ▼
         └───────────────┘
```

**Phase 1 MVP:** `CanConfig.MaxCans = 1` — traditional Tumbang Preso single can. The state machine supports multi-can via config change.

## 9. Slipper System

SlipperController broadcasts `CanKnockedDown` in this implementation because it owns collision detection. **Future versions should move all Can-related broadcasts** (`CanKnockedDown`, `CanSpawned`, `CanResetStarted`, `CanResetCompleted`, `CanResetCancelled`) **back into CanController**, making it the sole broadcasting authority for can state.

### Architecture

```
SlipperController (ServerScriptService/SlipperSystem)
    └── SlipperManager (ServerScriptService/Services)
            └── CanManager.HitCan()  — collision bridge only
```

- **SlipperManager**: Pure state machine. Registry, per-slipper state, validation. No remotes, no Part creation, no broadcasting.
- **SlipperController**: Orchestration. Creates/destroys projectile Parts server-side, handles `RequestThrow`/`RequestRetrieve` remotes, monitors velocity on Heartbeat, broadcasts events.

### Slipper State Machine

```
                    ┌──────────┐
                    │  Thrown  │  projectile Part in flight, server-owned
                    └────┬─────┘
                         │ velocity ≈ 0 OR Touched terrain/can
                         ▼
                    ┌──────────┐
              ┌──── │  Landed  │  projectile at rest, awaiting retrieval
              │     └────┬─────┘
              │          │ RequestRetrieve (OwnerUserId + State + Distance)
              │          ▼
              │     ┌──────────┐
              │     │Retrieved │  terminal — entry cleaned up after broadcast
              │     └──────────┘
```

### Projectile Lifecycle

1. `RequestThrow` received → server validates origin (HumanoidRootPart, throw line proximity, no active slipper)
2. Server creates a `Part` (server-owned, no `SetNetworkOwner`), sets `AssemblyLinearVelocity`, parents to `Workspace`
3. Server broadcasts `SlipperThrown`
4. Heartbeat monitors projectile velocity for anti-exploit (speed > MaxVelocity → force-land) and auto-land (velocity < threshold for 3 ticks)
5. `Touched` fires on collision → `+` distance validation against Standing can positions → if valid, `CanManager.HitCan()` called and `CanKnockedDown` broadcast
6. On any landing: `SlipperManager.LandSlipper()`, destroy Part, broadcast `SlipperLanded`
7. `RequestRetrieve` received → validates OwnerUserId, State == Landed, Distance ≤ RetrieveRange → `SlipperManager.RetrieveSlipper()`, destroy Part, broadcast `SlipperRetrieved`

### Remote Events (Slipper)

| Name | Direction | Payload | Purpose |
|------|-----------|---------|---------|
| `RequestThrow` | Client → Server | `{ ChargePower }` | Player initiates throw |
| `SlipperThrown` | Server → All | `{ SlipperId, ThrowerUserId, Origin, Direction }` | Broadcast new projectile |
| `SlipperLanded` | Server → All | `{ SlipperId, Position }` | Projectile came to rest |
| `RequestRetrieve` | Client → Server | `{ SlipperId }` | Player picks up slipper |
| `SlipperRetrieved` | Server → All | `{ SlipperId, PlayerUserId }` | Slipper picked up |

### Anti-Exploit (Slipper)

| Vector | Mitigation |
|--------|------------|
| Fake throw position | Server captures `HumanoidRootPart.Position` at `RequestThrow` time; client payload ignored |
| Throw from across map | Server validates HumanoidRootPart within `ThrowRange` of any `Workspace.ThrowLine/` Part |
| Speed/force cheating | Server clamps `ChargePower` and computes `AssemblyLinearVelocity`; client cannot control velocity directly |
| Velocity boost | Heartbeat monitors `Velocity.Magnitude > MaxVelocity` → force-land |
| Double-throw | `SlipperManager` enforces one active `Thrown` or `Landed` slipper per player |
| Fake retrieval | Three checks: `OwnerUserId` match, `State == Landed`, distance ≤ `RetrieveRange` |
| Collision spoofing | `Touched` + distance validation `≤ CanConfig.HitRange` before `CanManager.HitCan()` |
| Spam throw/retrieve | Per-player cooldowns: 2s on throw, 1s on retrieve |
| Wrong round state | Controller checks `RoundManager.CurrentState == RoundActive` |
| Spectator throws | Controller validates participant status |

### SlipperConfig

| Field | Default | Notes |
|-------|---------|-------|
| `MinCharge` | 1 | Clamp floor |
| `MaxCharge` | 100 | Clamp ceiling |
| `BaseSpeed` | 60 | velocity = `BaseSpeed * (chargePower / MaxCharge)` |
| `RetrieveRange` | 10 | Studs |
| `ThrowRange` | 5 | Max distance from throw line for valid throw |
| `MaxVelocity` | 120 | ~2× BaseSpeed at max charge |
| `MaxActiveThrowers` | 1 | Phase 1 — one per player |

## 10. Remote Events Summary

| Name              | Direction      | Payload              | Purpose |
|-------------------|----------------|----------------------|---------|
| RequestJoin       | Client → Server| `UserId`             | Player requests to join |
| RoundStart        | Server → All   | `{ RoundTime }`      | RoundActive has begun |
| RoundEnd          | Server → All   | `{ Reason }`         | Round has ended (reason is RoundEndReason) |
| RoundStateChanged | Server → All   | `RoundState`         | Generic state broadcast (all 6 states) |
| TayaSelected      | Server → All   | `TayaUserId`         | Taya announced during SelectingTaya |
| RoundCountdown    | Server → All   | `{ TimeLeft }`       | Integer countdown during RoundStarting |
| CanSpawned        | Server → All   | `{ CanId, Position, CanType }` | A can has been spawned at round start |
| CanKnockedDown    | Server → All   | `{ CanId, KnockedDownByUserId }` | A can was knocked down |
| CanResetStarted   | Server → All   | `{ CanId, ResetterUserId, ResetDuration }` | Taya began resetting a can |
| CanResetCompleted | Server → All   | `{ CanId }`          | Can reset finished, can is Standing |
| CanResetCancelled | Server → All   | `{ CanId, Reason }`  | Can reset was interrupted |
| RequestCanReset   | Client → Server| `{ CanId }`          | Taya requests to reset a knocked-down can |
| CanKicked         | Client → Server| `Position`           | [Reserved — Phase 2 slipper system] |
| PlayerTagged      | Server → All   | `TaggedUserId, TaggerUserId` | Tag event |
| PlayerFreed       | Server → All   | `FreedUserIds`       | Captured players freed |
| RequestThrow      | Client → Server| `{ ChargePower }`    | Player throws slipper |
| SlipperThrown     | Server → All   | `{ SlipperId, ThrowerUserId, Origin, Direction }` | Slipper projectile created |
| SlipperLanded     | Server → All   | `{ SlipperId, Position }` | Slipper came to rest |
| RequestRetrieve   | Client → Server| `{ SlipperId }`      | Player retrieves slipper |
| SlipperRetrieved  | Server → All   | `{ SlipperId, PlayerUserId }` | Slipper picked up |

## 11. Lifecycle Hooks

RoundManager exposes two function slots that external systems (Can, Tag) can set during initialization:

```luau
RoundManager.OnRoundStarted = function(context: RoundContext): ()
    -- Called when RoundActive begins.
    -- context contains RoundTimer, ParticipantIds, SelectedTayaUserId, etc.
    -- CanController: spawns cans, broadcasts CanSpawned
end

RoundManager.OnRoundEnded = function(reason: RoundEndReason): ()
    -- Called when RoundEnding begins.
    -- reason indicates why the round ended (TimeUp, NotEnoughPlayers, etc.)
    -- CanController: despawns all cans
end
```

Both hooks are wrapped in `pcall()` so errors in external hooks do not break the state machine.

## 12. Can Spawn Positions

- Spawn positions are defined by `Part` instances inside `Workspace.CanSpawn` folder
- CanController reads `Part.CFrame` at boot
- Phase 1 expects exactly one Part for the single-can traditional layout
- Future maps: each map in `Workspace.Maps.*` has its own `CanSpawn` folder
- Can type assignment: `MaxCans` cans are created, types cycle through `CanTypes` (Standard, Standard, Golden, Standard, Standard, Explosive)
