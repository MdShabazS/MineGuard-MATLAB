function app = mgv22MissionWorld3D(varargin)
%MGV22MISSIONWORLD3D Open the V22-T13 3D mission world (plan the route, take off, live simulated sensors). SIMULATION ONLY.
%   From the repository root:  mineguard_setup; addpath('v2/matlab','v2_1/matlab','v2_2/matlab'); app = mgv22MissionWorld3D();
%   app = mgv22MissionWorld3D(Preset="TRAINING_FIELD_A", Speed="1x"|"2x"|"Max", RenderEvery=4)
%   Also opened by "3D mission world" in the V2.1 Mission Setup BITM VIEWS section (mgv21MissionControl).
app = mgv22.world3d.MissionWorld3D(varargin{:});
end
