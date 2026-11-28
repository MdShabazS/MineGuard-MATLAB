# Demo script: 3D mission world (V22-T13)

About 6 minutes. Simulation only: say this at the start.

## Start (before the audience)

In MATLAB R2026b, from the repository root:

```matlab
mineguard_setup; addpath('v2/matlab','v2/enhancements','v2_1/matlab','v2_2/matlab');
L = mgv21MissionControl();          % V2.1 Mission Setup; scroll the left column to "BITM VIEWS"
```

Press **3D mission world (plan, fly, sensors)**. It can also be opened directly with `app = mgv22MissionWorld3D();`.

## 1. Plan (about 2 min)

1. **Set take-off (click):** click the terrain outside the field. A yellow pad appears and the drone sits on it.
2. **Draw field (click corners):** click 4 corners around the area, then **Finish field** (**Undo corner** if needed).
3. **Set the grid:**
   - Altitude AGL 15 m;
   - Line spacing 10 m;
   - Heading 90°;
   - Speed 6 m/s;
   - Synthetic targets 6.
4. **Plan route:** the cyan lawnmower route appears at flight height, with vertical curtain lines. The status bar shows the number of lines, the path length and the estimated time.
5. **If the route is refused:** the status bar says why (for example the field is too small, or the take-off is inside the field). Fix it and plan again.

## 2. Take off and scan (about 2.5 min at 1x)

1. **LOCK & TAKE OFF:**
   - the synthetic targets are locked and hidden;
   - the camera switches to **Chase** behind the quadcopter;
   - the drone takes off and flies the route.
2. **Point out:**
   - the white **camera frustum** from the drone to the ground;
   - the **blue RGB** and **red thermal footprints**;
   - the **LiDAR point cloud** building up (coloured by height);
   - the **live tiles**: RGB camera image, thermal image (K), LiDAR range image, and telemetry (phase, position, AGL, speed, virtual GNSS);
   - the **red rings** appearing: SUSPECTED anomalies from the frozen detector.
3. **Camera:** switch to **Orbit** or **Top-down** at any time to show the whole field being mapped. Use **2x** to save time. **Pause** and **Abort** work.

## 3. Results (about 1.5 min)

1. **After landing:** the view returns to Orbit. The result panel shows the number of suspected anomalies and the field coverage, with the standard wording.
2. **Min score / Inside field only:** these declutter the display, for example Min score 0.9. The text always gives the full count, so say "the detector output is unchanged; this is a display filter".
3. **Evaluation:** green × marks show the hidden SYNTHETIC targets (✓ = matched). The statistics show detection with a 95 % interval and false alarms per hectare.
4. **Explain honestly:** the frozen detector finds few targets and makes many false alarms. That is why every mark is a *suspected anomaly*, indirect evidence only. V2.2 also gives the relief layer (craters, trenches) and the field survey on the real BITM satellite map.
5. **New plan:** returns to planning, so you can try another field or altitude.

## Say clearly

- "Virtual field and simulated sensors; nothing here is a real detection or a safe/clear area."
- "The drone is drawn 6× its size so you can see it."
