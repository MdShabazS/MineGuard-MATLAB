# 3D mission world: research and design (proposal, 2026-11-28)

**Request (Shabaz):** a game-style 3D world, with an open-world map as the reference. In it you set the grid, choose where the drone takes off, and watch it scan, while staying with MineGuard's problem statement and method.

**Status:** planned as **V2.3**, decided by Shabaz on 2026-11-28. V2.3 starts after V22-T8 is DONE. Nothing is built yet. The task list is in `v2_3/README.md`.

## 1. Fit with the problem statement and method

MineGuard is a **simulation concept demonstrator**. A drone surveys a field, and the frozen detector reports **suspected anomalies** as **indirect evidence**. The method is:

1. plan a survey;
2. lock private synthetic targets;
3. fly with simulated RGB, thermal and LiDAR sensors;
4. detect;
5. evaluate afterwards against the hidden answer key, with honest statistics (V22-T10).

The 3D world is **a new view and a new planner on top of the same pipeline**. It is not a new simulator.

| Rule | How the 3D world keeps it |
|---|---|
| One source of truth | It draws the V2.1 world mesh and objects (`mgv21.scenario.buildWorld`). It flies `mgv2.engine.MissionEngine` with `SensorSystem` and the frozen `AnomalyDetector`. It plans through `mgv21.scenario.validateSurvey` and `buildPublicMission`. The engine and detector are not changed. |
| Truth hidden | Synthetic targets are locked privately (`mgv21.placement.lockScenario`). They appear only behind the evaluation toggle after the run, as in V2.1 and T11. |
| Wording | Everything is labelled SIMULATION / VIRTUAL. Results use `mgv22.wording` ("suspected anomaly, indirect evidence only"), never "mine found", "clear" or "safe". |
| Real imagery | The 3D world is the **virtual field**. It drapes no real BITM imagery and has no real elevation, so the V22-T3 "no imagery in the repository" rule and the Esri terms are not touched. The link to BITM stays the 2D satellite view (T4/T5/T11). |
| No coordinate export | No export of marks as coordinates. |

## 2. What we take from open-world game maps (patterns only)

