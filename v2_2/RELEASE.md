# MineGuard V2.2 release record

**Status:** release candidate. V22-T1 to T20 are DONE on `main`. This record belongs to V22-T8 (owner Shabaz, moved from Danish on 2026-11-29).
**Code commit tested:** `30015c6` (branch `task/V22-T8-release`; the merge commit on `main` follows).
**Backup of the state before the defence upgrade:** tag `backup/v2.2-demo-2026-11-29` (main `03e01aa`).

SIMULATION ONLY. MineGuard is a simulation concept demonstrator at about TRL 3–4, not a validated landmine detector. Every mark is a *suspected anomaly*, indirect evidence only.

## What V2.2 delivers

| Task | Content | PR(s) |
|---|---|---|
| T1 | V2.2 plan, gate and task tracking | (initial plan) |
| T2 | Guide dashboard (web, from main and open PRs) | #139 #140 #142 |
| T3 | Map source and BITM site file (no imagery committed) | #144 |
| T4 | BITM satellite preview with credits | #147 |
| T5 | VIRTUAL mission overlay on the satellite view | #148 |
| T6 | BITM view buttons in V2.1 Mission Setup, offline fallback | #159 |
| T7 | Mac verification of the satellite view | #160 |
| T9 | Cut/fill map on the simulated LiDAR survey | #150 |
| T10 | Evaluation statistics and the wording rule | #154 |
| T11 | Field survey on BITM with hollow SUSPECTED marks | #156 |
| T12 | Relief layer (craters, trenches, foxhole-size pits) and soil movement | #157 |
| T13 | 3D Mission World on the real pipeline | #163 |
| T14 | Guided planning, live orthomosaic, cleaner 3D; freeze fix; clean view | #165 #166 #167 |
| T15 | Mission brief, VIRTUAL grid references, wind, airframe endurance, keep-out zones | #170 |
| T16 | Candidate SHA polygons and the survey report (HTML/PDF, CSV, GeoJSON) | #171 |
| T17 | Evidence drill-down on a suspected anomaly | #173 |
| T18 | Evaluation and impact window (curve, sensor capability, impact, roadmap) | #174 |
| T19 | Fictitious western-border plain scenery | #172 |
| T20 | Repo hygiene and documentation | #169 |
| T8 | This record, the demo scripts and acceptance | (this PR) |

## Test results

- **Mac** (macOS 27.2.1, MATLAB R2026b Update 1, Apple M5) at `30015c6`:
  - V2.1: 88 passed, 0 failed.
  - v2_2: 163 passed, 0 failed.
  - Log: `v2_2/evidence/V22-T8/regression_30015c6_mac.txt`.
  - An earlier run at `85be198` found one wording failure ("clear" in the impact tab); it was fixed in this PR.
- **Mac satellite checks (T7):** 102/102 short tests; tiles, credits, banner, VIRTUAL labels and both themes observed.
- **V2 suites:** NOT RUN on the Mac (overheating rule).
- **Windows:** NOT RUN. No Windows run was available in this session; Rahil or Danish can run it at this commit and add the log.
- **Live network-loss check of the offline schematic:** NOT RUN. It was skipped by Shabaz in T7; it is covered only by the simulated-failure test.

## Limitations (say these in every demo)

- **Virtual coordinates:** the drone route, the 3D field and its grid references are VIRTUAL. The 3D world uses a fictitious ocean origin (20° S, 75° E). The BITM satellite view shows real imagery with a VIRTUAL route.
- **Map terms:** no imagery is in the repository. The satellite view streams the Esri basemap with credits and needs internet; the 3D world works offline.
- **Detection is not validated.** The frozen V2 detector is unchanged.
  - V22-T10 flights: 0 of 13 targets.
  - 3D default run: 1 of 4 visible synthetic targets (95 % interval 1–81 %), about 127 false alarms per ha.
  - The clean view (score ≥ 0.90) contained none of the targets.
- **Simulated sensors:** RGB, thermal and LiDAR are simulated. GPR and magnetometer are future payloads. The metal-detector coil objective was dropped in V2.
- **Endurance model:** a simple simulated energy model with two airframe parameter sets, not measured aircraft.
- **Candidate SHAs:** recommendations for technical survey from indirect evidence. Never CHA, released or safe land.
- **No human-witnessed demo** is recorded in this release.

## How to run

```matlab
mineguard_setup
app = mgv22MissionWorld3D();          % 3D Mission World (main demo)
L = mgv21MissionControl();            % V2.1 app; BITM VIEWS for the satellite, field survey, cut/fill, relief and 3D buttons
```

Demo scripts:
- [docs/DEFENCE_DEMO_SCRIPT.md](docs/DEFENCE_DEMO_SCRIPT.md) (defence pitch)
- [docs/V22_DEMO_SCRIPT.md](docs/V22_DEMO_SCRIPT.md) (step-by-step tour)

Plan and research: [docs/DEFENCE_DEMO_PLAN.md](docs/DEFENCE_DEMO_PLAN.md).
