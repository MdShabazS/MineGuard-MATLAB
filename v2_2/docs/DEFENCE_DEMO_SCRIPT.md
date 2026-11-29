# MineGuard defence demo script (8–10 minutes)

**Audience:** Indian defence officials and future funders. **Follows:** section 2 of [DEFENCE_DEMO_PLAN.md](DEFENCE_DEMO_PLAN.md). **Status of this script:** written 2026-11-29 (V22-T20). Screens marked *(coming in T15)* and so on do not exist yet; until that task is DONE on `main`, say so aloud or skip the step. Never present a planned screen as working.

**Ground rules for the presenter:**
- First sentence: "Everything you will see is a **simulation**. MineGuard is a concept demonstrator at about **TRL 3–4**."
- Every mark is a **suspected anomaly**, from simulated sensors over a VIRTUAL field. The route over the BITM campus is virtual; no real drone flies.
- Detection capability has **not** been shown (step 7). Say it before anyone asks.
- Use only the wording in [V22_T10_EVALUATION_AND_WORDING.md](V22_T10_EVALUATION_AND_WORDING.md). The list of words to avoid is in section 2 of the plan.

## Before the audience arrives

```matlab
mineguard_setup;
app = mgv22MissionWorld3D();   % 3D Mission World (V22-T13/T14)
mgv21MissionControl            % second window: BITM VIEWS for the satellite, field survey and cut/fill views
```

Full-screen the 3D window, speed **1x** (use **2x** if time is short). Walk-through of the controls: [DEMO_3D_MISSION_WORLD.md](DEMO_3D_MISSION_WORLD.md).

## 1. The problem (1 min) — slides, exists today

- India's mine contamination is recorded as "unknown" (Mine Action Review 2025).
- About 2 million mines were laid along the western and northern borders during Op Parakram, 2001–02 (Landmine Monitor). The official toll to July 2002 was 73 killed and 216 injured (Rajya Sabha reply, 24 Jul 2002).
- Forest fires still set off mines along the LoC in Poonch, Rajouri and Kupwara (2024–25).
- Clearance is done by the Army Corps of Engineers. Manual clearance averages about 44 m² per deminer-day (GICHD).
- Demand signal: an HQ Northern Command RFI (Dec 2024, secondary source) for mini-UAVs with at least 45 min endurance, winds up to 37 km/h, mountain and jungle terrain; CLAWS Issue Brief 537 (Aug 2026) calls for thermal, GPR and magnetometer payloads with edge AI and risk maps.

**Say:** "MineGuard does not replace deminers. It is about deciding *where* deminers go first."

## 2. Mission brief (1 min) — *(coming in T15)*

- Brief card: task (non-technical survey support), area, VIRTUAL grid references in WGS84, UTM and MGRS, threat assumptions, weather and wind limit, endurance against the 45-min requirement, stand-off of the launch point.
- **Today, instead:** state the task aloud and show the survey field in the 3D Mission World.

## 3. Plan the survey (1.5 min) — exists today; constraints *(coming in T15)*

- **Exists (V22-T14):** press **Draw area**, click the corners; the zig-zag route, line spacing, flight time and ground sample distance appear live. **Place take-off** outside the area. Set altitude and side overlap; **Align to area**.
- **Coming in T15:** keep-out (no-fly) zones, battery and endurance check with return-to-launch reserve, wind setting.
- **Coming in T19:** perimeter fence, minefield warning signs, surveyed lanes, vegetation, ground control station and vehicle, realistic drone model. Today the field is plain simulated terrain.

## 4. Fly (1.5 min) — exists today

- Press **START MISSION**. The plan is validated, the synthetic targets are locked and hidden, and the camera follows the drone.
- Point out the live simulated sensors: RGB and thermal tiles building the orthomosaic, the LiDAR point cloud, telemetry, coverage progress and the HUD. Battery on the HUD is *(coming in T15)*.
- After landing the clean view keeps only the stronger suspected anomalies (V22-T14); the full count is kept.

