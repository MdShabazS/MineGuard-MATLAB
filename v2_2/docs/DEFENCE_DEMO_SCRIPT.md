# MineGuard defence demo script (8–10 minutes)

**Audience:** Indian defence officials and future funders. **Follows:** section 2 of [DEFENCE_DEMO_PLAN.md](DEFENCE_DEMO_PLAN.md). **Status:** updated 2026-11-29 for V22-T8. Every screen below is built and merged on `main` (V22-T13 to T19).

**Ground rules for the presenter:**
- First sentence: "Everything you will see is a **simulation**. MineGuard is a concept demonstrator at about **TRL 3–4**."
- Every mark is a **suspected anomaly**, from simulated sensors over a VIRTUAL field. The field is a fictitious western-border plain; all coordinates are VIRTUAL, at a fictitious origin in the open ocean (-20, 75). No real drone flies.
- Detection capability has **not** been shown (step 7). Say it before anyone asks.
- Use only the wording in [V22_T10_EVALUATION_AND_WORDING.md](V22_T10_EVALUATION_AND_WORDING.md). The list of words to avoid is in section 2 of the plan.

## Before the audience arrives

```matlab
mineguard_setup;
app = mgv22MissionWorld3D();   % 3D Mission World
mgv21MissionControl            % optional second window: BITM VIEWS (satellite, field survey, cut/fill, relief, and "3D mission world")
```

Full-screen the 3D window, speed **1x** (use **2x** if time is short). Do one full rehearsal flight first. Controls: [DEMO_3D_MISSION_WORLD.md](DEMO_3D_MISSION_WORLD.md).

## 1. The problem (1 min) — slides

- India's mine contamination is recorded as "unknown" (Mine Action Review 2025).
- About 2 million mines were laid along the western and northern borders during Op Parakram, 2001–02 (Landmine Monitor). The official toll to July 2002 was 73 killed and 216 injured (Rajya Sabha reply, 24 Jul 2002).
- Forest fires still set off mines along the LoC in Poonch, Rajouri and Kupwara (2024–25).
- Clearance is done by the Army Corps of Engineers. Manual clearance averages about 44 m² per deminer-day (GICHD).
- Demand signal: an HQ Northern Command RFI (Dec 2024, secondary source) for mini-UAVs with at least 45 min endurance, winds up to 37 km/h, mountain and jungle terrain; CLAWS Issue Brief 537 (Aug 2026) calls for thermal, GPR and magnetometer payloads with edge AI and risk maps.

**Say:** "MineGuard supports deminers; it does not do their work. It is about deciding *where* they go first."

## 2. The field and the plan (1.5 min)

- **Scene:** a fictitious western-border plain under a day sky, with khejri-like trees and scrub, a perimeter fence with red warning signs labelled "SURVEY AREA — SUSPECTED HAZARD (SIMULATION)", and a GCS tent and vehicle at the launch point. The scenery is display only; the simulated sensors do not see it.
- Follow the guided steps on the right:
  1. **Draw area:** the view turns top-down; click the corners. From the third corner the zig-zag route appears live with path length and flight time. Press **Done**.
  2. **Place take-off:** click the ground outside the area.
  3. **Flight grid:** set altitude and side overlap; the panel shows the line spacing and the ground sample distance (GSD). **Align to area** puts the lines along the longest side. Set speed and **Wind** (m/s).
- **Airframe** dropdown: "Survey quad (heavy-lift, 977 Wh)" or "Small quad (99 Wh)", both SIMULATED parameters. The route line shows endurance against the 45-min requirement.
- **Add keep-out zone:** draw a no-fly polygon. A route that enters it is refused, with the location. **Remove zones** takes them all away.

## 3. Mission brief (1 min)

- Press **Mission brief**. The window shows:
  - task: NTS support (SIMULATION);
  - area, path and GSD;
  - centre grid reference in VIRTUAL MGRS, UTM and WGS84, at the fictitious ocean origin (the window says so);
  - launch stand-off;
  - wind against its limit;
  - endurance against the 45-min requirement.
- **Point out:** the survey quad gives about 49 min and meets the requirement; switch to the small quad and it shows about 20 min, below it. "We check the plan against the Army's stated need before flying." Both are simulated airframe figures.

## 4. Fly (1.5 min)

- Press **START MISSION**. The plan is validated, the synthetic targets are locked and hidden, and the camera follows the drone. **Pause** and **Abort** are available.
- Point out:
  - the quadcopter with spinning rotors and its shadow; the camera frustum with RGB and thermal footprints;
  - the LiDAR scan rings and point cloud;
  - the live RGB/thermal orthomosaic building under the drone (**Map layer**: RGB / Thermal / Off);
  - the sensor tiles and the HUD with progress, ETA, battery % and wind.

## 5. Candidate SHA (45 s)

- After landing the view switches automatically to the **clean view**: minimum score 0.9, area only, LiDAR hidden. The result line keeps the full count of suspected anomalies.
- The shown suspected anomalies are grouped into orange polygons SHA-01, SHA-02 … The result line reads "N candidate SHAs recommended for technical survey".
- **Say:** "These are candidate areas from indirect evidence, for a technical survey team to visit first. They are not confirmed hazardous areas, and nothing outside them is declared free of hazards."

