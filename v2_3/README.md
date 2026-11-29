# MineGuard V2.3: 3D mission world (planned)

**Update 2026-11-29:** for Shabaz's demo, V23-T1 to T3 were delivered early in V2.2 as **V22-T13** (3D mission world) and **V22-T14** (guided planning, live orthomosaic, cleaner 3D), both DONE on `main`. The defence features (mission brief and constraints, candidate SHA and survey report, evidence drill-down, evaluation and honesty screens, terrain realism) are planned as **V22-T15 to V22-T19** ([defence demo plan](../v2_2/docs/DEFENCE_DEMO_PLAN.md)). V2.3 keeps whatever is left after those (V23-T4 Windows acceptance and anything not delivered).

**Status:** planned, not started. V2.3 starts when **V22-T8** (V2.2 Windows acceptance and release) is DONE on `main`. Until then this folder holds only the plan.

**Goal:** a game-style 3D view of the VIRTUAL survey field. You set the take-off point and the survey grid in 3D, watch the simulated drone fly and scan, then see suspected marks and the evaluation, all on the same V2.1 pipeline (engine, simulated sensors, frozen detector, private targets, T10 statistics). The look borrows generic open-world map patterns (waypoints, route line, minimap, camera modes, HUD), not any game's map or art.

**Design and research:** [research/V23_3D_WORLD_DESIGN.md](research/V23_3D_WORLD_DESIGN.md). It covers options A–E, the Mac prototype numbers, rules and limits.

## Tasks (draft; owners and order confirmed by Shabaz)

| Task | Owner | Depends on | Content |
|---|---|---|---|
| V23-T1 | Shabaz's Claude | V22-T8 | 3D world view: terrain, objects, cameras, HUD, minimap, lighting presets, banner |
| V23-T2 | Shabaz's Claude | V23-T1 | 3D planner: take-off pin, field corners, grid (altitude, overlap, heading), live preview, validation, LOCK |
| V23-T3 | Shabaz's Claude | V23-T2 | Fly and results: pose following, footprint, LiDAR sprinkle, coverage paint, suspected marks, evaluation toggle, relief drape, replay; V2.1 button |
| V23-T4 | Danish's Claude | V23-T3 | Windows acceptance, full regression, demo script, V2.3 release record |

**When V2.3 starts:** a plan PR adds `v2_3/tasks/manifest.json` and `status.json`, prompts, and gate and dashboard support for `V23-Tn`, following the V2.2 pattern. The rules stay the same: the owner builds, self-reviews and merges; dependencies must be DONE; and tests that were not run are reported as NOT RUN.

**Rules carried over:**
- SIMULATION/VIRTUAL labels throughout.
- Truth only behind the evaluation toggle.
- No real imagery or elevation in the 3D world, and no imagery files in the repository.
- No coordinate export.
- V2 engine and detector unchanged.
- Results use the "suspected anomaly" wording.