## 5. Candidate SHA (45 s) — *(coming in T16)*

- Suspected anomalies clustered into "candidate SHA — recommended for technical survey" polygons, from indirect evidence, in line with how IMAS non-technical survey uses drones.
- **Today, instead:** show the suspected-anomaly marks on the 3D map and say they would be grouped into candidate areas.

## 6. Evidence on a pin (45 s) — *(coming in T17)*

- Click a pin: RGB and thermal chips, score components, which modalities saw it, uncertainty.
- **Today, instead:** skip, or describe it as the next build step.

## 7. Honest evaluation (1.5 min) — figures exist today; screens *(coming in T18)*

- **Exists (V22-T10):** in four simulated flights over 2.0 ha, the frozen detector matched **0 of 13** synthetic targets (95 % interval 0–24.7 %; 0 of 10 with a surface signature, 0–30.9 %) and raised about **115 false alarms per hectare**. Press **Evaluation** in the 3D world after a flight to reveal truth for that run.
- **Say:** "We show this because none of the comparable programmes publish validated detection and false-alarm figures. Our detector has not been shown to work yet; the pipeline to measure it honestly has."
- **Coming in T18:** Pd/FAR (ROC) curve with a threshold slider that explains the clean view, false alarms per ha with 95 % intervals on screen, and a sensor-honesty panel (what RGB, thermal and LiDAR can and cannot see).
- **Dropped objective, said plainly:** the Phase-1 objective of a metal-detector coil fused with thermal was dropped; the V2 requirements exclude metal-detector hardware and buried-mine sensing. GPR and magnetometer are future payloads.

## 8. Impact (45 s) — *(comparison screen coming in T18)*

- Frame it as **prioritisation**: at about 44 m² per deminer-day, one hectare is roughly 230 deminer-days of manual work. An aerial survey of the same hectare takes the flight time the planner showed in step 3 (simulated). The aim is to send deminers first to the candidate areas with the most indirect evidence, not to skip ground work anywhere.
- Never claim time saved on clearance itself or that ground can be released from the drone survey alone.

## 9. Survey report (30 s) — *(coming in T16)*

- NTS-style HTML/PDF report; CSV and GeoJSON of the anomaly table with VIRTUAL coordinates; method, limitations and SIMULATION labels on every page.
- **Today, instead:** skip.

## 10. Roadmap and ask (1 min) — slides, exists today

- **TRL 3–4 now → TRL 6:** real sensor data on surrogate targets at a test range, then a field trial with the Corps of Engineers on a known, already-surveyed area.
- **Payloads:** Indian thermal, GPR and magnetometer partners (Atmanirbhar).
- **Funding route:** iDEX — DISC/Open Challenge up to ₹1.5 Cr, Prime up to ₹10 Cr, milestone-based and judged on feasibility evidence. Our feasibility evidence includes the honest evaluation in step 7.

## Questions to expect

| Question | Honest answer |
|---|---|
| Does it find mines? | Not shown. 0 of 13 synthetic targets in simulation; the detector is the weak part and the next research step. |
| Why no metal detector? | The coil objective was dropped in V2; a coil needs near-ground flight and real hardware. GPR and magnetometer are on the roadmap. |
| Is the BITM imagery real? | Yes, a licensed online basemap with credits. The route and all marks are VIRTUAL; no marks are drawn on real imagery. |
| Is it standards-compliant? | It is designed to support IMAS non-technical survey; no compliance or certification is claimed. |

## Sources

As listed in [DEFENCE_DEMO_PLAN.md](DEFENCE_DEMO_PLAN.md#sources) (Mine Action Review 2025, Rajya Sabha reply, Landmine Monitor, GICHD, iDEX, HQ NC RFI via idrw.org, CLAWS IB-537) and [V22_T10_EVALUATION_AND_WORDING.md](V22_T10_EVALUATION_AND_WORDING.md) for the evaluation figures.