> **What to say about the clean view**
> In the default run, the clean view (score ≥ 0.90) contains **none** of the synthetic targets. The one target that was matched had a low score. Overall the detector found **1 of 4** visible synthetic targets (95 % interval 1–81 %) with about **127 false alarms per hectare** (V22-T18).
> **Say:** "The clean view is a display aid to reduce clutter on screen. It is not a better detector. The evaluation screen in a moment shows exactly this."

## 6. Evidence on a pin (45 s)

- Click a pin. The evidence window shows:
  - 8 × 8 m RGB and thermal chips cut from the orthomosaic;
  - VIRTUAL position with uncertainty and VIRTUAL MGRS;
  - the fusion components (RGB and thermal support), per-sensor validity, the features (thermal deviation, RGB contrast, LiDAR height and roughness);
  - the detector's own label ("uncalibrated score | not a hazard confirmation …").
- **Say:** "Every mark can be traced to the evidence behind it. A deminer team sees why it is on the list."

## 7. Honest evaluation (1.5 min)

- Tick **Evaluation**. The hidden SYNTHETIC targets appear on the map and the "evaluation and impact" window opens.
- **Detection vs false alarms tab:** the operating curve (synthetic targets detected against false alarms per ha) as the score threshold is lowered, with the clean-view threshold marked by a star, and counts with 95 % intervals. In the default run the star sits at 0 % detection.
- **Sensor capability tab:** what RGB, thermal and LiDAR in MineGuard can and cannot show; GPR and magnetometer as future payloads.
- Earlier, larger figure (V22-T10): in four simulated flights over 2.0 ha the frozen detector matched **0 of 13** synthetic targets (95 % interval 0–24.7 %) with about **115 false alarms per hectare**.
- **Say:** "We show this because none of the comparable programmes publish validated detection and false-alarm figures. Our detector has not been shown to work yet; the pipeline to measure it honestly has."
- **Dropped objective, said plainly:** the Phase-1 objective of a metal-detector coil fused with thermal was dropped; the V2 requirements exclude metal-detector hardware and buried-mine sensing. GPR and magnetometer are future payloads.

## 8. Impact (45 s)

- **Impact vs manual tab:** survey area and simulated flight time against deminer-days at about 44 m² per deminer-day (GICHD average; conditions vary). One hectare is roughly 230 deminer-days of manual work.
- Frame it as a **prioritisation aid** for non-technical survey: send deminers first to the candidate areas with the most indirect evidence. Never claim time saved on clearance itself, and never say ground can be released from the drone survey alone.

## 9. Survey report (30 s)

- Press **Survey report**. It writes report.html (and report.pdf), anomalies.csv and sha.geojson to `~/Documents/MineGuard_reports/<time>`, never inside the repository, and opens the HTML.
- The report has the mission brief, coverage, the anomaly and SHA tables with VIRTUAL coordinates, the display-filter statement and "detection capability NOT validated". SIMULATION labels throughout.

## 10. Roadmap and ask (1 min)

- **Roadmap tab** (same window), then slides:
  - **TRL 3–4 now → 4–5** with real sensor datasets on surrogate targets → **5–6** payload integration and a field trial with the Army Corps of Engineers on a known, already-surveyed area.
  - **Payloads:** Indian thermal, GPR and magnetometer partners (Atmanirbhar).
  - **Funding route:** iDEX — DISC/Open Challenge up to ₹1.5 Cr, Prime up to ₹10 Cr, milestone-based and judged on feasibility evidence. Our feasibility evidence includes the honest evaluation in step 7.
- Press **New plan** if the audience wants another area or airframe.

> **If something goes wrong**
> - Drone behaving oddly or running long: **Pause**, or **Abort** and press **New plan**, then fly again (speed 2x).
> - A plan is refused: read the status bar (area too small, take-off inside the area, keep-out conflict, no return-to-launch reserve), change it and the preview returns.
> - Stray or stale windows: close them (closing the 3D app closes its evidence and evaluation windows).
> - The app will not start or behaves strangely after a code update:
>   ```matlab
>   close all force; clear classes
>   mineguard_setup; app = mgv22MissionWorld3D();
>   ```
> - Last resort: switch to the slides and the saved report from the rehearsal flight.

## Questions to expect

| Question | Honest answer |
|---|---|
| Does it find mines? | Not shown. 1 of 4 visible synthetic targets in today's run and 0 of 13 in the V22-T10 flights, all in simulation; the detector is the weak part and the next research step. |
| Why does the clean view miss the targets? | Because the high-score marks are not the targets in this run. The clean view only declutters the screen; the full list is kept and evaluated. |
| Why no metal detector? | The coil objective was dropped in V2; a coil needs near-ground flight and real hardware. GPR and magnetometer are on the roadmap. |
| Are the coordinates real? | No. The 3D field and its grid references are VIRTUAL, at a fictitious ocean origin. The BITM satellite view uses a licensed online basemap with credits; the route and marks there are VIRTUAL too. |
| Is it standards-compliant? | It is designed to support IMAS non-technical survey; no compliance or certification is claimed. |

## Sources

As listed in [DEFENCE_DEMO_PLAN.md](DEFENCE_DEMO_PLAN.md#sources) (Mine Action Review 2025, Rajya Sabha reply, Landmine Monitor, GICHD, iDEX, HQ NC RFI via idrw.org, CLAWS IB-537), [V22_T10_EVALUATION_AND_WORDING.md](V22_T10_EVALUATION_AND_WORDING.md) for the V22-T10 figures, and `v2_2/evidence/V22-T15.md` to `V22-T19.md` for the screens and the default-run figures.