Open-world games, including the recent GTA VI previews, made a few map ideas familiar. These include:
- a minimap that can stay on screen or fade;
- quick waypoints in distinct colours;
- a route line to follow;
- buildings and terrain drawn raised in 3D rather than flat ([GTA Boom](https://www.gtaboom.com/gta-6-minimap-c6d7), [allthings.how](https://allthings.how/gta-6-mini-map-how-the-new-gps-changes-police-chases/), [giga.de](https://www.giga.de/games/gta-6-wirkt-groesser-und-lebendiger-als-je-zuvor-neue-details-zur-karte--01J5QX02WHKRGN95QG6SXQ2NSC)).

These come from previews and fan sources and are not official. Either way, we use only the **generic interaction patterns**:

| Game pattern | MineGuard version |
|---|---|
| Full map with zoom and pan, plus a corner minimap | Main 3D view, plus a 2D top-down minimap with north arrow, drone heading and field outline |
| Quick waypoints in distinct colours | **Take-off pin** (yellow star), **field corners** (orange), **look-at pins**; each placed by clicking the 3D terrain |
| Route line to follow | The planned lawnmower route drawn at flight altitude, with a "curtain" down to the ground and the next-waypoint arrow |
| Raised 3D buildings and terrain | The V2.1 terrain mesh with lighting; rocks, bushes, poles and landmarks as 3D shapes |
| Camera modes | Orbit, **chase** (behind the drone), **top-down** and **sensor view** (the RGB camera's look-down) |
| HUD | Altitude AGL, speed, phase, battery/time left, coverage %, number of suspected marks |
| Time and weather | The V2 environment presets (DAY_CLEAR, OVERCAST, LOW_CONTRAST) as sky colour, light and haze |

**Not copied:** no GTA map, place names, art, icons, fonts, music or UI style, and no recreation of any game. The look is MineGuard's own.

## 3. Options evaluated

| Option | Verdict | Why |
|---|---|---|
| **A. MATLAB 3D graphics** (`uifigure`, `uiaxes`, `patch`/`surf`, lights, picking) | **Chosen** | Base MATLAB, so it works on the Mac and on Windows. Full control of picking, HUD and cameras. Proven by the prototype in section 6. |
| B. `uavScenario` + `show3D` (UAV Toolbox, installed) | Use parts only | It supports custom meshes, one terrain and a mounted LiDAR ([addMesh](https://www.mathworks.com/help/uav/ref/uavscenario.addmesh.html), [UAV Scenario tutorial](https://www.mathworks.com/help/uav/ug/uav-scenario-tutorial.html), [uavLidarPointCloudGenerator](https://it.mathworks.com/help/uav/ref/uavlidarpointcloudgenerator-system-object.html)). But our sensors already live in `mgv2.sensors`, and `show3D` gives less UI control. Keep it in reserve for a LiDAR point-cloud panel. |
| C. Unreal Engine via UAV Toolbox (`sim3d`) | Not now | The MathWorks docs say the 3D simulation engine is not supported on Mac ([requirements](https://au.mathworks.com/help/uav/ug/3d-visualization-engine-requirements.html), [Answers](https://ch.mathworks.com/matlabcentral/answers/856975-3d-simulation-engine-interface-is-not-supported-on-the-maci64-platform)). The File Exchange interface lists Apple Silicon ([File Exchange](https://www.mathworks.com/matlabcentral/fileexchange/80275-uav-toolbox-interface-for-unreal-engine-projects)), but it is for co-simulation with Simulink, which is not installed on this Mac. It also needs a large download. A possible later Windows-only extra. |
| D. `geoglobe` 3D globe of real BITM | Not available | Not in base MATLAB here (`exist('geoglobe') = 0`), and the Mapping Toolbox is not licensed. |
| E. Real DEM + satellite drape of BITM | No | No approved DEM. Draping downloaded tiles would mean storing or redistributing imagery, against V22-T3 and the Esri terms. |

## 4. Design

### Window

- **Centre:** the 3D view.
- **Top-left:** the minimap.
- **Top:** the HUD strip.
- **Right:** a panel with tabs **Plan · Fly · Results**.
- **Banner:** "VIRTUAL 3D TRAINING WORLD — SIMULATION ONLY — NOT A HAZARD MAP".

### Plan mode (set the grid and the take-off point)

1. **Choose the field:** pick the preset field. It loads the V2.1 world (mesh, objects, landmarks).
2. **Take-off:** click the terrain to drop the take-off pin. A ray–terrain pick returns the ENU point, and the pin must sit outside the field (V2.1 rule).
3. **Field:** click 3–12 corners on the terrain, then Finish. Convex check, with an optional hull, as in T11.
4. **Grid:**
   - **Altitude:** a slider. **Overlap:** default 75 % side overlap (T11 rule). **Heading:** dragged with an on-ground arrow handle.
   - **Line spacing:** computed from altitude and overlap with the T11 camera rule (≥ 5 px on the smallest target), or typed by hand.
5. **Live preview:**
   - the route in 3D at flight altitude, with a ground curtain;
   - the RGB footprint at one waypoint;
   - estimated time, path length and number of lines;
   - validation messages from `validateSurvey`.
6. **Targets:** NONE, MANUAL or RANDOM placement as in V2.1 Mission Setup. **LOCK** hides them.

### Fly mode

- **Mission pipeline:** the same pipeline as V2.1 (engine, sensors, detector), driven in steps. The view follows the engine pose by polling, as `SiteViews` does in T6, so it adds no work to each tick.
- **Drone:** a small quad model with heading. Trail. The **sensor footprint** (RGB rectangle, thermal rectangle) projected on the terrain. LiDAR returns as a fading point sprinkle.
- **Coverage paint:** cells seen by RGB turn grey; unseen cells inside the field stay red (T11 rule).
- **Camera:** orbit, chase, top-down and sensor view, switched from the keyboard (1–4) or buttons. The mouse orbits and zooms.
- **HUD:** altitude, speed, phase, time, coverage %, and the count of suspected marks.

### Results mode

- **Suspected marks:** hollow markers in the virtual world, sized by score, with the standard wording and the no-detection sentence.
- **Evaluation toggle:** reveals the synthetic targets and the T10 statistics: detection with a 95 % interval, false alarms per ha inside the field.
- **Relief layer:** a T12 "Relief vs local trend" drape on the terrain, from the simulated LiDAR. The soil-movement layer is optional.
- **Replay:** scrub the pose log with a time slider.

### Architecture (`v2_2/matlab/+mgv22/+world3d/`)

| Part | Job |
|---|---|
| `WorldScene` | Draws the terrain mesh, objects and landmarks; lights and sky from the environment preset |
| `Picker` | Ray–terrain intersection for pins and corners (`ButtonDownFcn` attached only in Plan mode) |
| `Planner3D` | Pins and corners, then a SurveySpec, then `validateSurvey`/`buildPublicMission`; preview drawing |
| `FlightView` | Polls the session or engine pose: drone, trail, footprint, LiDAR sprinkle, coverage |
| `Hud`, `MiniMap` | Readouts; 2D top-down with heading |
| `World3DApp` | The window, the modes and the cameras. Optional button in the V2.1 Mission Setup "BITM VIEWS" section (T6 pattern) |

## 5. Rules carried over

- SIMULATION/VIRTUAL labels on every layer, with a forbidden-word scan as in the T9/T11 tests.
- Truth only behind the evaluation toggle, through the `assertPublic` firewall.
- No imagery files.
- No coordinate export.
- The V2 engine and detector are unchanged.

## 6. Prototype on the Mac (2026-11-28, not committed code)

- **Setup:** MATLAB R2026b, Apple M5, WebGL with full hardware support; a `uifigure`/`uiaxes` window.
- **Scene:** the TRAINING_FIELD_A terrain (25,921 vertices, 51,200 faces, vertex colours, Gouraud lighting), 79 rocks and bushes as shaded ellipsoids, and the route and field outline.
- **Flight:** the real `MissionEngine` flew 1,500 ticks while the drone and trail were redrawn every 4 ticks.
- **Observed:** **262 frames/s** (`drawnow limitrate`) and **1,050 ticks/s**, so 3D rendering is not the bottleneck.
- **Seen in the screenshot:** the axes limits need fixing (`axis tight`, sky as the figure colour).

## 7. Limits

- A virtual field, not BITM's real ground. The real-place link stays the 2D satellite view.
- Shapes are simple: no photoreal rendering. Unreal stays a possible Windows-only extra.
- LiDAR and camera visuals are illustrations of the simulated sensors, not real sensor output.
- Nothing here changes detection capability. All results remain "suspected anomaly, simulation only".

## 8. Tasks (V2.3, after V22-T8)

| Task | Owner | Content | Depends on |
|---|---|---|---|
| V23-T1 3D world view | Shabaz | `WorldScene`, cameras (orbit/chase/top-down/sensor), HUD, minimap, environment lighting, banner; tests | V22-T8 |
| V23-T2 3D planner | Shabaz | Take-off pin, field corners, grid (altitude/overlap/heading handle), live route and footprint preview, validation, LOCK with private targets; tests | V23-T1 |
| V23-T3 Fly and results in 3D | Shabaz | Pose following, footprint, LiDAR sprinkle, coverage paint, suspected marks, evaluation toggle with T10 statistics, T12 relief drape, replay slider; button in V2.1 Mission Setup; tests and performance numbers | V23-T2 |
| V23-T4 Windows acceptance | Danish | Full regression plus a 3D-world run on Windows; demo script update; V2.3 release record | V23-T3 |
