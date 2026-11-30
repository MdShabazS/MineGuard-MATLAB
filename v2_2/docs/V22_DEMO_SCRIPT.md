# V2.2 demo script (step by step)

SIMULATION ONLY. Say this first: "Virtual field, simulated drone and sensors; every mark is a suspected anomaly, indirect evidence only; nothing here is a real detection or a released area."

For the full defence pitch (8–10 min, with the problem figures, the evaluation and the roadmap) follow [DEFENCE_DEMO_SCRIPT.md](DEFENCE_DEMO_SCRIPT.md). This page is the short tour of every V2.2 view, with the exact commands.

## 0. Start (before the audience)

```matlab
mineguard_setup                      % adds v2, v2/enhancements, v2_1 and v2_2 to the path
```

Close the other MATLAB copies. Check the Wi-Fi: the BITM satellite basemap needs internet; the 3D Mission World does not.

## 1. Storyboard: Ballari → BITM (ENH-010, about 30 s)

```matlab
f = mgenh010.renderStoryboardFrame("CITY_CONTEXT");        % orientation card (not a city map)
f = mgenh010.renderStoryboardFrame("CAMPUS_CONTEXT");      % illustrative campus schematic (ENH-009)
f = mgenh010.renderStoryboardFrame("SIMULATION_HANDOFF");  % boundary card: from here on everything is simulation
```

Close each card before the next.

## 2. BITM satellite view with the VIRTUAL route (about 1 min)

```matlab
L = mgv21MissionControl();
```

1. Mission Setup opens. Keep the default survey and press **LOCK & START**; the V2 dashboard opens.
2. Scroll the setup panel to **BITM VIEWS (V2.2, OPTIONAL)** and press **Satellite view (BITM)**.
3. Press **Start** in the dashboard. The VIRTUAL route and drone move on the real Esri imagery (credits in the footer; banner "REAL IMAGERY — SIMULATED FLIGHT / NOT A HAZARD MAP").
4. Without internet, the illustrative schematic opens instead with a notice.

## 3. V2.1 mission and post-run evaluation (about 1 min)

Let the dashboard mission finish. The post-run evaluation window opens by itself and reveals the hidden synthetic targets against the suspected events, with the honest counts.

## 4. Other BITM views (about 1.5 min, optional)

From the same **BITM VIEWS** section:

- **Field survey (BITM):** draw a small field on the satellite map, Plan, Run. Hollow SUSPECTED marks, watermark, coverage layer; the evaluation box reveals the synthetic targets. No coordinates are exported from this view.
- **Cut/fill map (BITM):** draw an outline; volumes, contours and the profile tool on SIMULATED TERRAIN.
- **Relief map (BITM):** craters, trenches and foxhole-size pits against the local trend; INDIRECT EVIDENCE labels; the soil-movement layer.

## 5. 3D Mission World (the main demo, 4–6 min)

Press **3D mission world (plan, fly, sensors)** in BITM VIEWS, or:

```matlab
app = mgv22MissionWorld3D();
```

1. **① Survey area:** Draw area → click the corners (the zig-zag route previews live) → Done.
2. **② Take-off:** Place take-off → click outside the area.
3. **③ Grid:** altitude 15 m, overlap 60 %, Align to area, wind, airframe; optional keep-out zone; **Mission brief**.
4. **④ START MISSION:** Follow view, live sensor tiles, LiDAR, orthomosaic, HUD with battery.
5. **After landing:** clean view (say it is a display aid), candidate SHAs, click a pin for its evidence, **Survey report**, **Evaluation** (operating curve, sensor capability, impact, roadmap).

## What to say about the limits

- The 3D field, its grid references and every mark are VIRTUAL; the coordinates use a fictitious ocean origin.
- The detector is the frozen V2 detector. In the default run it matched 1 of 4 visible synthetic targets (95 % interval 1–81 %) with about 127 false alarms per hectare, and the clean view held none of the targets. Detection capability is not validated.
- RGB, thermal and LiDAR are simulated; GPR and magnetometer are future payloads.
- The endurance model is a simple simulated energy model, not a measured aircraft.
- MineGuard is a prioritisation aid for non-technical survey (candidate SHAs recommended for technical survey); it does not release land or replace deminers.
