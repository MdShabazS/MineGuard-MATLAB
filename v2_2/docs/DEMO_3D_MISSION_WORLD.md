# Demo script: MineGuard 3D Mission World (V22-T13/T14)

About 6 minutes. Simulation only: say this in the first sentence.

## Start (before the audience)

```matlab
mineguard_setup; addpath('v2/matlab','v2/enhancements','v2_1/matlab','v2_2/matlab');
app = mgv22MissionWorld3D();          % or: mgv21MissionControl, then BITM VIEWS -> "3D mission world"
```

Full-screen the window. Set speed to **1x**; use **2x** if time is short.

## 1. Plan the mission (guided steps on the right, about 2 min)

1. **① Survey area (zig-zag route):** press **Draw area**. The map turns top-down.
   - Click the corners of the area you want surveyed, in order around it.
   - From the third corner the **zig-zag route appears live**, with lines, path length and flight time.
   - Press **Done** (or **Undo**).
2. **② Take-off point:** press **Place take-off** and click the ground outside the area. The yellow H pad and the drone move there.
3. **③ Flight grid:**
   - Altitude 15 m and side overlap 60 %. The panel shows the **line spacing** (from the camera footprint) and the **ground sample distance** in cm/px.
   - **Align to area** puts the lines along the longest side.
   - Synthetic test targets: 6.
   - The preview updates with every change.
4. **If a plan is refused:** the status bar gives the reason (area too small, take-off inside the area, flight too long). Change it and the preview comes back.

## 2. Fly (about 3 min)

1. Press **▶ START MISSION**. The plan is validated, the synthetic targets are locked and hidden, and the camera switches to **Follow**.
2. **Point out:**
   - the quadcopter with **spinning rotors** and its **shadow**;
   - the white **camera frustum**, with the blue RGB and red thermal **footprints**;
   - the **LiDAR scan rings** and the point cloud;
   - the **live sensor tiles**: RGB, thermal (K), LiDAR range, GNSS telemetry;
   - the **HUD**: progress bar, ETA, altitude, speed, % mapped, suspected count.
3. **Orbit** (toolbar): the **live orthomosaic**. Each simulated camera frame is projected onto the ground with the exact camera model, so the map builds under the drone.
4. **Map layer → Thermal mosaic** shows the thermal map of the same area.

## 3. Results (about 1 min)

1. After landing the view returns to Orbit. The pins are **suspected anomalies**, coloured yellow (low score) to red (high).
2. **Min score** (for example 0.9) and **Area only** declutter the display. The result line always gives the full count; say "a display filter, the detector output is unchanged".
3. Tick **Evaluation**: green × marks show the hidden SYNTHETIC targets (✓ = matched), with detection and false-alarm statistics and 95 % intervals.
4. **Say honestly:** "The frozen detector finds few targets and raises many false alarms. That is why every mark is a suspected anomaly, indirect evidence only."
5. **New plan:** try another area or altitude.

## Say clearly

- "Virtual field, simulated drone and sensors. Nothing here is a real detection or a safe area."
- "The drone is drawn 6× its size so you can see it."
