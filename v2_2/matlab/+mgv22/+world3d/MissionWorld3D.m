classdef MissionWorld3D < handle
    %MISSIONWORLD3D 3D mission world: plan a survey, fly it and watch the simulated sensors map the field (V22-T13/T14).
    %   app = mgv22.world3d.MissionWorld3D()
    %   app = mgv22.world3d.MissionWorld3D(Preset="TRAINING_FIELD_A", Visible="on", RenderEvery=4, Speed="1x")
    %   SIMULATION ONLY. VIRTUAL field (V2.1 world), simulated drone and sensors, frozen V2 detector.
    %
    %   Guided steps (right panel)
    %   1 SURVEY AREA  "Draw area": the view turns top-down; click the corners of the zig-zag (lawnmower) survey area.
    %                  From 3 corners the route is previewed live. "Done" finishes the area.
    %   2 TAKE-OFF     "Place take-off": click the terrain outside the area (default: the preset's home pad).
    %   3 GRID         Altitude and side overlap give the line spacing (RGB footprint x (1 - overlap)) and the ground
    %                  sample distance; "Align to area" sets the lines along the longest side; speed; synthetic targets.
    %   4 FLY          "START MISSION" validates (mgv21.scenario.validateSurvey), locks PRIVATE synthetic targets and
    %                  runs MissionEngine -> SensorSystem (private surface features) -> frozen AnomalyDetector.
    %   Live: drone with spinning rotors and shadow, camera frustum and footprints, LiDAR scan and cloud, RGB/thermal/
    %   LiDAR tiles, telemetry, progress, and a LIVE ORTHOMOSAIC: every RGB (or thermal) frame is projected onto the
    %   field with the exact pinhole model (K, T_world_sensor), so the map builds under the drone.
    %   Results: suspected anomalies as score-coloured pins. After landing a CLEAN VIEW is applied automatically (min
    %   score 0.9, area only, LiDAR cloud hidden); the result line keeps the full count and every control can be changed.
    %   "Evaluation"
    %   reveals the synthetic targets and the T10 statistics. Truth is never drawn before that.
    %   Scriptable: setTakeoff, startField, addCorner, finishField, setGrid, alignToField, plan, fly(MaxTicks=n),
    %   setCamera, setMapLayer, setEvaluation, results, newPlan.

    properties (SetAccess = private)
        Figure = []; Axes3D = []; AxRGB = []; AxThermal = []; AxLidar = []
        Controls = struct(); Banner = []; StatusText = []; TelemetryText = []; ResultText = []; Hud = []; StepLabels = []
        Preset = "TRAINING_FIELD_A"; World = []; Pub = []; Report = []; Survey = []
        Phase (1,1) string = "PLAN"           % PLAN | PLANNED | FLYING | DONE
        TakeoffXY = zeros(0, 2); Corners = zeros(0, 2)
        Terrain = []; Drone = []; Rotors = gobjects(0); Shadow = []; Pad = []; FieldLine = []; CornerMarks = []
        RouteLine = []; RouteShadow = []; Frustum = []; FootRGB = []; FootThermal = []; Cloud = []; Scan = []
        Mosaic = []                            % draped surface over the field: tint before the flight, orthomosaic during it
        Marks = gobjects(0); TruthMarks = gobjects(0); ImRGB = []; ImThermal = []; ImLidar = []
        Events = []; ShownMarks = 0
        Ticks = 0; CoverageFraction = 0; CloudPoints = 0; MosaicFrames = 0; LastTimings = struct()
        Evaluation = []                        % PRIVATE statistics after the run; shown only with Evaluation on
        Camera (1,1) string = "Orbit"
        MapLayer (1,1) string = "RGB mosaic"
        DroneScale = 6                         % drawn 6x its size so it is visible over the field (stated on screen)
        CleanMinScore = 0.9                    % clean view after landing: pins with score >= this, inside the area
        Scene = gobjects(0)                     % V22-T19 display-only props: trees, scrub, GCS, vehicle (outside sensor coverage)
        Fence = gobjects(0)                     % V22-T19 perimeter fence and warning signs around the survey area
        ScenarioName = "VIRTUAL western-border plain (fictitious, SIMULATION)"
        KeepOuts = {}                           % V22-T15 keep-out (no-fly) polygons, ENU m
        EventDetails = []                       % V22-T17 full public detector events (features, score components, validity)
        InspectFig = []
        EvalFig = []                            % V22-T18 evaluation and impact window
        Sha = table()                           % V22-T16 candidate SHA polygons (from the displayed suspected anomalies)
        ShaH = gobjects(0)
        LastReport = strings(0, 1)              % V22-T16 files of the last survey report
        KeepOutH = gobjects(0)
        Brief = []                              % V22-T15 last mission brief (mgv22.defence.missionBrief)
        BriefFig = []
    end
    properties (Access = private)
        Priv = []; Eng = []; Sys = []; Det = []
        PickMode = ""; Stop = false; Paused = false; Speed = "1x"; RenderEvery = 4
        LidarBuf = zeros(0, 3); LidarSeq = uint64(0); RgbSeq = uint64(0); ThSeq = uint64(0)
        G = struct()                           % mosaic grid: x, y, X, Y, Z, in, rgb, th, best, seen, thRange
        RotorAngle = 0; Hfov = 70; ImgW = 320
    end
    properties (Constant)
        VirtualOrigin = [-20 75 0]              % FICTITIOUS demo origin (open sea, southern Indian Ocean), never a real site
        Airframes = struct('name', {"Survey quad (heavy-lift, 977 Wh)", "Small quad (99 Wh)"}, ...
            'BatteryWh', {977, 99}, 'CruisePowerW', {900, 220}, 'HoverPowerW', {820, 180})   % SIMULATED parameters
        BannerText = "SIMULATION ONLY — virtual field, simulated drone and sensors — suspected anomalies are indirect evidence, NOT verified mines"
        Bg = [0.07 0.09 0.12]; Panel = [0.11 0.13 0.17]; Fg = [0.93 0.96 0.98]; Accent = [0.30 0.75 1.00]
    end

    methods
        function obj = MissionWorld3D(opts)
            arguments
                opts.Preset (1,1) string = "TRAINING_FIELD_A"
                opts.Visible (1,1) string {mustBeMember(opts.Visible, ["on","off"])} = "on"
                opts.RenderEvery (1,1) double {mustBeInteger, mustBePositive} = 4
                opts.Speed (1,1) string {mustBeMember(opts.Speed, ["1x","2x","Max"])} = "1x"
            end
            obj.Preset = opts.Preset; obj.RenderEvery = opts.RenderEvery; obj.Speed = opts.Speed;
            s0 = mgv21.scenario.defaultSurvey(obj.Preset);
            pub0 = mgv21.scenario.buildPublicMission(obj.Preset, s0);
            obj.World = mgv21.scenario.buildWorld(pub0);
            obj.Survey = s0;
            try
                cfg = mgv2.sensors.defaultSensorConfig();
                if isfield(cfg, 'RGB_NADIR') && isfield(cfg.RGB_NADIR, 'fov_h_deg'), obj.Hfov = cfg.RGB_NADIR.fov_h_deg; end
                if isfield(cfg, 'RGB_NADIR') && isfield(cfg.RGB_NADIR, 'image_width'), obj.ImgW = cfg.RGB_NADIR.image_width; end
            catch
                % keep the documented defaults (70 deg, 320 px)
            end
            obj.buildUi(opts.Visible);
            obj.drawWorld();
            obj.TakeoffXY = double(s0.home_enu_m(:)'); obj.Corners = double(s0.polygon_enu_m);
            obj.updateGridReadout(); obj.drawPlanMarks(); obj.previewRoute(true);
            obj.updateSteps();
            obj.status("Step 1: draw your survey area (or keep the default one), then place the take-off, set the grid and START MISSION.");
        end

        % ------------------------------------------------------------------ plan
        function startField(obj)
            obj.requirePlanning();
            obj.Corners = zeros(0, 2); obj.invalidatePlan(); obj.drawPlanMarks(); obj.clearPreview();
            obj.setPick("corner"); obj.setCamera("Top-down");
            obj.status("Click the corners of the survey area on the map, in order around it (3 to 12). Then press Done.");
        end

        function addCorner(obj, xy)
            obj.requirePlanning();
            if size(obj.Corners, 1) >= 12, obj.status("At most 12 corners. Press Done.", true); return; end
            obj.Corners(end+1, :) = double(xy(1:2)); obj.invalidatePlan(); obj.drawPlanMarks();
            if size(obj.Corners, 1) >= 3, obj.previewRoute(true); end
            obj.updateSteps();
        end

        function undoCorner(obj)
            if isempty(obj.Corners), return; end
            obj.Corners(end, :) = []; obj.invalidatePlan(); obj.drawPlanMarks();
            if size(obj.Corners, 1) >= 3, obj.previewRoute(true); else, obj.clearPreview(); end
            obj.updateSteps();
        end

        function finishField(obj)
            obj.setPick("");
            if size(obj.Corners, 1) < 3, obj.status("A survey area needs at least 3 corners.", true); return; end
            obj.drawPlanMarks(); obj.previewRoute(false); obj.setCamera("Orbit"); obj.updateSteps();
        end

        function setTakeoff(obj, xy)
            obj.requirePlanning(); obj.setPick("");
            obj.TakeoffXY = double(xy(1:2)); obj.invalidatePlan(); obj.drawPlanMarks();
            if size(obj.Corners, 1) >= 3, obj.previewRoute(true); end
            obj.updateSteps();
        end

        function setGrid(obj, opts)
            arguments
                obj
                opts.Altitude double = []
                opts.Overlap double = []
                opts.Spacing double = []
                opts.Heading double = []
                opts.Speed double = []
                opts.Targets double = []
                opts.Seed double = []
            end
            C = obj.Controls;
            map = struct('Altitude', 'alt', 'Overlap', 'overlap', 'Heading', 'heading', 'Speed', 'speed', 'Targets', 'targets', 'Seed', 'seed');
            for f = string(fieldnames(map))'
                if ~isempty(opts.(f)), C.(map.(f)).Value = opts.(f); end
            end
            obj.updateGridReadout();
            if ~isempty(opts.Spacing), C.spacingOut.Text = sprintf('%.1f m', opts.Spacing); C.spacingOut.UserData = opts.Spacing; end
            obj.invalidatePlan();
            if size(obj.Corners, 1) >= 3, obj.previewRoute(true); end
        end

        function alignToField(obj)
            %ALIGNTOFIELD Survey lines along the longest side of the area (fewest turns).
            P = obj.Corners; if size(P, 1) < 2, return; end
            D = diff([P; P(1, :)]); [~, k] = max(hypot(D(:, 1), D(:, 2)));
            obj.Controls.heading.Value = mod(atan2d(D(k, 1), D(k, 2)), 180);
            obj.invalidatePlan(); if size(P, 1) >= 3, obj.previewRoute(true); end
        end

        function rep = plan(obj)
            %PLAN Validate the operator's survey with the V2.1 rules; draw the route. Errors explain a refusal.
            obj.requirePlanning(); obj.setPick("");
            try
                [s, rep, pub] = obj.trySurvey();
            catch err
                obj.invalidatePlan(); obj.status("Route refused: " + string(err.message), true); rethrow(err);
            end
            obj.Survey = s; obj.Report = rep; obj.Pub = pub; obj.Corners = double(s.polygon_enu_m); obj.Phase = "PLANNED";
            obj.drawPlanMarks(); obj.drawRoute(pub, false); obj.updateRouteOut(rep);
            obj.Controls.fly.Enable = "on"; obj.updateSteps();
            obj.status(sprintf("Ready: %d survey lines, %.0f m of path, about %s of flight over %.0f m². Press START MISSION.", ...
                rep.n_lines, rep.survey_length_m, obj.mmss(rep.est_flight_s), rep.area_m2));
        end

        % ------------------------------------------------------------------ fly
        function fly(obj, opts)
            %FLY Plan if needed, lock private synthetic targets and fly the real V2 pipeline with the live map.
            arguments
                obj
                opts.MaxTicks (1,1) double {mustBePositive} = inf
                opts.AutoChase (1,1) logical = true
            end
            if obj.Phase == "PLAN", obj.plan(); end
            if obj.Phase ~= "PLANNED", error('mgv22:NotPlanned', 'Plan a valid route before take-off.'); end
            C = obj.Controls; pub = obj.Pub; w = obj.World;
            n = round(C.targets.Value);
            if n == 0
                spec = mgv21.placement.defaultPlacement("NONE");
            else
                spec = mgv21.placement.defaultPlacement("RANDOM"); spec.count = n; spec.seed = round(C.seed.Value); spec.visible_fraction = 0.75;
            end
            obj.Priv = mgv21.placement.lockScenario(spec, pub, w);          % PRIVATE: never drawn before evaluation
            env = mgv2.sensors.defaultEnvironment(pub.environment_mode);
            obj.Eng = mgv2.engine.MissionEngine(pub.mission, mgv2.scene.terrainProvider(w));
            obj.Sys = mgv2.sensors.SensorSystem(w, pub.mission, Environment=env, SurfaceFeatures=obj.Priv.surface_features);
            obj.Det = mgv2.detect.AnomalyDetector(w, pub.mission); obj.Det.attach(obj.Sys);
            obj.Sys.attach(obj.Eng);
            obj.resetFlightGraphics();
            obj.Phase = "FLYING"; obj.Stop = false; obj.Paused = false; obj.setFlyingControls(true); obj.updateSteps();
            obj.status("Mission started: synthetic targets locked and hidden. The map builds under the drone.");
            if opts.AutoChase, obj.setCamera("Follow"); end
            eng = obj.Eng; eng.start(); t0 = tic; sim0 = eng.time();
            while ~obj.Stop && eng.TickId < opts.MaxTicks && isvalid(obj) && obj.isOpen()
                if obj.Paused, drawnow; pause(0.05); t0 = tic; sim0 = eng.time(); continue; end
                if ~eng.step(), break; end
                if mod(eng.TickId, obj.RenderEvery) == 0
                    obj.safeRender(false);
                    if obj.Speed ~= "Max"
                        rate = 1 + (obj.Speed == "2x");
                        lag = (eng.time() - sim0) / rate - toc(t0);
                        if lag > 0, pause(lag); end
                    end
                end
            end
            if ~isvalid(obj) || ~obj.isOpen(), return; end
            if ~eng.isTerminal(), eng.abort("stopped from the 3D mission world", "OPERATOR_ABORT"); end
            obj.safeRender(true);
            try
                obj.finish();
            catch err                                       % never leave the controls locked in FLYING
                obj.Phase = "DONE"; obj.setFlyingControls(false);
                obj.status("Mission ended; results could not be completed: " + string(err.message), true);
            end
        end

        function pauseResume(obj)
            if obj.Phase ~= "FLYING", return; end
            obj.Paused = ~obj.Paused;
            obj.Controls.pause.Text = char(ifelse(obj.Paused, "Resume", "Pause"));
            obj.status(ifelse(obj.Paused, "Paused.", "Flying…"));
        end

        function abortFlight(obj)
            if obj.Phase == "FLYING", obj.Stop = true; end
        end

        function newPlan(obj)
            %NEWPLAN Back to planning, keeping the area and the take-off.
            if obj.Phase == "FLYING", return; end
            obj.setEvaluation(false); obj.applyCleanView(false); obj.resetFlightGraphics(); obj.clearMarks(); obj.drawSha([]);
            obj.Controls.report.Enable = 'off';
            obj.Priv = []; obj.Eng = []; obj.Sys = []; obj.Det = []; obj.Events = []; obj.Evaluation = [];
            obj.Phase = "PLAN"; obj.setFlyingControls(false); obj.Controls.evaluation.Enable = "off"; obj.Controls.fly.Enable = "on";
            obj.ResultText.Text = 'Results appear after the mission.'; obj.drawPlanMarks(); obj.previewRoute(true);
            obj.placeDrone(obj.TakeoffXY, eye(3)); obj.updateSteps(); obj.setCamera("Orbit");
            obj.Hud.Text = ' PLANNING  ·  draw the survey area, place the take-off, set the grid, then START MISSION';
            obj.status("Plan again: change the area, the take-off or the grid, then START MISSION.");
        end

        % ------------------------------------------------------------------ view and results
        function setCamera(obj, mode)
            mode = string(mode); if mode == "Chase", mode = "Follow"; end
            if ~ismember(mode, ["Orbit", "Follow", "Top-down"]), error('mgv22:InvalidCamera', 'Camera must be Orbit, Follow or Top-down.'); end
            obj.Camera = mode; ax = obj.Axes3D;
            if mode == "Orbit"
                camva(ax, 'auto'); camup(ax, [0 0 1]); view(ax, -38, 34); axis(ax, obj.worldLimits()); camzoom(ax, 1.25);
            elseif mode == "Top-down" && (obj.Phase ~= "FLYING" || isempty(obj.Eng))
                camva(ax, 'auto'); view(ax, 0, 90); camup(ax, [0 1 0]); axis(ax, obj.worldLimits());
            end
            if mode ~= "Orbit" && obj.Phase == "FLYING" && ~isempty(obj.Eng), obj.followCamera(obj.Eng.snapshot()); end
            obj.syncCameraButtons();
        end

        function setMapLayer(obj, layer)
            layer = string(layer);
            if ~ismember(layer, ["RGB mosaic", "Thermal mosaic", "Off"]), error('mgv22:InvalidLayer', 'Map layer must be RGB mosaic, Thermal mosaic or Off.'); end
            obj.MapLayer = layer; obj.Controls.layer.Value = char(layer); obj.paintMosaic();
        end

        function setEvaluation(obj, tf)
            %SETEVALUATION Reveal (true) or hide the synthetic targets and the statistics. Only after the flight.
            h = obj.TruthMarks(isgraphics(obj.TruthMarks)); if ~isempty(h), delete(h); end
            obj.TruthMarks = gobjects(0);
            obj.Controls.evaluation.Value = logical(tf) && obj.Phase == "DONE";
            if ~(tf && obj.Phase == "DONE" && ~isempty(obj.Evaluation)), obj.updateResultText(false); return; end
            E = obj.Evaluation; T = E.targets; ax = obj.Axes3D;
            z = obj.zAt(T.x_east_m, T.y_north_m) + 0.25;
            obj.TruthMarks(1) = plot3(ax, T.x_east_m, T.y_north_m, z, 'x', 'MarkerSize', 16, 'LineWidth', 3, 'Color', [0.25 1 0.4], ...
                'DisplayName', 'SYNTHETIC target (evaluation only)', 'PickableParts', 'none');
            th = linspace(0, 2 * pi, 32);
            for k = 1:height(T)
                tag = "T" + k; if T.matched(k), tag = tag + " ✓"; end
                obj.TruthMarks(end+1) = plot3(ax, T.x_east_m(k) + 1.3 * cos(th), T.y_north_m(k) + 1.3 * sin(th), z(k) + 0 * th, '-', ...
                    'Color', [0.25 1 0.4], 'LineWidth', 1.5, 'PickableParts', 'none');
                obj.TruthMarks(end+1) = text(ax, T.x_east_m(k), T.y_north_m(k), z(k) + 2.2, tag, 'Color', [0.25 1 0.4], ...
                    'FontWeight', 'bold', 'FontSize', 10, 'HorizontalAlignment', 'center', 'PickableParts', 'none');
            end
            obj.updateResultText(true);
            obj.showEvaluation();
        end

        function showEvaluation(obj)
            %SHOWEVALUATION V22-T18 evaluation and impact window (after the flight, behind the Evaluation box):
            %   detection vs false alarms against SYNTHETIC ground truth with the clean-view threshold marked, the
            %   sensor-honesty table, the comparison with manual clearance framed as prioritisation, and the roadmap.
            if obj.Phase ~= "DONE" || isempty(obj.Evaluation), error('mgv22:NoMission', 'Fly a mission first.'); end
            E = obj.Evaluation;
            if ~isempty(obj.EvalFig) && isvalid(obj.EvalFig), delete(obj.EvalFig); end
            f = uifigure('Name', 'MineGuard — evaluation and impact (SIMULATION, synthetic ground truth)', 'Position', [140 110 980 600], ...
                'Color', obj.Panel, 'Visible', obj.Figure.Visible);
            theme(f, "dark"); obj.EvalFig = f;
            g = uigridlayout(f, [2 1], 'RowHeight', {'1x', 30}, 'BackgroundColor', obj.Panel);
            tg = uitabgroup(g);
            t1 = uitab(tg, 'Title', 'Detection vs false alarms'); g1 = uigridlayout(t1, [1 2], 'ColumnWidth', {'1.4x', '1x'});
            ax = uiaxes(g1); hold(ax, 'on'); grid(ax, 'on');
            if ~isempty(E.curve)
                c = E.curve; plot(ax, c.fa_per_ha, 100 * c.detection, '-o', 'LineWidth', 2, 'Color', obj.Accent, 'MarkerSize', 4);
                k = find(c.threshold >= obj.CleanMinScore, 1, 'last');
                if ~isempty(k), plot(ax, c.fa_per_ha(k), 100 * c.detection(k), 'p', 'MarkerSize', 16, 'MarkerFaceColor', [1 0.6 0.1], 'MarkerEdgeColor', 'k'); end
            end
            xlabel(ax, 'False alarms per hectare (in the survey area)'); ylabel(ax, 'Synthetic targets detected [%]'); ylim(ax, [0 100]);
            title(ax, 'Operating curve as the score threshold is lowered (SIMULATION)');
            if E.n_visible > 0, ci = sprintf('%.0f–%.0f %%', 100 * E.ci(1), 100 * E.ci(2)); else, ci = 'n/a'; end
            L1 = [sprintf("Synthetic targets placed: %d (%d with a visible surface signature)", E.n_targets, E.n_visible); ...
                sprintf("Detected (visible signature): %d of %d, 95 %% interval %s", E.tp_visible, E.n_visible, ci); ...
                sprintf("False alarms in the area: %d = %.1f per ha (95 %% interval %.1f–%.1f)", E.fp_in_field, E.fa.per_ha, E.fa.lo_per_ha, E.fa.hi_per_ha); ...
                sprintf("Star: the clean-view threshold (score >= %.2f) used after landing.", obj.CleanMinScore); ""; ...
                "Ground truth = SYNTHETIC targets placed by the simulator. One small run: the intervals are wide."; ...
                "Detection capability is NOT validated; real performance needs sensor data and field trials."];
            uitextarea(g1, 'Value', cellstr(L1), 'Editable', 'off', 'FontSize', 13, 'FontColor', obj.Fg, 'BackgroundColor', [0.05 0.06 0.08]);
            t2 = uitab(tg, 'Title', 'Sensor capability'); g2 = uigridlayout(t2, [1 1]);
            S = ["RGB camera (simulated)", "Surface disturbance, colour/texture contrast, debris", "Buried objects, objects under vegetation, night", "In MineGuard";
                 "Thermal LWIR (simulated)", "Temperature contrast of disturbed soil (best at dawn/dusk)", "Deep or long-buried objects; works only with thermal contrast", "In MineGuard";
                 "LiDAR (simulated)", "Micro-relief: craters, trenches, mounds, ground disturbance", "Objects flush with the ground; what lies below the surface", "In MineGuard";
                 "Ground-penetrating radar", "Subsurface objects incl. low-metal (research systems)", "Wet or cluttered soil degrades it; low and slow flight needed", "Future payload";
                 "Magnetometer", "Ferrous objects, UXO", "Low-metal mines; the drone's own magnetic noise", "Future payload"];
            uitable(g2, 'Data', cellstr(S), 'ColumnName', {'Sensor', 'Can show', 'Cannot show', 'Status'}, 'ColumnWidth', {190, 300, 300, 110}, 'FontSize', 12);
            t3 = uitab(tg, 'Title', 'Impact vs manual clearance'); g3 = uigridlayout(t3, [1 1]);
            rate = 44; a = E.area_m2; ha = a / 1e4;
            L3 = [sprintf("Survey area: %.0f m² (%.2f ha). Simulated drone survey: %.1f min of flight.", a, ha, E.flight_s / 60); ""; ...
                sprintf("Manual clearance of the same area at about %d m² per deminer-day (GICHD average; site conditions vary widely): about %.0f deminer-days.", rate, a / rate); ...
                sprintf("Per hectare: about %.0f deminer-days. Per km²: about %.0f deminer-days.", 1e4 / rate, 1e6 / rate); ""; ...
                "How MineGuard would help: as a PRIORITISATION aid for non-technical survey, it shows where deminers should go first"; ...
                "(candidate SHAs recommended for technical survey) and keeps people out of the area while the drone flies (stand-off)."; ...
                "It does not clear land, does not certify land and does not replace deminers or technical survey."; ""; ...
                "Context (sources in v2_2/docs/DEFENCE_DEMO_PLAN.md): about 2 million mines were laid in Op Parakram (Landmine Monitor);"; ...
                "LoC mines are still set off by forest fires (Mine Action Review 2025); HQ Northern Command RFI (Dec 2024, secondary source)"; ...
                "asked for mine/IED-detecting mini-UAVs with >= 45 min endurance."];
            uitextarea(g3, 'Value', cellstr(L3), 'Editable', 'off', 'FontSize', 13, 'FontColor', obj.Fg, 'BackgroundColor', [0.05 0.06 0.08]);
            t4 = uitab(tg, 'Title', 'Roadmap'); g4 = uigridlayout(t4, [1 1]);
            L4 = ["NOW — TRL 3–4: simulation concept demonstrator (this application): mission planning, simulated RGB/thermal/LiDAR, fusion,"; ...
                "   candidate SHA mapping, honest evaluation against synthetic ground truth, NTS-style report."; ""; ...
                "NEXT — TRL 4–5: real sensor datasets (thermal/RGB/LiDAR over seeded inert targets), detector retrained and re-evaluated on a sealed test."; ...
                "THEN — TRL 5–6: payload integration (thermal + LiDAR, later GPR/magnetometer with Indian partners) on a survey quad; field trial on a"; ...
                "   known test range with the Army Corps of Engineers; validated detection and false-alarm rates with confidence intervals."; ...
                "FUNDING PATH: iDEX (DISC / Open Challenge up to ₹1.5 Cr; Prime up to ₹10 Cr), milestone-based; Atmanirbhar (indigenous) content."; ""; ...
                "Wording: suspected anomaly, indirect evidence, candidate SHA for technical survey, prioritisation aid."];
            uitextarea(g4, 'Value', cellstr(L4), 'Editable', 'off', 'FontSize', 13, 'FontColor', obj.Fg, 'BackgroundColor', [0.05 0.06 0.08]);
            uilabel(g, 'Text', char(mgv22.wording().suspected + "  ·  evaluation against SYNTHETIC targets only"), 'FontColor', [1 0.6 0.5], 'FontWeight', 'bold');
        end

        function inspectEvent(obj, k)
            %INSPECTEVENT V22-T17 evidence window for suspected anomaly k (click a pin): RGB and thermal chips cut from
            %   the live orthomosaic, VIRTUAL grid reference, score and its per-sensor components, sensor validity,
            %   features, uncertainty and observations. Public detector output only; never truth.
            if isempty(obj.EventDetails) || k < 1 || k > numel(obj.EventDetails), error('mgv22:NoEvent', 'No suspected anomaly %d.', k); end
            e = obj.EventDetails(k); x = e.x_est_m; y = e.y_est_m;
            if ~isempty(obj.InspectFig) && isvalid(obj.InspectFig), delete(obj.InspectFig); end
            f = uifigure('Name', sprintf('MineGuard — suspected anomaly S%d evidence (SIMULATION)', k), 'Position', [160 140 860 520], ...
                'Color', obj.Panel, 'Visible', obj.Figure.Visible);
            theme(f, "dark"); obj.InspectFig = f;
            g = uigridlayout(f, [3 3], 'RowHeight', {34, '1x', 40}, 'ColumnWidth', {250, 250, '1x'}, 'BackgroundColor', obj.Panel);
            ttl = uilabel(g, 'Text', sprintf('SUSPECTED ANOMALY S%d  ·  score %.2f  ·  %s', k, e.model_score, string(e.detection_basis)), ...
                'FontSize', 15, 'FontWeight', 'bold', 'FontColor', obj.Accent); ttl.Layout.Column = [1 3];
            [rgbChip, thChip] = obj.chipsAt(x, y, 4);
            a1 = uiaxes(g); image(a1, rgbChip); axis(a1, 'image', 'off'); title(a1, 'RGB mosaic 8 × 8 m (simulated)', 'Color', obj.Fg, 'FontSize', 10);
            a2 = uiaxes(g); imagesc(a2, thChip, 'AlphaData', isfinite(thChip)); axis(a2, 'image', 'off'); colormap(a2, hot(256)); colorbar(a2, 'Color', 'w');
            title(a2, 'Thermal mosaic, K (simulated)', 'Color', obj.Fg, 'FontSize', 10);
            mapped = any(isfinite(thChip(:))) || any(rgbChip(:) > 0.16);
            for ax2 = [a1 a2]
                ax2.YDir = 'normal'; hold(ax2, 'on');
                plot(ax2, size(rgbChip, 2) / 2 + 0.5, size(rgbChip, 1) / 2 + 0.5, '+', 'Color', 'c', 'MarkerSize', 16, 'LineWidth', 2);
                if ~mapped
                    text(ax2, size(rgbChip, 2) / 2 + 0.5, size(rgbChip, 1) * 0.2 + 0.5, {'outside the mapped', 'survey area: no chip'}, 'Color', 'w', ...
                        'HorizontalAlignment', 'center', 'FontSize', 10, 'FontWeight', 'bold');
                end
            end
            ll = mgv22.geo.enuToWgs84([x y 0], obj.VirtualOrigin); gr = mgv22.defence.gridRef(ll(1), ll(2));
            sc = e.score_components; mv = e.modality_validity; ft = e.features;
            val = strings(0, 1);
            for m = string(fieldnames(mv))'
                v = mv.(m); ok = "valid"; if isstruct(v) && isfield(v, 'valid') && ~v.valid, ok = "invalid"; end
                val(end+1) = m + ": " + ok; %#ok<AGROW>
            end
            L = [sprintf("Position (VIRTUAL): E %.1f m, N %.1f m  ±%.2f m", x, y, e.uncertainty_m); "MGRS (VIRTUAL): " + gr.mgrs; ...
                sprintf("Observations: %d frames, t %.1f–%.1f s", e.n_observations, e.first_t_s, e.last_t_s); ...
                "Fusion: " + string(sc.score_mode) + sprintf("  (RGB support %.2f, thermal support %.2f)", sc.rgb_support, sc.thermal_support); ...
                "Sensors: " + strjoin(val, ", "); ...
                sprintf("Thermal deviation %.2f K (polarity %+d); RGB contrast z %s", ft.thermal_deviation_K, ft.thermal_polarity, num2str(ft.rgb_contrast_z, 3)); ...
                sprintf("LiDAR: %.3f m above terrain, roughness %.3f m, %d returns, context %s", ft.lidar_height_above_terrain_m, ft.lidar_roughness_m, ft.lidar_returns, string(ft.lidar_context)); ...
                "Detector label: " + string(e.label_text)];
            t = uitextarea(g, 'Value', cellstr(L), 'Editable', 'off', 'FontName', 'Menlo', 'FontSize', 12, 'FontColor', obj.Fg, 'BackgroundColor', [0.05 0.06 0.08]);
            t.Layout.Row = 2; t.Layout.Column = 3;
            ft2 = uilabel(g, 'Text', char(mgv22.wording().suspected + "  ·  recommended for technical survey, not a confirmation"), 'FontColor', [1 0.6 0.5], 'FontWeight', 'bold');
            ft2.Layout.Row = 3; ft2.Layout.Column = [1 3];
        end

        function files = writeReport(obj, folder)
            %WRITEREPORT V22-T16 NTS-style survey report of the last mission: report.html (+ PDF and snapshot),
            %   anomalies.csv and sha.geojson with VIRTUAL coordinates at the fictitious origin. Public data only
            %   (no synthetic targets or evaluation). Default folder: ~/Documents/MineGuard_reports/<time> (never
            %   inside the repository). Opens the HTML in the browser when the window is visible.
            if obj.Phase ~= "DONE", error('mgv22:NoMission', 'Fly a mission before writing the survey report.'); end
            if nargin < 2
                home = getenv('HOME'); if isempty(home), home = getenv('USERPROFILE'); end
                folder = fullfile(home, 'Documents', 'MineGuard_reports', char(datetime('now', 'Format', 'yyyyMMdd_HHmmss')));
            end
            ev = obj.Events; C = obj.Controls;
            R = struct('brief', string(obj.Brief.lines), 'area_polygon', obj.Corners, 'takeoff', obj.TakeoffXY, ...
                'coverage', obj.CoverageFraction, 'events', ev, 'sha', obj.Sha, 'figure', obj.Figure, 'origin', obj.VirtualOrigin, ...
                'stats', [sprintf("Area mapped by the simulated RGB camera: %.0f %%", 100 * obj.CoverageFraction); ...
                          sprintf("Suspected anomalies: %d in total; %d shown with display filter (min score %.2f, area only %s)", ...
                              numel(ev), obj.ShownMarks, C.minScore.Value, string(C.inField.Value)); ...
                          sprintf("Candidate SHA polygons from the displayed anomalies: %d", height(obj.Sha)); ...
                          "Detection capability is NOT validated: see the evaluation screen (synthetic targets only)."]);
            files = mgv22.defence.surveyReport(R, folder);
            obj.LastReport = files;
            obj.status("Survey report written: " + string(folder));
            html = files(endsWith(files, ".html"));
            if obj.Figure.Visible == "on" && ~isempty(html), web(char(html(1)), '-browser'); end
        end

        function r = results(obj)
            ev = obj.Events; if isempty(ev), ev = struct('x_est_m', {}, 'y_est_m', {}, 'model_score', {}); end
            r = struct('phase', obj.Phase, 'ticks', obj.Ticks, 'suspected', numel(ev), 'shown', obj.ShownMarks, ...
                'coverage', obj.CoverageFraction, 'cloud_points', obj.CloudPoints, 'mosaic_frames', obj.MosaicFrames, ...
                'events', ev, 'pub', obj.Pub, 'report', obj.Report, 'takeoff', obj.TakeoffXY, 'corners', obj.Corners);
        end

        function tf = isOpen(obj)
            tf = ~isempty(obj.Figure) && isvalid(obj.Figure);
        end

        function delete(obj)
            obj.Stop = true;
            if ~isempty(obj.BriefFig) && isvalid(obj.BriefFig), delete(obj.BriefFig); end
            if ~isempty(obj.InspectFig) && isvalid(obj.InspectFig), delete(obj.InspectFig); end
            if ~isempty(obj.EvalFig) && isvalid(obj.EvalFig), delete(obj.EvalFig); end
            if obj.isOpen(), delete(obj.Figure); end
            obj.Priv = [];
        end
    end

    methods (Access = private)
        % ================================================================== UI
        function buildUi(obj, visible)
            bg = obj.Bg; panel = obj.Panel; fg = obj.Fg;
            scr = get(groot, 'ScreenSize'); wh = [min(1640, scr(3) - 40) min(960, scr(4) - 90)];   % fit a laptop screen
            fig = uifigure('Name', 'MineGuard — 3D Mission World (SIMULATION ONLY)', 'Position', [20 40 wh], ...
                'Color', bg, 'Visible', 'off', 'Tag', 'mgv22_world3d');
            theme(fig, "dark"); fig.CloseRequestFcn = @(~, ~) delete(obj); obj.Figure = fig;
            g = uigridlayout(fig, [2 1], 'RowHeight', {44, '1x'}, 'Padding', [8 6 8 8], 'RowSpacing', 6, 'BackgroundColor', bg);
            top = uigridlayout(g, [1 2], 'ColumnWidth', {360, '1x'}, 'Padding', 0, 'BackgroundColor', bg);
            uilabel(top, 'Text', 'MineGuard  ·  3D Mission World', 'FontSize', 20, 'FontWeight', 'bold', 'FontColor', fg);
            obj.Banner = uilabel(top, 'Text', obj.BannerText, 'FontWeight', 'bold', 'FontColor', 'w', 'FontSize', 12, ...
                'BackgroundColor', [0.55 0.10 0.10], 'HorizontalAlignment', 'center');
            body = uigridlayout(g, [1 2], 'ColumnWidth', {'1x', 520}, 'Padding', 0, 'ColumnSpacing', 8, 'BackgroundColor', bg);
            left = uigridlayout(body, [4 1], 'RowHeight', {50, '1x', 34, 24}, 'Padding', 0, 'RowSpacing', 4, 'BackgroundColor', bg);
            obj.Hud = uilabel(left, 'Text', ' PLANNING  ·  draw the survey area, place the take-off, set the grid, then START MISSION', ...
                'FontName', 'Menlo', 'FontSize', 13, 'FontWeight', 'bold', 'FontColor', 'w', 'BackgroundColor', [0.03 0.04 0.06], 'WordWrap', 'on');
            sky = uigridlayout(left, [1 1], 'Padding', 0, 'BackgroundColor', [0.66 0.76 0.86]);        % hazy day sky behind the 3D view
            obj.Axes3D = uiaxes(sky, 'Color', 'none', 'Tag', 'world3d_axes');
            obj.buildToolbar(left, fg);
            obj.StatusText = uilabel(left, 'Text', '', 'FontColor', [1 0.85 0.45], 'FontWeight', 'bold', 'FontSize', 13);
            right = uigridlayout(body, [3 1], 'RowHeight', {470, '1x', 90}, 'Padding', 0, 'RowSpacing', 8, 'BackgroundColor', bg);
            obj.buildSteps(right, panel, fg);
            sens = uigridlayout(right, [2 2], 'Padding', 6, 'RowSpacing', 4, 'ColumnSpacing', 6, 'BackgroundColor', panel);
            obj.AxRGB = obj.sensorAxes(sens, 'RGB camera (simulated)', fg);
            obj.AxThermal = obj.sensorAxes(sens, 'Thermal LWIR, K (simulated)', fg);
            obj.AxLidar = obj.sensorAxes(sens, 'LiDAR range, m (simulated)', fg);
            info = uigridlayout(sens, [1 1], 'Padding', 6, 'BackgroundColor', [0.05 0.06 0.08]);
            obj.TelemetryText = uilabel(info, 'Text', 'Telemetry appears after take-off.', 'FontColor', fg, 'FontName', 'Menlo', 'FontSize', 11, ...
                'VerticalAlignment', 'top', 'WordWrap', 'on');
            obj.ResultText = uilabel(right, 'Text', 'Results appear after the mission.', 'FontColor', fg, 'FontSize', 12, ...
                'WordWrap', 'on', 'VerticalAlignment', 'top', 'BackgroundColor', panel);
            fig.Visible = visible;
        end

        function buildToolbar(obj, parent, fg)
            t = uigridlayout(parent, [1 11], 'ColumnWidth', {70, 70, 80, 80, 12, 120, 60, 100, 90, '1x', 120}, 'Padding', 0, 'ColumnSpacing', 4, 'BackgroundColor', obj.Bg);
            C = obj.Controls;
            C.camOrbit = uibutton(t, 'state', 'Text', 'Orbit', 'ValueChangedFcn', @(~, ~) obj.guard(@() obj.setCamera("Orbit")));
            C.camFollow = uibutton(t, 'state', 'Text', 'Follow', 'ValueChangedFcn', @(~, ~) obj.guard(@() obj.setCamera("Follow")));
            C.camTop = uibutton(t, 'state', 'Text', 'Top-down', 'ValueChangedFcn', @(~, ~) obj.guard(@() obj.setCamera("Top-down")));
            C.camReset = uibutton(t, 'Text', 'Reset view', 'ButtonPushedFcn', @(~, ~) obj.guard(@() obj.setCamera("Orbit")));
            uilabel(t, 'Text', '');
            C.layer = uidropdown(t, 'Items', {'RGB mosaic', 'Thermal mosaic', 'Off'}, 'Value', 'RGB mosaic', ...
                'ValueChangedFcn', @(src, ~) obj.guard(@() obj.setMapLayer(src.Value)), 'Tooltip', 'Map layer draped on the field');
            C.speedSel = uidropdown(t, 'Items', {'1x', '2x', 'Max'}, 'Value', char(obj.Speed), 'ValueChangedFcn', @(src, ~) obj.setSpeed(src.Value), ...
                'Tooltip', 'Simulation speed');
            C.lidar = uicheckbox(t, 'Text', 'LiDAR cloud', 'Value', true, 'FontColor', fg, 'ValueChangedFcn', @(src, ~) obj.showCloud(src.Value));
            C.inField = uicheckbox(t, 'Text', 'Area only', 'Value', false, 'FontColor', fg, 'ValueChangedFcn', @(~, ~) obj.redrawMarks(), ...
                'Tooltip', 'Show only suspected anomalies inside the survey area (display filter)');
            sl = uigridlayout(t, [1 2], 'ColumnWidth', {70, '1x'}, 'Padding', 0, 'BackgroundColor', obj.Bg);
            uilabel(sl, 'Text', 'Min score', 'FontColor', fg);
            C.minScore = uislider(sl, 'Limits', [0 1], 'Value', 0, 'MajorTicks', [], 'MinorTicks', [], 'ValueChangedFcn', @(~, ~) obj.redrawMarks());
            C.report = uibutton(t, 'Text', 'Survey report', 'FontWeight', 'bold', 'Enable', 'off', ...
                'Tooltip', 'NTS-style report (HTML/PDF, CSV, GeoJSON) with VIRTUAL coordinates, saved outside the repository', ...
                'ButtonPushedFcn', @(~, ~) obj.guard(@() obj.writeReport()));
            obj.Controls = C;
        end

        function buildSteps(obj, parent, panel, fg)
            p = uigridlayout(parent, [15 4], 'RowHeight', {22, 26, 26, 22, 26, 22, 26, 26, 26, 20, 24, 24, 22, 34, 26}, 'ColumnWidth', {'1x', '1x', '1x', '1x'}, ...
                'Padding', [10 8 10 8], 'RowSpacing', 5, 'ColumnSpacing', 6, 'BackgroundColor', panel);
            C = obj.Controls; ac = obj.Accent;
            head = @(txt, r) obj.place(uilabel(p, 'Text', txt, 'FontWeight', 'bold', 'FontColor', ac, 'FontSize', 13), r, [1 4]);
            lab = @(txt, r, c) obj.place(uilabel(p, 'Text', txt, 'FontColor', fg), r, c);
            obj.StepLabels = gobjects(1, 4);
            obj.StepLabels(1) = head('①  SURVEY AREA  (zig-zag route)', 1);
            C.field = obj.place(uibutton(p, 'Text', 'Draw area', 'FontWeight', 'bold', 'ButtonPushedFcn', @(~, ~) obj.guard(@() obj.startField())), 2, 1);
            C.undo = obj.place(uibutton(p, 'Text', 'Undo', 'ButtonPushedFcn', @(~, ~) obj.guard(@() obj.undoCorner())), 2, 2);
            C.finish = obj.place(uibutton(p, 'Text', 'Done', 'ButtonPushedFcn', @(~, ~) obj.guard(@() obj.finishField())), 2, 3);
            C.areaOut = obj.place(uilabel(p, 'Text', '', 'FontColor', fg), 2, 4);
            C.routeOut = obj.place(uilabel(p, 'Text', '', 'FontColor', [0.75 0.85 0.95], 'FontSize', 11), 3, [1 4]);
            obj.StepLabels(2) = head('②  TAKE-OFF POINT', 4);
            C.takeoff = obj.place(uibutton(p, 'Text', 'Place take-off', 'FontWeight', 'bold', 'ButtonPushedFcn', @(~, ~) obj.guard(@() obj.beginTakeoff())), 5, [1 2]);
            C.takeoffOut = obj.place(uilabel(p, 'Text', '', 'FontColor', fg), 5, [3 4]);
            obj.StepLabels(3) = head('③  FLIGHT GRID', 6);
            lab('Altitude AGL [m]', 7, 1); C.alt = obj.place(uieditfield(p, 'numeric', 'Value', obj.Survey.alt_agl_m, 'Limits', [3 60]), 7, 2);
            lab('Side overlap [%]', 7, 3); C.overlap = obj.place(uieditfield(p, 'numeric', 'Value', 60, 'Limits', [0 90]), 7, 4);
            lab('Heading [deg]', 8, 1); C.heading = obj.place(uieditfield(p, 'numeric', 'Value', obj.Survey.heading_deg, 'Limits', [0 360]), 8, 2);
            C.align = obj.place(uibutton(p, 'Text', 'Align to area', 'ButtonPushedFcn', @(~, ~) obj.guard(@() obj.alignToField())), 8, 3);
            lab('Speed [m/s]', 9, 1); C.speed = obj.place(uieditfield(p, 'numeric', 'Value', obj.Survey.speed_mps, 'Limits', [1 15]), 9, 2);
            lab('Line spacing', 9, 3); C.spacingOut = obj.place(uilabel(p, 'Text', '', 'FontColor', [1 0.9 0.5], 'FontWeight', 'bold'), 9, 4);
            C.gsdOut = obj.place(uilabel(p, 'Text', '', 'FontColor', [0.75 0.85 0.95], 'FontSize', 11), 10, [1 4]);
            lab('Wind [m/s]', 11, 1); C.wind = obj.place(uieditfield(p, 'numeric', 'Value', 0, 'Limits', [0 15], 'Tooltip', 'Mean wind from the west (simulated)'), 11, 2);
            C.airframe = obj.place(uidropdown(p, 'Items', cellstr([obj.Airframes.name]), 'Value', char(obj.Airframes(1).name), ...
                'Tooltip', 'SIMULATED airframe parameters for the endurance model'), 11, [3 4]);
            C.keepout = obj.place(uibutton(p, 'Text', 'Add keep-out zone', 'ButtonPushedFcn', @(~, ~) obj.guard(@() obj.toggleKeepOut())), 12, [1 2]);
            C.clearKeep = obj.place(uibutton(p, 'Text', 'Remove zones', 'ButtonPushedFcn', @(~, ~) obj.guard(@() obj.clearKeepOuts())), 12, 3);
            C.brief = obj.place(uibutton(p, 'Text', 'Mission brief', 'FontWeight', 'bold', 'ButtonPushedFcn', @(~, ~) obj.guard(@() obj.showBrief())), 12, 4);
            lab('Synthetic test targets', 13, [1 2]); C.targets = obj.place(uieditfield(p, 'numeric', 'Value', 6, 'Limits', [0 30], 'RoundFractionalValues', 'on'), 13, 3);
            C.seed = obj.place(uieditfield(p, 'numeric', 'Value', 1, 'Limits', [0 1e6], 'RoundFractionalValues', 'on', 'Tooltip', 'Target seed'), 13, 4);
            for f = ["alt", "overlap", "heading", "speed", "wind", "airframe"], C.(f).ValueChangedFcn = @(~, ~) obj.guard(@() obj.onGridChanged()); end
            obj.StepLabels(4) = head('④  FLY', 14);
            C.fly = obj.place(uibutton(p, 'Text', '▶  START MISSION', 'FontWeight', 'bold', 'FontSize', 14, 'BackgroundColor', [0.12 0.55 0.25], ...
                'FontColor', 'w', 'ButtonPushedFcn', @(~, ~) obj.guard(@() obj.fly())), 14, [2 4]);
            C.pause = obj.place(uibutton(p, 'Text', 'Pause', 'Enable', 'off', 'ButtonPushedFcn', @(~, ~) obj.pauseResume()), 15, 1);
            C.abort = obj.place(uibutton(p, 'Text', 'Abort', 'Enable', 'off', 'ButtonPushedFcn', @(~, ~) obj.abortFlight()), 15, 2);
            C.evaluation = obj.place(uicheckbox(p, 'Text', 'Evaluation', 'Enable', 'off', 'FontColor', fg, ...
                'ValueChangedFcn', @(src, ~) obj.guard(@() obj.setEvaluation(src.Value))), 15, 3);
            C.again = obj.place(uibutton(p, 'Text', 'New plan', 'Enable', 'off', 'ButtonPushedFcn', @(~, ~) obj.guard(@() obj.newPlan())), 15, 4);
            obj.Controls = C;
        end

        function ax = sensorAxes(~, parent, ttl, fg)
            ax = uiaxes(parent, 'Color', [0 0 0], 'XColor', 'none', 'YColor', 'none');
            ax.Toolbar.Visible = 'off'; disableDefaultInteractivity(ax);
            title(ax, ttl, 'Color', fg, 'FontSize', 10, 'FontWeight', 'normal');
            axis(ax, 'image'); ax.YDir = 'reverse';
        end

        function h = place(~, h, r, c)
            h.Layout.Row = r; h.Layout.Column = c;
        end

        function setSpeed(obj, v), obj.Speed = string(v); end

        function showCloud(obj, tf)
            if ~isempty(obj.Cloud) && isgraphics(obj.Cloud), obj.Cloud.Visible = char(ifelse(tf, "on", "off")); end
        end

        function syncCameraButtons(obj)
            C = obj.Controls; if ~isfield(C, 'camOrbit'), return; end
            C.camOrbit.Value = obj.Camera == "Orbit"; C.camFollow.Value = obj.Camera == "Follow"; C.camTop.Value = obj.Camera == "Top-down";
        end

        function setFlyingControls(obj, flying)
            C = obj.Controls; on = @(tf) char(ifelse(tf, "on", "off"));
            for f = ["takeoff", "field", "finish", "undo", "alt", "overlap", "heading", "align", "speed", "targets", "seed", "fly", "wind", "airframe", "keepout", "clearKeep"]
                C.(f).Enable = on(~flying);
            end
            C.pause.Enable = on(flying); C.abort.Enable = on(flying); C.again.Enable = on(~flying && obj.Phase == "DONE");
            C.pause.Text = 'Pause';
            if obj.Phase == "DONE", C.fly.Enable = 'off'; end
        end

        function updateSteps(obj)
            %UPDATESTEPS Tick marks on the guided steps and short readouts.
            if isempty(obj.StepLabels) || ~all(isgraphics(obj.StepLabels)), return; end
            base = ["SURVEY AREA  (zig-zag route)", "TAKE-OFF POINT", "FLIGHT GRID", "FLY"];
            done = [size(obj.Corners, 1) >= 3 && obj.PickMode ~= "corner", ~isempty(obj.TakeoffXY), obj.Phase ~= "PLAN" || size(obj.Corners, 1) >= 3, obj.Phase == "DONE"];
            num = ["①", "②", "③", "④"];
            for k = 1:4
                mark = ifelse(done(k), "✓ ", num(k) + "  ");
                obj.StepLabels(k).Text = char(mark + base(k));
                obj.StepLabels(k).FontColor = ifelse(done(k), [0.45 0.9 0.55], obj.Accent);
            end
            C = obj.Controls;
            if size(obj.Corners, 1) >= 3
                C.areaOut.Text = sprintf('%.0f m²', polyarea(obj.Corners(:, 1), obj.Corners(:, 2)));
            else
                C.areaOut.Text = sprintf('%d corner(s)', size(obj.Corners, 1));
            end
            if ~isempty(obj.TakeoffXY), C.takeoffOut.Text = sprintf('E %.1f  N %.1f m', obj.TakeoffXY); end
        end

        function onGridChanged(obj)
            obj.updateGridReadout(); obj.invalidatePlan();
            if size(obj.Corners, 1) >= 3, obj.previewRoute(true); end
        end

        function updateGridReadout(obj)
            C = obj.Controls; alt = C.alt.Value;
            width = 2 * alt * tand(obj.Hfov / 2);
            sp = max(1, round(width * (1 - C.overlap.Value / 100), 1));
            C.spacingOut.Text = sprintf('%.1f m', sp); C.spacingOut.UserData = sp;
            C.gsdOut.Text = sprintf('RGB footprint %.1f m wide · ground sample distance %.1f cm/px · %d %% side overlap', ...
                width, 100 * width / obj.ImgW, round(C.overlap.Value));
        end

        % ================================================================== world drawing
        function drawWorld(obj)
            w = obj.World; ax = obj.Axes3D;
            dry = 0.55 * w.vertex_rgb + 0.45 * [0.80 0.69 0.50];             % semi-arid plain look (display only)
            obj.Terrain = patch(ax, 'Vertices', w.V, 'Faces', w.F, 'FaceVertexCData', dry, 'FaceColor', 'interp', ...
                'EdgeColor', 'none', 'FaceLighting', 'gouraud', 'BackFaceLighting', 'unlit', 'DisplayName', 'VIRTUAL terrain', ...
                'ButtonDownFcn', @(~, ev) obj.onTerrainClick(ev));
            material(obj.Terrain, [0.62 0.62 0.06 6 1]);
            hold(ax, 'on');
            O = w.objects; [sx, sy, sz] = sphere(12);
            for k = 1:height(O)
                r = O.radius_m(k); h = max(O.height_m(k), 0.15);
                if O.kind(k) == "bush", zz = O.z_base_m(k) + h * (sz + 1) / 2; else, zz = O.z_base_m(k) + h * (sz + 0.6) / 1.6; end
                surf(ax, O.x_east_m(k) + r * sx, O.y_north_m(k) + r * sy, zz, 'FaceColor', O.rgb(k, :), 'EdgeColor', 'none', ...
                    'FaceLighting', 'gouraud', 'PickableParts', 'none', 'HitTest', 'off');
            end
            for k = 1:numel(w.landmarks)
                L = w.landmarks(k);
                plot3(ax, [L.xy(1) L.xy(1)], [L.xy(2) L.xy(2)], [L.z L.z + 2.2], '-', 'Color', L.color, 'LineWidth', 4, 'PickableParts', 'none');
            end
            axis(ax, 'equal'); axis(ax, obj.worldLimits()); axis(ax, 'off'); grid(ax, 'off');
            light(ax, 'Position', [-1 -0.8 1.6], 'Style', 'infinite', 'Color', [1 0.97 0.9]);    % sun
            light(ax, 'Position', [1 0.9 0.8], 'Style', 'infinite', 'Color', 0.35 * [0.8 0.9 1]);  % sky fill
            text(ax, 0.985, 0.04, 0, sprintf('%s · drone drawn %d× size', obj.ScenarioName, obj.DroneScale), 'Units', 'normalized', ...
                'Color', [0.8 0.85 0.9], 'FontSize', 10, 'HorizontalAlignment', 'right', 'PickableParts', 'none');
            obj.drawCompass();
            obj.drawScenery();
            obj.initMosaic();
            [obj.Drone, obj.Rotors] = obj.makeDrone(ax);
            th = linspace(0, 2 * pi, 36);
            obj.Shadow = patch(ax, 0.55 * cos(th), 0.45 * sin(th), 0 * th, [0 0 0], 'FaceAlpha', 0.35, 'EdgeColor', 'none', 'PickableParts', 'none');
            obj.placeDrone(double(obj.Survey.home_enu_m(:)'), eye(3));
            obj.ImRGB = image(obj.AxRGB, zeros(240, 320, 3, 'uint8'));
            obj.ImThermal = imagesc(obj.AxThermal, nan(120, 160), 'AlphaData', 1); colormap(obj.AxThermal, hot(256)); colorbar(obj.AxThermal, 'Color', 'w');
            obj.ImLidar = imagesc(obj.AxLidar, nan(23, 180)); colormap(obj.AxLidar, turbo(256)); colorbar(obj.AxLidar, 'Color', 'w');
            axis(obj.AxRGB, 'image'); axis(obj.AxThermal, 'image'); axis(obj.AxLidar, 'normal'); axis(obj.AxLidar, 'tight');
            obj.setCamera("Orbit");
        end

        function drawCompass(obj)
            ax = obj.Axes3D; w = obj.World; x0 = w.x(end) - 12; y0 = w.y(end) - 14; z0 = max(w.Z(:)) + 1;
            plot3(ax, [x0 x0], [y0 - 5 y0 + 5], [z0 z0], '-', 'Color', [1 1 1], 'LineWidth', 3, 'PickableParts', 'none');
            patch(ax, x0 + [-1.6 0 1.6], y0 + [4 7.5 4], z0 + [0 0 0], [0.95 0.3 0.25], 'EdgeColor', 'none', 'PickableParts', 'none');
            text(ax, x0, y0 + 10, z0, 'N', 'Color', 'w', 'FontWeight', 'bold', 'FontSize', 13, 'HorizontalAlignment', 'center', 'PickableParts', 'none');
            xs = w.x(1) + 8; ys = w.y(1) + 8;                  % 20 m scale bar
            plot3(ax, [xs xs + 20], [ys ys], [z0 z0], '-', 'Color', 'w', 'LineWidth', 4, 'PickableParts', 'none');
            text(ax, xs + 10, ys + 4, z0, '20 m', 'Color', 'w', 'FontWeight', 'bold', 'HorizontalAlignment', 'center', 'PickableParts', 'none');
        end

        function drawScenery(obj)
            %DRAWSCENERY Display-only props of the fictitious western-border plain: khejri-like trees and scrub around
            %   the edge of the world (outside the survey area and the camera's coverage), a ground control station
            %   and an Army-style vehicle beside the launch point. Merged into a few patches for speed; seeded, so
            %   identical every run. They are NOT part of the simulated sensor world (stated in the help and evidence).
            h = obj.Scene(isgraphics(obj.Scene)); if ~isempty(h), delete(h); end
            ax = obj.Axes3D; w = obj.World; rs = RandStream('mt19937ar', 'Seed', 7);
            P = double(obj.Survey.polygon_enu_m); lo = min(P, [], 1) - 22; hi = max(P, [], 1) + 22;
            home = double(obj.Survey.home_enu_m(:)');
            pts = zeros(0, 2);
            while size(pts, 1) < 34                                          % trees in a ring outside the coverage
                c = [w.x(1) + 4 + (w.x(end) - w.x(1) - 8) * rand(rs), w.y(1) + 4 + (w.y(end) - w.y(1) - 8) * rand(rs)];
                if all(c > lo & c < hi) || norm(c - home) < 14, continue; end
                pts(end+1, :) = c; %#ok<AGROW>
            end
            [Vt, Ft, Ct] = obj.treeMesh(pts, rs);
            obj.Scene(end+1) = patch(ax, 'Vertices', Vt, 'Faces', Ft, 'FaceVertexCData', Ct, 'FaceColor', 'flat', 'EdgeColor', 'none', ...
                'FaceLighting', 'gouraud', 'PickableParts', 'none', 'HitTest', 'off', 'DisplayName', 'Scenery (display only)');
            obj.Scene = [obj.Scene obj.gcsAndVehicle(home + [-8 -5])];
        end

        function [V, F, C] = treeMesh(obj, pts, rs)
            %TREEMESH Khejri-like trees: thin trunk and a wide, flat, irregular canopy; plus low scrub domes.
            V = zeros(0, 3); F = zeros(0, 4); C = zeros(0, 3);
            [cx, cy, cz] = cylinder(1, 8); [sx, sy, sz] = sphere(10);
            for k = 1:size(pts, 1)
                p = pts(k, :); z0 = obj.zAt(p(1), p(2));
                if mod(k, 3) == 0                                            % scrub dome
                    r = 0.8 + 0.7 * rand(rs);
                    [V, F, C] = addSurf(V, F, C, p(1) + r * sx, p(2) + r * sy, z0 + 0.55 * r * (sz + 1) / 2 * 1.6, [0.42 0.46 0.26]);
                    continue
                end
                hgt = 3 + 2.5 * rand(rs); r = 2.2 + 1.6 * rand(rs);
                [V, F, C] = addSurf(V, F, C, p(1) + 0.18 * cx, p(2) + 0.18 * cy, z0 + hgt * 0.75 * cz, [0.36 0.27 0.18]);
                [V, F, C] = addSurf(V, F, C, p(1) + r * sx .* (1 + 0.12 * cos(3 * atan2(sy, sx))), p(2) + 0.9 * r * sy, ...
                    z0 + hgt * 0.75 + 0.9 * sz, [0.38 0.47 0.25] .* (0.85 + 0.3 * rand(rs)));
            end
            function [V, F, C] = addSurf(V, F, C, X, Y, Z, col)
                [m, n] = size(X); idx = reshape(1:m * n, m, n);
                f = [reshape(idx(1:end-1, 1:end-1), [], 1) reshape(idx(2:end, 1:end-1), [], 1) reshape(idx(2:end, 2:end), [], 1) reshape(idx(1:end-1, 2:end), [], 1)];
                F = [F; f + size(V, 1)]; V = [V; X(:) Y(:) Z(:)]; C = [C; repmat(col, size(f, 1), 1)];
            end
        end

        function h = gcsAndVehicle(obj, base)
            %GCSANDVEHICLE Olive ground control station tent with a table, and a vehicle (the MATLAB-shipped
            %   groundvehicle.stl loaded at runtime from matlabroot, never copied into the repo; a box if it is absent).
            ax = obj.Axes3D; z = obj.zAt(base(1), base(2)); olive = [0.33 0.38 0.22];
            tent = [base + [-2 -1.5]; base + [2 -1.5]; base + [2 1.5]; base + [-2 1.5]];
            V = [tent z * ones(4, 1); tent z + 1.4 * ones(4, 1); base z + 2.6; base z + 2.6] ;
            V(5:8, 1:2) = tent + 0.0;                                        % walls up to 1.4 m, ridge at 2.6 m
            F = [1 2 6 5; 2 3 7 6; 3 4 8 7; 5 6 9 9; 6 7 9 9; 7 8 9 9; 8 5 9 9];
            h = patch(ax, 'Vertices', V, 'Faces', F, 'FaceColor', olive, 'EdgeColor', [0.2 0.24 0.12], 'FaceLighting', 'gouraud', 'PickableParts', 'none');
            h(2) = text(ax, base(1), base(2), z + 3.6, 'GCS', 'Color', 'w', 'FontWeight', 'bold', 'FontSize', 9, 'HorizontalAlignment', 'center', ...
                'BackgroundColor', [0.2 0.24 0.12], 'PickableParts', 'none');
            vb = base + [-7 3]; zv = obj.zAt(vb(1), vb(2)); f = fullfile(matlabroot, 'toolbox', 'shared', 'robotics', 'robotdata', 'meshes', 'groundvehicle.stl');
            try
                TR = stlread(f); P = TR.Points; P = P - mean(P, 1); P(:, 3) = P(:, 3) - min(P(:, 3));
                sc = 4.6 / max(range3(P(:, 1:2))); P = P * sc;
                h(3) = patch(ax, 'Faces', TR.ConnectivityList, 'Vertices', P + [vb zv], 'FaceColor', [0.30 0.35 0.20], 'EdgeColor', 'none', ...
                    'FaceLighting', 'gouraud', 'PickableParts', 'none', 'DisplayName', 'Vehicle (display only)');
            catch
                [X, Y, Z] = ndgrid([-2.3 2.3], [-1 1], [0 1.8]);
                h(3) = patch(ax, 'Vertices', [X(:) + vb(1) Y(:) + vb(2) Z(:) + zv], 'Faces', [1 3 4 2; 5 6 8 7; 1 2 6 5; 3 7 8 4; 1 5 7 3; 2 4 8 6], ...
                    'FaceColor', [0.30 0.35 0.20], 'EdgeColor', 'none', 'PickableParts', 'none');
            end
            function r = range3(A), r = max(A, [], 1) - min(A, [], 1); end
        end

        function drawFence(obj)
            %DRAWFENCE Perimeter fence 4 m outside the survey area with red warning signs every ~25 m. It marks the
            %   area being surveyed; it is not a statement that the area is hazardous or safe.
            h = obj.Fence(isgraphics(obj.Fence)); if ~isempty(h), delete(h); end
            obj.Fence = gobjects(0);
            P = obj.Corners; if size(P, 1) < 3 || isempty(obj.Axes3D), return; end
            c = mean(P, 1); d = P - c; P = c + d .* (1 + 4 ./ max(vecnorm(d, 2, 2), 1));   % 4 m outside the corners
            Q = obj.densify(P, true); L = [0; cumsum(hypot(diff(Q(:, 1)), diff(Q(:, 2))))];
            sel = [1; find(diff(floor(L / 4)) > 0) + 1];                         % a post every 4 m
            X = Q(sel, 1); Y = Q(sel, 2); Z = obj.zAt(X, Y); ax = obj.Axes3D; n = numel(X);
            post = [X X nan(n, 1)]'; posty = [Y Y nan(n, 1)]'; postz = [Z Z + 1.3 nan(n, 1)]';
            obj.Fence(1) = plot3(ax, post(:), posty(:), postz(:), '-', 'Color', [0.35 0.30 0.24], 'LineWidth', 2.2, 'PickableParts', 'none', ...
                'DisplayName', 'Survey area fence (display only)');
            zq = obj.zAt(Q(:, 1), Q(:, 2));
            obj.Fence(2) = plot3(ax, [Q(:, 1); NaN; Q(:, 1)], [Q(:, 2); NaN; Q(:, 2)], [zq + 0.6; NaN; zq + 1.15], '-', 'Color', [0.55 0.55 0.55], ...
                'LineWidth', 0.8, 'PickableParts', 'none');
            ss = [1; find(diff(floor(L / 25)) > 0) + 1];
            tri = [-0.45 0; 0.45 0; 0 0.8];
            for k = ss(:)'
                p = Q(k, :); z = obj.zAt(p(1), p(2)) + 1.4; t = Q(min(k + 1, end), :) - Q(max(k - 1, 1), :); t = t / max(norm(t), eps);
                obj.Fence(end+1) = patch(ax, p(1) + tri(:, 1) * t(1), p(2) + tri(:, 1) * t(2), z + tri(:, 2), [0.85 0.08 0.06], ...
                    'EdgeColor', 'w', 'LineWidth', 1, 'PickableParts', 'none');
            end
            if ~isempty(ss)
                p = Q(ss(1), :); obj.Fence(end+1) = text(ax, p(1), p(2), obj.zAt(p(1), p(2)) + 2.8, 'SURVEY AREA — SUSPECTED HAZARD (SIMULATION)', ...
                    'Color', 'w', 'FontSize', 8, 'FontWeight', 'bold', 'BackgroundColor', [0.70 0.06 0.05], 'HorizontalAlignment', 'center', 'PickableParts', 'none');
            end
        end

        function L = worldLimits(obj)
            w = obj.World; L = [w.x(1) w.x(end) w.y(1) w.y(end) min(w.Z(:)) - 1 max(w.Z(:)) + 30];
        end

        function z = zAt(obj, x, y)
            w = obj.World; z = interp2(w.x, w.y, w.Z, x, y, 'linear', NaN);
            z(isnan(z)) = min(w.Z(:));
        end

        function [T, rot] = makeDrone(obj, ax)
            %MAKEDRONE Quadcopter in body FLU (x forward): body, canopy, gimbal, arms, motors, two-blade rotors, legs.
            T = hgtransform(ax, 'PickableParts', 'none');
            dark = [0.16 0.17 0.19]; arm = [0.28 0.29 0.31];
            obj.box(T, [0 0 0], [0.32 0.20 0.09], dark);
            obj.box(T, [0.04 0 0.06], [0.18 0.13 0.04], [0.92 0.45 0.12]);
            obj.box(T, [0.07 0 -0.075], [0.07 0.07 0.06], [0.05 0.05 0.05]);
            obj.box(T, [0.11 0 -0.075], [0.01 0.04 0.04], [0.2 0.5 0.9]);       % lens
            rot = gobjects(1, 4); k = 0;
            for a = [45 135 225 315]
                k = k + 1; c = [cosd(a) sind(a)] * 0.21;
                obj.box(T, [c / 2 0.01], [0.28 0.035 0.03], arm, a);
                [x, y, z] = cylinder(0.028, 14); surf(x + c(1), y + c(2), 0.01 + z * 0.06, 'Parent', T, 'FaceColor', [0.08 0.08 0.08], 'EdgeColor', 'none');
                R = hgtransform(T); rot(k) = R;
                col = ifelse(a < 180, [0.95 0.30 0.22], [0.82 0.84 0.88]);   % front rotors red
                for b = [0 180]
                    obj.box(R, [0 0 0], [0.25 0.026 0.006], col, b);         % two-blade propeller
                end
                th = linspace(0, 2 * pi, 30);
                patch(R, 0.13 * cos(th), 0.13 * sin(th), 0 * th, col, 'FaceAlpha', 0.18, 'EdgeColor', 'none');   % motion blur disc
                R.Matrix = makehgtform('translate', [c 0.075]);
                R.UserData = [c 0.075 ifelse(mod(k, 2), 1, -1)];
            end
            for leg = [-1 1]
                plot3(T, [-0.09 0.11], leg * [0.09 0.09], [-0.13 -0.13], '-', 'Color', dark, 'LineWidth', 2.5);
                plot3(T, [0.01 0.01], leg * [0.06 0.09], [-0.04 -0.13], '-', 'Color', dark, 'LineWidth', 2);
            end
        end

        function box(~, parent, c, sz, col, yawDeg)
            if nargin < 6, yawDeg = 0; end
            [X, Y, Z] = ndgrid([-0.5 0.5] * sz(1), [-0.5 0.5] * sz(2), [-0.5 0.5] * sz(3));
            V = [X(:) Y(:) Z(:)] * [cosd(yawDeg) sind(yawDeg) 0; -sind(yawDeg) cosd(yawDeg) 0; 0 0 1] + c;
            F = [1 3 4 2; 5 6 8 7; 1 2 6 5; 3 7 8 4; 1 5 7 3; 2 4 8 6];
            patch(parent, 'Vertices', V, 'Faces', F, 'FaceColor', col, 'EdgeColor', 'none', 'FaceLighting', 'gouraud');
        end

        function placeDrone(obj, p, R)
            if numel(p) == 2, p = [p obj.zAt(p(1), p(2)) + 0.14 * obj.DroneScale]; end
            M = eye(4); M(1:3, 1:3) = R * obj.DroneScale; M(1:3, 4) = p(:);
            obj.Drone.Matrix = M;
            zg = obj.zAt(p(1), p(2)); agl = max(p(3) - zg, 0);
            s = obj.DroneScale * (1 + 0.02 * agl); th = linspace(0, 2 * pi, 36);
            set(obj.Shadow, 'XData', p(1) + 0.32 * s * cos(th), 'YData', p(2) + 0.26 * s * sin(th), 'ZData', zg + 0.1 + 0 * th, ...
                'FaceAlpha', max(0.08, 0.40 - 0.012 * agl));
        end

        function spinRotors(obj, airborne)
            if ~airborne, return; end
            obj.RotorAngle = mod(obj.RotorAngle + 47, 360);
            for k = 1:numel(obj.Rotors)
                u = obj.Rotors(k).UserData;
                obj.Rotors(k).Matrix = makehgtform('translate', u(1:3), 'zrotate', deg2rad(u(4) * obj.RotorAngle + 30 * k));
            end
        end

        % ================================================================== mosaic (field drape)
        function initMosaic(obj)
            %INITMOSAIC Mosaic grid (0.5 m) over the survey area's bounding box (+3 m), or the whole world before one exists.
            w = obj.World; c = 0.5; P = obj.Corners;
            if size(P, 1) >= 3
                lo = max([w.x(1) w.y(1)], min(P, [], 1) - 3); hi = min([w.x(end) w.y(end)], max(P, [], 1) + 3);
            else
                lo = [w.x(1) w.y(1)]; hi = [w.x(end) w.y(end)];
            end
            x = (lo(1) + c / 2):c:hi(1); y = (lo(2) + c / 2):c:hi(2);
            if ~isempty(obj.Mosaic) && isgraphics(obj.Mosaic), delete(obj.Mosaic); end
            [X, Y] = meshgrid(x, y); Z = obj.zAt(X, Y) + 0.06;
            obj.G = struct('x', x, 'y', y, 'X', X, 'Y', Y, 'Z', Z, 'in', false(size(X)), 'rgb', zeros([size(X) 3]), ...
                'th', nan(size(X)), 'best', inf(size(X)), 'seen', false(size(X)), 'thRange', [NaN NaN]);
            obj.Mosaic = surf(obj.Axes3D, X, Y, Z, zeros([size(X) 3]), 'EdgeColor', 'none', 'FaceColor', 'interp', ...
                'FaceAlpha', 'interp', 'AlphaDataMapping', 'none', 'AlphaData', zeros(size(X)), 'FaceLighting', 'none', ...
                'DisplayName', 'Live orthomosaic (simulated RGB/thermal frames)', 'PickableParts', 'none', 'HitTest', 'off');
        end

        function updateAreaMask(obj)
            P = obj.Corners;
            if obj.Phase ~= "FLYING" && obj.Phase ~= "DONE" && size(P, 1) >= 3, obj.initMosaic(); end
            if size(P, 1) >= 3, obj.G.in = inpolygon(obj.G.X, obj.G.Y, P(:, 1), P(:, 2)); else, obj.G.in = false(size(obj.G.X)); end
        end

        function paintMosaic(obj)
            if isempty(obj.Mosaic) || ~isgraphics(obj.Mosaic), return; end
            G = obj.G; A = zeros(size(G.X));
            RGB = G.in .* reshape([1 0.62 0.15], 1, 1, 3); A(G.in) = 0.20;    % survey area tint before it is mapped
            if obj.MapLayer == "RGB mosaic"
                m = G.seen & G.in; m3 = repmat(m, 1, 1, 3); RGB(m3) = G.rgb(m3); A(m) = 1;
            elseif obj.MapLayer == "Thermal mosaic"
                m = G.seen & G.in & isfinite(G.th);
                if any(m(:))
                    r = G.thRange; if ~all(isfinite(r)) || r(2) <= r(1), r = [min(G.th(m)) max(G.th(m)) + 0.1]; end
                    cmap = hot(256); idx = min(256, max(1, round(1 + 255 * (G.th(m) - r(1)) / (r(2) - r(1)))));
                    for ch = 1:3, Cc = RGB(:, :, ch); Cc(m) = cmap(idx, ch); RGB(:, :, ch) = Cc; end
                    A(m) = 1;
                end
            end
            set(obj.Mosaic, 'CData', RGB, 'AlphaData', A);
        end

        % ================================================================== plan drawing and picking
        function beginTakeoff(obj)
            obj.requirePlanning(); obj.setPick("takeoff");
            obj.status("Click the terrain where the drone should take off (outside the survey area).");
        end

        function setPick(obj, mode)
            obj.PickMode = string(mode); ax = obj.Axes3D;
            if obj.PickMode == "", enableDefaultInteractivity(ax); else, disableDefaultInteractivity(ax); end
        end

        function onTerrainClick(obj, ev)
            if obj.PickMode == "" || ~(obj.Phase == "PLAN" || obj.Phase == "PLANNED"), return; end
            p = ev.IntersectionPoint;
            if obj.PickMode == "takeoff"
                obj.setTakeoff(p(1:2));
                obj.status(sprintf("Take-off set (E %.1f, N %.1f m). Step 3: check the grid, then START MISSION.", p(1), p(2)));
            elseif obj.PickMode == "corner"
                obj.addCorner(p(1:2));
            elseif obj.PickMode == "keepout"
                obj.KeepOuts{end}(end+1, :) = p(1:2); obj.drawKeepOuts();
            end
        end

        function drawPlanMarks(obj)
            ax = obj.Axes3D;
            h = [obj.Pad obj.FieldLine obj.CornerMarks]; h = h(isgraphics(h)); if ~isempty(h), delete(h); end
            obj.Pad = []; obj.FieldLine = []; obj.CornerMarks = [];
            if ~isempty(obj.TakeoffXY)
                t = obj.TakeoffXY; z = obj.zAt(t(1), t(2)); th = linspace(0, 2 * pi, 48);
                obj.Pad = [patch(ax, t(1) + 2.0 * cos(th), t(2) + 2.0 * sin(th), z + 0.08 + 0 * th, [0.98 0.81 0.25], 'FaceAlpha', 0.9, ...
                    'EdgeColor', 'k', 'LineWidth', 1.2, 'DisplayName', 'VIRTUAL take-off pad', 'PickableParts', 'none'), ...
                    text(ax, t(1), t(2), z + 0.15, 'H', 'FontWeight', 'bold', 'FontSize', 14, 'Color', 'k', 'HorizontalAlignment', 'center', 'PickableParts', 'none')];
                if obj.Phase ~= "FLYING", obj.placeDrone(t, eye(3)); end
            end
            P = obj.Corners;
            if ~isempty(P)
                obj.CornerMarks = plot3(ax, P(:, 1), P(:, 2), obj.zAt(P(:, 1), P(:, 2)) + 0.4, 'o', 'MarkerSize', 9, ...
                    'MarkerFaceColor', [1 0.62 0.15], 'MarkerEdgeColor', 'w', 'LineWidth', 1.2, 'PickableParts', 'none');
                if size(P, 1) >= 2
                    Q = obj.densify(P, size(P, 1) >= 3);
                    obj.FieldLine = plot3(ax, Q(:, 1), Q(:, 2), obj.zAt(Q(:, 1), Q(:, 2)) + 0.25, '-', 'Color', [1 0.62 0.15], ...
                        'LineWidth', 3, 'DisplayName', 'VIRTUAL survey area', 'PickableParts', 'none');
                end
            end
            obj.drawFence();
            obj.updateAreaMask(); obj.paintMosaic(); obj.updateSteps();
        end

        function Q = densify(~, P, closed)
            if closed, P = [P; P(1, :)]; end
            Q = zeros(0, 2);
            for k = 1:size(P, 1) - 1
                n = max(2, ceil(norm(P(k+1, :) - P(k, :)) / 0.5));
                t = linspace(0, 1, n)'; Q = [Q; P(k, :) + t .* (P(k+1, :) - P(k, :))]; %#ok<AGROW>
            end
        end

        function [s, rep, pub] = trySurvey(obj)
            C = obj.Controls;
            s = obj.Survey; s.boundary_kind = "POLYGON"; s.polygon_enu_m = obj.Corners; s.home_enu_m = obj.TakeoffXY;
            s.alt_agl_m = C.alt.Value; s.line_spacing_m = C.spacingOut.UserData; s.heading_deg = mod(C.heading.Value, 360); s.speed_mps = C.speed.Value;
            [s, rep] = mgv21.scenario.validateSurvey(s, obj.Preset, obj.World);
            pub = mgv21.scenario.buildPublicMission(obj.Preset, s);
            wv = C.wind.Value;                                               % V22-T15: mean wind from the west (simulated)
            pub.mission.wind.enabled = wv > 0; pub.mission.wind.mean_enu_mps = [wv 0 0]; pub.mission.wind.gust_sigma_mps = 0.15 * wv;
            zones = obj.KeepOuts(cellfun(@(z) size(z, 1) >= 3, obj.KeepOuts));
            if ~isempty(zones)
                route = mgv2.mission.buildRoute(pub.mission, mgv2.mission.planSurvey(pub.mission));
                K = mgv22.defence.keepOut(route.xy, zones);
                if K.any_conflict
                    error('mgv22:KeepOutConflict', 'The route enters keep-out zone %d near E %.0f, N %.0f m. Move the area or the zone.', ...
                        K.first_zone, K.first_point(1), K.first_point(2));
                end
            end
            obj.Brief = obj.makeBrief(pub, rep);
            if ~obj.Brief.endurance.rtl_ok
                error('mgv22:EnduranceShort', 'Not enough simulated battery for the route plus return-to-launch reserve (%s).', obj.airframe().name);
            end
        end

        function a = airframe(obj)
            a = obj.Airframes(strcmp(string(obj.Controls.airframe.Value), [obj.Airframes.name]));
        end

        function B = makeBrief(obj, pub, rep)
            a = obj.airframe(); C = obj.Controls;
            B = mgv22.defence.missionBrief(pub, rep, AnchorLla=obj.VirtualOrigin, GsdCm=100 * 2 * C.alt.Value * tand(obj.Hfov / 2) / obj.ImgW, WindMps=C.wind.Value, ...
                BatteryWh=a.BatteryWh, CruisePowerW=a.CruisePowerW, HoverPowerW=a.HoverPowerW);
        end

        function showBrief(obj)
            %SHOWBRIEF Mission brief card (V22-T15): task, area, VIRTUAL grid references, stand-off, wind, endurance.
            if obj.Phase == "PLAN" || isempty(obj.Brief)
                try [~, rep, pub] = obj.trySurvey(); obj.Brief = obj.makeBrief(pub, rep); catch err, obj.status("Mission brief needs a valid plan: " + string(err.message), true); return; end
            end
            B = obj.Brief;
            if ~isempty(obj.BriefFig) && isvalid(obj.BriefFig), delete(obj.BriefFig); end
            f = uifigure('Name', 'MineGuard — Mission brief (SIMULATION)', 'Position', [120 120 640 460], 'Color', obj.Panel, 'Visible', obj.Figure.Visible);
            theme(f, "dark"); obj.BriefFig = f;
            g = uigridlayout(f, [3 1], 'RowHeight', {40, '1x', 30}, 'BackgroundColor', obj.Panel);
            uilabel(g, 'Text', upper(string(B.title)), 'FontSize', 16, 'FontWeight', 'bold', 'FontColor', obj.Accent);
            uitextarea(g, 'Value', cellstr(B.lines), 'Editable', 'off', 'FontName', 'Menlo', 'FontSize', 13, 'FontColor', obj.Fg, 'BackgroundColor', [0.05 0.06 0.08]);
            uilabel(g, 'Text', 'SIMULATION — VIRTUAL coordinates (fictitious origin) — concept demonstrator, TRL 3–4', 'FontColor', [1 0.6 0.5], 'FontWeight', 'bold');
        end

        function toggleKeepOut(obj)
            obj.requirePlanning();
            if obj.PickMode == "keepout"                                    % finish the zone being drawn
                obj.setPick(""); obj.Controls.keepout.Text = 'Add keep-out zone';
                if size(obj.KeepOuts{end}, 1) < 3, obj.KeepOuts(end) = []; obj.status("A keep-out zone needs at least 3 corners.", true); end
                obj.drawKeepOuts(); obj.invalidatePlan(); if size(obj.Corners, 1) >= 3, obj.previewRoute(false); end
            else
                obj.KeepOuts{end+1} = zeros(0, 2); obj.setPick("keepout"); obj.setCamera("Top-down");
                obj.Controls.keepout.Text = 'Finish keep-out zone';
                obj.status("Click the corners of a keep-out (no-fly) zone, then press Finish keep-out zone.");
            end
        end

        function clearKeepOuts(obj)
            obj.requirePlanning(); obj.KeepOuts = {}; obj.drawKeepOuts(); obj.invalidatePlan();
            if size(obj.Corners, 1) >= 3, obj.previewRoute(true); end
        end

        function drawKeepOuts(obj)
            h = obj.KeepOutH(isgraphics(obj.KeepOutH)); if ~isempty(h), delete(h); end
            obj.KeepOutH = gobjects(0); ax = obj.Axes3D;
            for k = 1:numel(obj.KeepOuts)
                Z = obj.KeepOuts{k}; if isempty(Z), continue; end
                if size(Z, 1) >= 3
                    Q = obj.densify(Z, true);
                    obj.KeepOutH(end+1) = patch(ax, Q(:, 1), Q(:, 2), obj.zAt(Q(:, 1), Q(:, 2)) + 0.3, [0.9 0.1 0.1], 'FaceAlpha', 0.28, ...
                        'EdgeColor', [1 0.2 0.2], 'LineWidth', 2, 'PickableParts', 'none', 'DisplayName', 'Keep-out zone (no-fly, VIRTUAL)');
                    c = mean(Z, 1);
                    obj.KeepOutH(end+1) = text(ax, c(1), c(2), obj.zAt(c(1), c(2)) + 2, "NO-FLY " + k, 'Color', 'w', 'FontWeight', 'bold', ...
                        'BackgroundColor', [0.7 0.05 0.05], 'HorizontalAlignment', 'center', 'PickableParts', 'none');
                else
                    obj.KeepOutH(end+1) = plot3(ax, Z(:, 1), Z(:, 2), obj.zAt(Z(:, 1), Z(:, 2)) + 0.4, 'o-', 'Color', [1 0.2 0.2], ...
                        'MarkerFaceColor', [1 0.2 0.2], 'PickableParts', 'none');
                end
            end
        end

        function ok = previewRoute(obj, quiet)
            %PREVIEWROUTE Live zig-zag preview while planning; never changes the phase to PLANNED.
            ok = false;
            try
                [~, rep, pub] = obj.trySurvey();
            catch err
                obj.clearPreview();
                obj.Controls.routeOut.Text = char("Route not valid yet: " + extractBefore(string(err.message) + " ", min(140, strlength(string(err.message)) + 1)));
                if ~quiet, obj.status("Route not valid yet: " + string(err.message), true); end
                return
            end
            obj.drawRoute(pub, true); ok = true;
            obj.updateRouteOut(rep);
            if ~quiet, obj.status("Route preview ready. Step 2: place the take-off (or keep it), step 3: check the grid, then START MISSION."); end
        end

        function updateRouteOut(obj, rep)
            E = obj.Brief.endurance; req = ifelse(E.meets_requirement, "meets", "below");
            obj.Controls.routeOut.Text = sprintf('%d lines · %.0f m · %s flight · endurance %.0f min (%s %d-min need) · stand-off %.0f m', ...
                rep.n_lines, rep.survey_length_m, obj.mmss(rep.est_flight_s), E.endurance_min, req, E.requirement_min, obj.Brief.standoff_m);
        end

        function clearPreview(obj)
            h = [obj.RouteLine obj.RouteShadow]; h = h(isgraphics(h)); if ~isempty(h), delete(h); end
            obj.RouteLine = []; obj.RouteShadow = [];
            if isfield(obj.Controls, 'routeOut'), obj.Controls.routeOut.Text = ''; end
        end

        function drawRoute(obj, pub, preview)
            obj.clearPreview();
            ax = obj.Axes3D; m = pub.mission;
            route = mgv2.mission.buildRoute(m, mgv2.mission.planSurvey(m));
            Q = obj.densify(route.xy, false); zg = obj.zAt(Q(:, 1), Q(:, 2));
            alpha = ifelse(preview, 0.75, 1);
            obj.RouteLine = plot3(ax, Q(:, 1), Q(:, 2), zg + m.alt_agl_setpoint_m, '-', 'Color', [0.15 0.9 1 alpha], 'LineWidth', 2.2, ...
                'DisplayName', 'VIRTUAL zig-zag route', 'PickableParts', 'none');
            obj.RouteShadow = plot3(ax, Q(:, 1), Q(:, 2), zg + 0.3, ':', 'Color', [0.15 0.9 1 0.7], 'LineWidth', 1.2, 'PickableParts', 'none');
        end

        function invalidatePlan(obj)
            if obj.Phase == "PLANNED", obj.Phase = "PLAN"; end
        end

        function requirePlanning(obj)
            if ~(obj.Phase == "PLAN" || obj.Phase == "PLANNED")
                error('mgv22:NotPlanning', 'Planning is possible before take-off only (press New plan after a mission).');
            end
        end

        % ================================================================== flight drawing
        function resetFlightGraphics(obj)
            h = [obj.Frustum obj.FootRGB obj.FootThermal obj.Cloud obj.Scan]; h = h(isgraphics(h)); if ~isempty(h), delete(h); end
            obj.LidarBuf = zeros(0, 3); obj.LidarSeq = uint64(0); obj.RgbSeq = uint64(0); obj.ThSeq = uint64(0);
            obj.CloudPoints = 0; obj.MosaicFrames = 0; obj.Ticks = 0; obj.CoverageFraction = 0;
            G = obj.G; G.rgb(:) = 0; G.th(:) = NaN; G.best(:) = inf; G.seen(:) = false; G.thRange = [NaN NaN]; obj.G = G;
            obj.updateAreaMask(); obj.paintMosaic();
            ax = obj.Axes3D;
            obj.Cloud = scatter3(ax, NaN, NaN, NaN, 2, NaN, 'filled', 'MarkerFaceAlpha', 0.45, 'DisplayName', 'Simulated LiDAR point cloud', ...
                'PickableParts', 'none', 'Visible', char(ifelse(obj.Controls.lidar.Value, "on", "off")));
            obj.Scan = scatter3(ax, NaN, NaN, NaN, 5, [0.6 1 1], 'filled', 'MarkerFaceAlpha', 0.95, 'PickableParts', 'none');
            obj.Frustum = plot3(ax, NaN, NaN, NaN, '-', 'Color', [1 1 1 0.85], 'LineWidth', 1.1, 'PickableParts', 'none');
            obj.FootRGB = plot3(ax, NaN, NaN, NaN, '-', 'Color', [0.35 0.75 1], 'LineWidth', 2.2, 'DisplayName', 'Simulated RGB footprint', 'PickableParts', 'none');
            obj.FootThermal = plot3(ax, NaN, NaN, NaN, '-', 'Color', [1 0.4 0.3], 'LineWidth', 1.8, 'DisplayName', 'Simulated thermal footprint', 'PickableParts', 'none');
            colormap(ax, turbo(256)); ax.CLim = [min(obj.World.Z(:)) max(obj.World.Z(:)) + 2];
            obj.clearMarks();
        end

        function render(obj, final)
            t0 = tic;
            eng = obj.Eng; sys = obj.Sys; s = eng.snapshot(); p = double(s.position_enu_m(:)');
            R = mgv2.frames.quatToRotm(double(s.orientation_quat(:)'));
            obj.placeDrone(p, R); obj.spinRotors(s.altitude_agl_m > 0.3); obj.Ticks = double(eng.TickId);
            rgb = sys.latest("RGB_NADIR");
            if ~isempty(rgb) && rgb.valid
                obj.ImRGB.CData = rgb.image_rgb_uint8;
                fp = rgb.footprint_enu_m;
                if size(fp, 1) >= 3 && all(isfinite(fp), 'all')
                    Q = obj.densify(fp, true); set(obj.FootRGB, 'XData', Q(:, 1), 'YData', Q(:, 2), 'ZData', obj.zAt(Q(:, 1), Q(:, 2)) + 0.15);
                    H = rgb.corner_hits_enu_m;
                    if all(rgb.corner_valid)
                        X = [repmat(p(1), 4, 1) H(:, 1) nan(4, 1)]'; Y = [repmat(p(2), 4, 1) H(:, 2) nan(4, 1)]'; Z = [repmat(p(3), 4, 1) H(:, 3) nan(4, 1)]';
                        set(obj.Frustum, 'XData', X(:), 'YData', Y(:), 'ZData', Z(:));
                    end
                    if rgb.sample_seq ~= obj.RgbSeq && s.altitude_agl_m > 2
                        obj.RgbSeq = rgb.sample_seq; obj.projectFrame(rgb, "rgb"); obj.MosaicFrames = obj.MosaicFrames + 1;
                    end
                end
            end
            th = sys.latest("THERMAL_LWIR");
            if ~isempty(th) && th.valid
                K = th.temperature_K; K(~th.valid_pixel_mask) = NaN;
                obj.ImThermal.CData = K; clim(obj.AxThermal, [th.display_min_K th.display_max_K]);
                fp = th.footprint_enu_m;
                if size(fp, 1) >= 3 && all(isfinite(fp), 'all')
                    Q = obj.densify(fp, true); set(obj.FootThermal, 'XData', Q(:, 1), 'YData', Q(:, 2), 'ZData', obj.zAt(Q(:, 1), Q(:, 2)) + 0.17);
                    if th.sample_seq ~= obj.ThSeq && s.altitude_agl_m > 2, obj.ThSeq = th.sample_seq; obj.projectFrame(th, "thermal"); end
                end
            end
            G = obj.G; obj.CoverageFraction = nnz(G.seen & G.in) / max(nnz(G.in), 1);
            if final || mod(obj.Ticks, 2 * obj.RenderEvery) == 0, obj.paintMosaic(); end
            li = sys.latest("LIDAR_TERRAIN");
            if ~isempty(li) && li.valid && li.sample_seq ~= obj.LidarSeq
                obj.LidarSeq = li.sample_seq;
                Pts = li.points_enu_m(li.valid_ray_mask, :);
                set(obj.Scan, 'XData', Pts(:, 1), 'YData', Pts(:, 2), 'ZData', Pts(:, 3));
                obj.LidarBuf = [obj.LidarBuf; Pts(1:4:end, :)];
                if size(obj.LidarBuf, 1) > 60000, obj.LidarBuf = obj.LidarBuf(end-59999:end, :); end
                B = obj.LidarBuf; obj.CloudPoints = size(B, 1);
                if final || mod(double(li.sample_seq), 3) == 0, set(obj.Cloud, 'XData', B(:, 1), 'YData', B(:, 2), 'ZData', B(:, 3), 'CData', B(:, 3)); end
                rr = double(li.ranges_m); rr(~li.valid_ray_mask) = NaN; sh = li.organized_shape;
                if prod(sh) == numel(rr), obj.ImLidar.CData = reshape(rr, sh); clim(obj.AxLidar, [li.min_range_m max(li.min_range_m + 1, max(rr, [], 'omitnan'))]); end
            end
            if final || mod(obj.Ticks, 4 * obj.RenderEvery) == 0, obj.refreshEvents(); end
            est = 0; if ~isempty(obj.Report), est = obj.Report.est_flight_s; end
            prog = min(1, s.t_s / max(est + 20, 1)); if string(s.phase) == "COMPLETE", prog = 1; end
            nb = round(20 * prog); bar = string(repmat('█', 1, nb)) + string(repmat('░', 1, 20 - nb));
            a = obj.airframe(); batt = max(0, 100 - 100 * (a.CruisePowerW * s.t_s / 3600) / a.BatteryWh);   % SIMULATED battery model
            obj.Hud.Text = sprintf(' %-9s %s %3.0f%%  ETA %s   ALT %4.1f m AGL  SPD %4.1f m/s  HDG %3.0f°  BATT %3.0f%%\n MAPPED %3.0f%%   SUSPECTED %d   LiDAR %d pts   MOSAIC %d frames   WIND %.1f m/s', ...
                string(s.phase), bar, 100 * prog, obj.mmss(max(0, est + 20 - s.t_s)), s.altitude_agl_m, norm(s.velocity_enu_mps(1:2)), ...
                s.heading_deg, batt, 100 * obj.CoverageFraction, numel(obj.Events), obj.CloudPoints, obj.MosaicFrames, obj.Controls.wind.Value);
            nav = sys.latest("VIRTUAL_GNSS_INS");
            if ~isempty(nav)
                obj.TelemetryText.Text = sprintf(['PHASE   %s\nTIME    %s\nE/N/U   %.1f / %.1f / %.1f m\nAGL     %.1f m\nSPEED   %.1f m/s\n', ...
                    'HEADING %.0f deg\nGNSS    %s (VIRTUAL)\nLAT/LON %.6f / %.6f\nSIGMA   %.2f m\nMOSAIC  %d frames'], string(s.phase), obj.mmss(s.t_s), p, ...
                    s.altitude_agl_m, norm(s.velocity_enu_mps), s.heading_deg, string(nav.fix_type), nav.virtual_lat_deg, nav.virtual_lon_deg, ...
                    norm(nav.position_sigma_m), obj.MosaicFrames);
            end
            if obj.Camera ~= "Orbit", obj.followCamera(s); end
            obj.LastTimings.render_ms = 1000 * toc(t0);
            drawnow limitrate;
        end

        function applyCleanView(obj, on)
            %APPLYCLEANVIEW After landing: high-score pins (min score CleanMinScore) inside the survey area only, LiDAR
            %   cloud hidden so the orthomosaic is visible. A DISPLAY setting only; every control can be changed back and
            %   the result line always gives the full count. on = false restores the full view (New plan).
            C = obj.Controls;
            C.minScore.Value = ifelse(on, obj.CleanMinScore, 0);
            C.inField.Value = on;
            C.lidar.Value = ~on; obj.showCloud(~on);
            obj.redrawMarks();
        end

        function safeRender(obj, final)
            %SAFERENDER A drawing problem must never stop the simulated mission: report it and keep flying.
            try
                obj.render(final);
            catch err
                obj.LastTimings.render_error = string(err.message);
                obj.status("Display warning (mission continues): " + string(err.message), true);
            end
        end

        function refreshEvents(obj)
            E = obj.Det.events(); n = numel(E);
            ev = repmat(struct('event_id', "", 'x_est_m', 0, 'y_est_m', 0, 'model_score', 0), n, 1);
            for k = 1:n
                ev(k).event_id = string(E(k).event_id); ev(k).x_est_m = E(k).x_est_m; ev(k).y_est_m = E(k).y_est_m; ev(k).model_score = E(k).model_score;
            end
            mgv21.scenario.assertPublic(ev, "events");
            obj.EventDetails = E;
            same = numel(obj.Events) == n && (n == 0 || isequal([obj.Events.x_est_m], [ev.x_est_m]));
            obj.Events = ev;
            if same && ~isempty(obj.Marks), return; end
            obj.redrawMarks();
        end

        function redrawMarks(obj)
            %REDRAWMARKS Score-coloured pins for the suspected anomalies that pass the DISPLAY filter. The detector and
            %   the event list are unchanged; the HUD and results always give the full count.
            obj.clearMarks(); ev = obj.Events; obj.ShownMarks = 0;
            if isempty(ev), return; end
            C = obj.Controls;
            keep = [ev.model_score]' >= C.minScore.Value;
            if C.inField.Value && size(obj.Corners, 1) >= 3
                keep = keep & inpolygon([ev.x_est_m]', [ev.y_est_m]', obj.Corners(:, 1), obj.Corners(:, 2));
            end
            idx = find(keep); obj.ShownMarks = numel(idx);
            if ~isempty(idx)
                x = [ev(idx).x_est_m]'; y = [ev(idx).y_est_m]'; sc = min(max([ev(idx).model_score]', 0), 1);
                z = obj.zAt(x, y); top = z + 2.6;
                X = [x x nan(size(x))]'; Y = [y y nan(size(y))]'; Z = [z top nan(size(z))]';
                col = [ones(size(sc)) 0.85 * (1 - sc) 0.15 * (1 - sc)];          % yellow (low score) -> red (high)
                ax = obj.Axes3D;
                obj.Marks = [plot3(ax, X(:), Y(:), Z(:), '-', 'Color', [1 0.4 0.3 0.8], 'LineWidth', 1.4, 'PickableParts', 'none'), ...
                    scatter3(ax, x, y, top, 70, col, 'filled', 'MarkerEdgeColor', 'k', 'DisplayName', 'SUSPECTED anomaly (SIMULATION)', ...
                        'PickableParts', 'visible', 'ButtonDownFcn', @(~, e) obj.guard(@() obj.inspectNear(e.IntersectionPoint))), ...
                    scatter3(ax, x, y, z + 0.15, 30, col, 'LineWidth', 1.5, 'PickableParts', 'none')];
            end
            obj.drawSha(idx);
            if obj.Phase == "DONE", obj.updateResultText(obj.Controls.evaluation.Value); end
        end

        function inspectNear(obj, p)
            if isempty(obj.Events), return; end
            [~, k] = min(hypot([obj.Events.x_est_m] - p(1), [obj.Events.y_est_m] - p(2)));
            obj.inspectEvent(k);
        end

        function [rgb, th] = chipsAt(obj, x, y, half)
            %CHIPSAT RGB and thermal chips (2*half metres square) cut from the live orthomosaic around (x, y).
            G = obj.G; ix = find(abs(G.x - x) <= half); iy = find(abs(G.y - y) <= half);
            if isempty(ix) || isempty(iy), rgb = 0.15 * ones(16, 16, 3); th = nan(16); return; end
            rgb = G.rgb(iy, ix, :); m = ~G.seen(iy, ix); rgb(repmat(m, 1, 1, 3)) = 0.15;
            th = G.th(iy, ix);
        end

        function drawSha(obj, idx)
            %DRAWSHA Candidate SHA polygons (V22-T16) from the suspected anomalies currently shown (after landing).
            h = obj.ShaH(isgraphics(obj.ShaH)); if ~isempty(h), delete(h); end
            obj.ShaH = gobjects(0); obj.Sha = table();
            if obj.Phase ~= "DONE" || isempty(idx), return; end
            obj.Sha = mgv22.defence.candidateSHA(obj.Events(idx));
            ax = obj.Axes3D;
            for k = 1:height(obj.Sha)
                P = obj.Sha.polygon{k}; Q = obj.densify(P(1:end-1, :), true);
                obj.ShaH(end+1) = patch(ax, Q(:, 1), Q(:, 2), obj.zAt(Q(:, 1), Q(:, 2)) + 0.22, [1 0.45 0.05], 'FaceAlpha', 0.30, ...
                    'EdgeColor', [1 0.55 0.1], 'LineWidth', 2, 'PickableParts', 'none', 'DisplayName', 'Candidate SHA (SIMULATION)');
                c = obj.Sha.centroid_xy(k, :);
                obj.ShaH(end+1) = text(ax, c(1), c(2), obj.zAt(c(1), c(2)) + 4.2, obj.Sha.id(k), ...
                    'Color', 'w', 'FontSize', 8, 'FontWeight', 'bold', 'BackgroundColor', [0.75 0.32 0.02], 'HorizontalAlignment', 'center', 'PickableParts', 'none');
            end
        end

        function clearMarks(obj)
            h = obj.Marks(isgraphics(obj.Marks)); if ~isempty(h), delete(h); end
            obj.Marks = gobjects(0);
        end

        function followCamera(obj, s)
            ax = obj.Axes3D; p = double(s.position_enu_m(:)');
            if obj.Camera == "Follow"
                f = [cos(s.yaw_rad) sin(s.yaw_rad) 0];
                camup(ax, [0 0 1]); camtarget(ax, p - [0 0 3]); campos(ax, p - 20 * f + [0 0 9]); camva(ax, 55);
            elseif obj.Camera == "Top-down"
                camup(ax, [0 1 0]); camtarget(ax, [p(1:2) p(3) - 12]); campos(ax, [p(1) p(2) p(3) + 75]); camva(ax, 45);
            end
        end

        % ================================================================== results
        function finish(obj)
            obj.refreshEvents(); obj.paintMosaic();
            obj.Phase = "DONE"; obj.setFlyingControls(false);
            obj.placeDrone(double(obj.Eng.snapshot().position_enu_m(:)'), eye(3));
            obj.setCamera("Orbit");
            ev = obj.Events; truth = obj.Priv.truth;
            R = mgv21.evaluation.evaluateRun(ev, truth, obj.Eng.Phase);          % PRIVATE, shown only with Evaluation on
            T = truth.targets; nT = height(T);
            matched = false(nT, 1); matched(R.matched_target_index) = true;
            visible = T.surface_signature == "VISIBLE_DISTURBANCE";
            nV = nnz(visible); tp = nnz(matched & visible);
            if nV > 0, [lo, hi] = mgv22.evaluation.clopperPearson(tp, nV); else, lo = NaN; hi = NaN; end
            isTP = false(numel(ev), 1); isTP(R.matched_event_index) = true;
            inF = false(numel(ev), 1);
            if ~isempty(ev), inF = inpolygon([ev.x_est_m]', [ev.y_est_m]', obj.Corners(:, 1), obj.Corners(:, 2)); end
            area = polyarea(obj.Corners(:, 1), obj.Corners(:, 2));
            fa = mgv22.evaluation.falseAlarmRate(nnz(inF & ~isTP), area);
            sc = [ev.model_score]';
            if any(inF), curve = mgv22.evaluation.detectionCurve(sc(inF), isTP(inF), max(nV, 1), area); else, curve = []; end
            obj.Evaluation = struct('targets', table(double(T.x_east_m), double(T.y_north_m), string(T.surface_signature), matched, ...
                'VariableNames', ["x_east_m", "y_north_m", "surface_signature", "matched"]), 'tp_visible', tp, 'n_visible', nV, ...
                'ci', [lo hi], 'fa', fa, 'n_targets', nT, 'fp_in_field', nnz(inF & ~isTP), 'curve', curve, 'area_m2', area, ...
                'flight_s', obj.Eng.time());
            obj.Controls.evaluation.Enable = 'on'; obj.Controls.again.Enable = 'on';
            obj.applyCleanView(true);
            obj.Controls.report.Enable = 'on';
            obj.updateSteps(); obj.updateResultText(false);
            obj.Hud.Text = sprintf(' MISSION %s  ·  area mapped %.0f %%  ·  %d suspected anomalies  ·  LiDAR %d pts  ·  mosaic %d frames', ...
                string(obj.Eng.Phase), 100 * obj.CoverageFraction, numel(ev), obj.CloudPoints, obj.MosaicFrames);
            obj.status(sprintf("Mission %s: %.0f %% mapped, %d suspected anomalies (clean view shows the %d strongest inside the area; drag Min score to 0 to see all). Tick Evaluation to compare.", ...
                string(obj.Eng.Phase), 100 * obj.CoverageFraction, numel(ev), obj.ShownMarks));
        end

        function updateResultText(obj, withEval)
            if obj.Phase ~= "DONE", return; end
            w = mgv22.wording(); n = numel(obj.Events);
            txt = sprintf('RESULT  ·  area mapped %.0f %%  ·  %d suspected anomalies (%d shown by the display filter)  ·  %d candidate SHAs recommended for technical survey\n%s', ...
                100 * obj.CoverageFraction, n, obj.ShownMarks, height(obj.Sha), w.suspected);
            if n == 0, txt = txt + " " + w.no_detection; end
            if withEval && ~isempty(obj.Evaluation)
                E = obj.Evaluation;
                if E.n_visible > 0, ci = sprintf('%.0f–%.0f %%', 100 * E.ci(1), 100 * E.ci(2)); else, ci = 'n/a'; end
                f = E.fa;
                txt = txt + sprintf("\nEVALUATION (synthetic targets, simulation): %d of %d targets with a visible signature matched (95 %% interval %s) · %d false alarms in the area = %.1f per ha (95 %% interval %.1f–%.1f)", ...
                    E.tp_visible, E.n_visible, ci, E.fp_in_field, f.per_ha, f.lo_per_ha, f.hi_per_ha);
            end
            obj.ResultText.Text = char(txt);
        end

        function status(obj, msg, isError)
            if nargin < 3, isError = false; end
            if ~obj.isOpen(), return; end
            obj.StatusText.Text = char(msg);
            obj.StatusText.FontColor = ifelse(isError, [1 0.5 0.5], [1 0.85 0.45]);
        end

        function guard(obj, fcn)
            try
                fcn();
            catch err
                if obj.isOpen(), obj.status(string(err.message), true); end
            end
        end
    end

    methods (Hidden)                                % internal; public only so the regression test can call it
        function projectFrame(obj, smp, kind)
            %PROJECTFRAME Project one simulated camera frame onto the mosaic grid with the exact pinhole model.
            fp = smp.footprint_enu_m;
            if size(fp, 1) < 3 || any(~isfinite(fp), 'all'), return; end
            G = obj.G;
            ix = G.x >= min(fp(:, 1)) & G.x <= max(fp(:, 1)); iy = G.y >= min(fp(:, 2)) & G.y <= max(fp(:, 2));
            if ~any(ix) || ~any(iy), return; end
            Xs = G.X(iy, ix); Ys = G.Y(iy, ix); Zs = G.Z(iy, ix) - 0.06;
            inside = inpolygon(Xs, Ys, fp(:, 1), fp(:, 2));
            if ~any(inside(:)), return; end
            q = find(inside); Xs = Xs(:); Ys = Ys(:); Zs = Zs(:);                 % columns, also for one-row grids
            Pw = [Xs(q) Ys(q) Zs(q) ones(numel(q), 1)]';
            Pc = smp.T_world_sensor \ Pw; uvw = smp.K * Pc(1:3, :); u = uvw(1, :) ./ uvw(3, :); v = uvw(2, :) ./ uvw(3, :);
            if kind == "rgb", [H, W, ~] = size(smp.image_rgb_uint8); else, [H, W] = size(smp.temperature_K); end
            col = round(u); row = round(v); ok = col >= 1 & col <= W & row >= 1 & row <= H & uvw(3, :) > 0;
            d = hypot(u - W / 2, v - H / 2) / W;                                % prefer the most nadir view of each cell
            lin = find(inside); [r0, c0] = ind2sub(size(inside), lin(ok(:)));
            rows = find(iy); cols = find(ix); rows = rows(:); cols = cols(:);   % column vectors: a one-row or
            gi = sub2ind(size(G.X), rows(r0(:)), cols(c0(:)));                   % one-column footprint is fine too
            pix = sub2ind([H W], row(ok(:)).', col(ok(:)).'); dd = d(ok(:));
            gi = gi(:); pix = pix(:); dd = dd(:);
            if kind == "rgb"
                better = dd < G.best(gi);
                gi = gi(better); pix = pix(better); dd = dd(better);
                I = double(smp.image_rgb_uint8) / 255;
                for ch = 1:3, P = I(:, :, ch); Cc = G.rgb(:, :, ch); Cc(gi) = P(pix); G.rgb(:, :, ch) = Cc; end
                G.best(gi) = dd; G.seen(gi) = true;
            else
                Kt = smp.temperature_K; good = smp.valid_pixel_mask(pix);
                G.th(gi(good)) = Kt(pix(good));
                G.thRange = [smp.display_min_K smp.display_max_K];
            end
            obj.G = G;
        end

    end

    methods (Static, Access = private)
        function t = mmss(s)
            s = max(0, round(s)); t = sprintf('%d:%02d', floor(s / 60), mod(s, 60));
        end
    end
end

function v = ifelse(c, a, b)
if c, v = a; else, v = b; end
end
