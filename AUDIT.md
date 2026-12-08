# AUDIT — nyxv7 (Airjugglers FC / FootballGame)

Rojo project (`default.project.json`): `src/ReplicatedStorage`, `src/Workspace`,
`src/ServerScriptService`, `src/StarterPlayerScripts`, plus a committed
`FootballGame.rbxlx` place file. All game code is Lua (Luau), no `--!strict`
yet; new files add it. ~3,100 lines.

## Structure

### Shared (`src/ReplicatedStorage`)
- `Config.lua` — XP/level curve, pitch dims, kick constants, bot tuning,
  formations, duel arena, difficulty presets, penalty tuning.
- `RemoteDefs.lua` — creates the `Remotes` folder on the server, waits for it
  on the client. 13 remotes.

### Server (`src/ServerScriptService`)
- `Main.server.lua` — bootstrap: builds pitch, inits ball, loads data, wires remotes.
- `StadiumService.lua` — procedural pitch/goals/markings + goal sensors
  (also wires sensors on the synced `MatchPitch.rbxmx` so it does not double-build).
- `BallService.lua` — one global ball part, `Kick`, `ResetTo`, touch attribution.
- `MatchService.lua` — one shared 11v11 match vs AI: kickoff/halves/goals/
  timer/results/XP rewards.
- `AIService.lua` — anchored part-models moved by CFrame: chasers, keepers,
  pass/shoot/tackle decisions.
- `DuelService.lua` — 1v1 walled arena at X=1000 (vs AI or via queue).
- `MatchmakingService.lua` — 2-player queue into `DuelService`.
- `PenaltyService.lua` — best-of-5 shootout vs AI (taker or keeper role).
- `PlayerDataService.lua` — DataStore load/save (1 retry), leaderstats.
- `ProgressionService.lua` — XP, diamonds, snapshot for `GetPlayerData`.

### Client (`src/StarterPlayerScripts`)
- `Main.client.lua` — boots the four controllers.
- `UIController.lua` (709 lines) — welcome prompt, menu, mode select, duel/
  penalty panels, settings toggles, match HUD, toasts.
- `KickController.lua` — E **or** F fires one flat kick; KICK touch button.
- `TutorialController.lua` — stage framework only, no tutorial content yet.
- `PenaltyController.lua` — R shoot / A-D-W dive during shootouts.

## What works

- Pitch build + goal sensors (runtime or rbxmx), scoreboard, match phases.
- 11v11 vs AI bots with formation, chasers, keeper dives, pass/shoot/tackle AI.
- Duel arena vs AI (3 difficulties) and a real-player queue.
- Penalty shootout state machine (broken at resolve — see bugs).
- XP/level/diamonds with leaderstats and autosave every 120 s.

## What is broken (root causes)

1. **CRASH — every 11v11 match.** `MatchService.update` reads `possessionTimer`
   at line ~173 but `local possessionTimer = 0` is declared at line ~250,
   *after* the function. The reference binds to a nil global and
   `possessionTimer -= dt` throws on the first Heartbeat. The match loop never
   ran in this revision.
2. **CRASH — penalty shootout never compiled.** `PenaltyService.lua` line
   ~134 has an `if scored then ... else ...` with a missing `end` — the file
   fails to parse (`luau-compile` verified at HEAD). On top of that,
   `resolveShot` calls `checkEnd()` and `checkEnd` calls `finish()`, both
   `local function`s declared *after* their call sites → nil globals even if
   it parsed. The shootout could never run.
2b. **CRASH — DuelService never compiled either.** Line ~98:
   `table.clear and table.clear(AIService.GetBots())` is not a valid
   statement — parse error (`luau-compile` verified at HEAD). 1v1 duels and
   the matchmaking queue were dead on arrival.
3. **Goals stat double-counted.** `MatchService.OnGoal` does
   `data.Stats.Goals += 1` and `endMatch` adds `m.PlayerGoals` again.
4. **Shared singletons collide across modes.** One ball and one AI bot list
   serve the pitch, duel arena and penalties. `DuelService` teleports the same
   ball to X=1000 and `endDuel` destroys `AIService.GetBots()` models — a duel
   or shootout started during a match corrupts it. No cross-mode lock exists.
5. **No kick gating.** `KickBall` accepts any Vector3 at full power; E and F
   do the same thing; no charge, pass, lob, through, tackle or keeper actions.
6. **No dribble model.** The ball is a free physics ball; possession is only a
   coarse "nearest entity" attribute computed in the (crashing) match loop.
   Ball network ownership is never asserted — clients can exploit physics.
7. **DataStore hardening missing.** No session lock, no versioning/migration
   beyond a `Version` field, single retry, `SetAsync` (no UpdateAsync).
8. **Shootout input conflicts.** PenaltyController uses R/A/D/W which will
   clash with the Phase-1 control map unless a modal flag suppresses them.
9. **Menu stubs.** TRAINING / BATTLE PASS / CUSTOMIZE open a
   "coming in Stage X" notice. Tutorial has no stages. (Marked TODO in code.)
10. **`DuelService` ball conflicts with kick hint radius** — `KickController`
    searches `MatchPitch/Entities` only, so the ball is invisible to the
    client inside the duel arena (ball lives wherever it was last reset).
11. **Minor:** unused `white` in `StadiumService.buildPenaltyBox`;
    dead `m.stage` check in `UIController.buildModes`; `MatchState` is
    broadcast to every client even when idle (harmless, single-session).

## What I will keep / extend (no rewrites)

- `StadiumService`, `AIService` bot brain and arena geometry, `RemoteDefs`
  pattern, `PlayerDataService`/`ProgressionService` API surface, UIController
  screen system, PenaltyService state machine (after the forward-decl fix),
  TutorialController stage framework, procedural-everything style (no rbxm
  assets required).

## What changes per phase

- **Phase 1** — BallService possession/dribble/ownership hardening, new
  `ActionService` (validated+rate-limited action router), full control map
  (rebindable+saved, touch buttons, gamepad), `Config/Assets.luau` +
  `ASSETS_NEEDED.md`, dribble animation slots, fix bugs 1-4, 10.
- **Phase 2** — positions + 6-stat model + OVR + card reveal.
- **Phase 3** — real tutorial stages, training drills, 5v5, match flow
  (restarts/golden goal/results/rematch), AI difficulty targets + logging.
- **Phase 4** — data-driven skill registry + effects + counters.
- **Phase 5** — battle pass, MarketplaceService receipts, DataStore locking/
  migration.
- **Phase 6** — loading screen, loadout/pass/shop/card/HUD polish, quests,
  match stats, replays, leaderboards, AFK, private matches, mobile scaling.

## Known limits of this audit

No Roblox Studio / game runtime is available here, so "works" means the code
path reads as correct — bugs 1 and 2 are static-analysis findings, not runtime
observations. Everything testable only in Studio is on the manual checklist.
