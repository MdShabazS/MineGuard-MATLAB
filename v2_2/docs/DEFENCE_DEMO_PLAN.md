# MineGuard defence demo plan (Indian defence level), 2026-11-29

**Goal (Shabaz):** present MineGuard to Indian defence officials and future funders as a problem-solving, Army-grade concept, not a game. Every output stays honest: SIMULATION, suspected anomaly, indirect evidence, concept demonstrator at about TRL 3–4.

**Backup of the state before this work:** tag `backup/v2.2-demo-2026-11-29` and branch `backup/v2.2-demo-2026-11-29-branch`, both at main `03e01aa`.

## 1. Research summary (three agents, 2026-11-29; sources at the end)

**The problem in India:**
- Mine contamination is "unknown" in Mine Action Review 2025.
- Op Parakram (2001–02): about 2 million mines laid along the western and northern borders (Landmine Monitor).
- Official toll to July 2002: 73 killed and 216 injured (Rajya Sabha reply).
- Forest fires still set off LoC mines in Poonch, Rajouri and Kupwara (2024–25).
- India is not party to the Mine Ban Treaty. Clearance is done by the Army Corps of Engineers.

**What buyers ask for:**
- HQ Northern Command RFI (Dec 2024, secondary source) for mini-UAVs that detect surface and subsurface mines and IEDs:
  - endurance of at least 45 min;
  - winds up to 37 km/h;
  - mountain and jungle terrain;
  - real-time automated detection.
- CLAWS Issue Brief 537 (Aug 2026): thermal, GPR and magnetometer sensors with edge AI, risk maps on battlefield networks, made in India (Atmanirbhar).
- iDEX: grants up to ₹1.5 Cr (DISC/Open Challenge) and up to ₹10 Cr (Prime), paid in milestones and judged on feasibility evidence.

**Standards:**
- Under IMAS land release (07.11) and non-technical survey (08.10), drones support non-technical survey and map SHA polygons from indirect evidence.
- Never output CHA, "cleared" or "safe".
- Show coordinates in WGS84, UTM and MGRS (Indian Army use of MGRS is not verified).

**Comparable systems:**
- HALO Trust in Ukraine: 542 flights, 11 TB of imagery, 3–5 days of manual review per minefield.
- UCLan: GPR and magnetometer fusion on a drone.
- NATO BROSWARM.
- None of them publish validated Pd/FAR figures, so an honest evaluation screen stands out.

**3D assets that work on the presenter Mac:**
- Our MATLAB `uiaxes` renderer with our own geometry.
- `multirotor.stl` and `groundvehicle.stl`, loaded from `matlabroot` at runtime and never committed.
- `addCustomTerrain` with a DTED tile, if we ever add a licensed DEM; it must then feed the sensors as well.
- Unreal ready-made scenes are Windows-only and urban, so they are skipped.

**Repo audit:**
- Strong: governance, honesty labels and tests.
- Gaps:
  - no field report or export from the 3D world;
  - no evidence drill-down on a pin;
  - no battery, endurance or wind model in the 3D world;
  - no Pd/FAR curve justifying the clean-view threshold;
  - V22-T8 still open;
  - stale README, INDEX and `mineguard_setup`;
  - contradictory governance lines;
  - the dropped metal-detector objective is not stated plainly.

## 2. What the demo will show (in order of the pitch)

1. **Mission brief card:**
   - task (non-technical survey support);
   - area;
   - VIRTUAL grid references in WGS84, UTM and MGRS;
   - threat assumptions;
   - weather and wind limit;
   - endurance against the 45-min requirement;
   - stand-off distance of the launch point.
2. **Planning with constraints:**
   - keep-out (no-fly) zones;
   - battery and endurance check with return-to-launch reserve;
   - wind setting;
   - GSD and overlap.
3. **Realistic 3D field:**
   - perimeter fence and minefield warning signs;
   - surveyed lanes;
   - vegetation;
   - ground control station and vehicle at the launch point;
   - realistic drone model.
4. **Live survey:**
   - sensor tiles;
   - orthomosaic;
   - LiDAR;
   - HUD with battery.
5. **Candidate SHA polygons:** suspected anomalies are clustered into "candidate SHA — recommended for technical survey" areas.
6. **Evidence drill-down:** click a pin to see the RGB and thermal chips, the score components, the modalities that saw it and the uncertainty.
7. **Honest evaluation:**
   - Pd/FAR (ROC) curve against synthetic ground truth, with a threshold slider that explains the clean view;
   - false alarms per ha with 95 % intervals;
   - sensor-honesty panel: what RGB, thermal and LiDAR can and cannot see; GPR and magnetometer as future payloads.
8. **Impact:** hours to survey the area from the air against deminer-days at about 44 m² per deminer-day (GICHD average), framed as **prioritising where deminers go**, never replacing them.
9. **Survey report:**
   - NTS-style HTML/PDF;
   - CSV and GeoJSON of the anomaly table with VIRTUAL coordinates;
   - method, limitations and SIMULATION labels.
10. **Roadmap:** TRL 3–4 to TRL 6 field trial, iDEX milestones, Indian payload partners.

**Wording to avoid:**
- detects mines;
- mine-free, cleared, safe route;
- guaranteed;
- CHA;
- replaces deminers;
- validated accuracy;
- IMAS-compliant, IMSMA-compatible.

## 3. Tasks (registered in `v2_2/tasks`)

| Task | Owner | Content |
|---|---|---|
| V22-T15 | Shabaz | Mission brief card and planning constraints: grid refs in WGS84/UTM/MGRS (VIRTUAL), endurance/battery with RTL reserve, wind, keep-out zones, stand-off |
| V22-T16 | Shabaz | Candidate SHA polygons and the survey report (HTML/PDF, CSV/GeoJSON, VIRTUAL coordinates, labels) |
| V22-T17 | Shabaz | Evidence drill-down and fusion explainer (click a pin) |
| V22-T18 | Shabaz | Evaluation and honesty screens: ROC/Pd-FAR with threshold, sensor-honesty panel, comparison with manual clearance, roadmap |
| V22-T19 | Shabaz | Defence terrain realism: fence, signs, lanes, vegetation, GCS and vehicle, STL drone |
| V22-T20 | Shabaz | Repo hygiene and docs: README demo section, INDEX, `mineguard_setup` paths, contradictions, defence demo script |
| V22-T8 | Shabaz (moved from Danish on 2026-11-29) | Release record and acceptance after T15–T20; Windows part depends on Rahil or Danish |

## 4. Daily to-do

| Day | Who | Work |
|---|---|---|
| Sun 29 Nov | Shabaz's Claude | Backup (done), research and audit (done), this plan, T20 hygiene and docs |
| Mon 30 Nov | Shabaz's Claude (+ subagents) | T15 brief and constraints, T17 evidence drill-down |
| Tue 1 Dec | Shabaz's Claude (+ subagents) | T16 SHA and report, T18 evaluation and honesty screens |
| Wed 2 Dec | Shabaz's Claude | T19 terrain realism; full v2_1 and v2_2 regression on the Mac |
| Thu 3 Dec | Shabaz's Claude; Rahil (optional) | T8 release record. Rahil runs the Windows regression if available; otherwise it is recorded as NOT RUN |
| Daily | Shabaz | Try the demo and send feedback; send Danish the GitHub invite |

## Sources

- Mine Action Review 2025 (India): https://www.mineactionreview.org/assets/downloads/India_Clearing_the_Mines_2025.pdf
- Rajya Sabha reply (24 Jul 2002): https://rsdebate.nic.in/bitstream/123456789/103091/1/PQ_196_24072002_U773_p59_p60.pdf
- Landmine Monitor (India casualties): https://archives2.the-monitor.org/en-gb/reports/2022/india/casualties-and-victim-assistance.aspx
- GICHD clearance rates: https://unsco.unmissions.org/sites/default/files/documents/gichd_masg_meeting_20.10.2022.pdf
- iDEX: https://ddpmod.gov.in/offerings/schemes-and-services/idex and https://idex.gov.in/challenges
- HQ NC RFI (secondary): https://idrw.org/indian-army-issues-rfi-for-mini-unmanned-aerial-vehicles-for-landmine-and-ied-detection/
- CLAWS IB-537: https://claws.co.in/wp-content/uploads/2026/08/IB-537_AI-Enabled-UAV-Based-Landmine-Detection-and-Classification-Systems-The-Next-Battlefield-Imperative-for-India.pdf
- GICHD, UAS in NTS: https://www.gichd.org/fileadmin/uploads/gichd/Media/GICHD-resources/Innovation_Hub/presentation/UAS_application_in_NTS.pdf
- HALO Trust in Ukraine: https://spectrum.ieee.org/ukraine-drones
- UCLan UAV GPR and magnetometer fusion: https://clok.uclan.ac.uk/54408
- MathWorks Unreal requirements: https://www.mathworks.com/help/uav/ug/unreal-engine-simulation-environment-requirements-and-limitations.html
