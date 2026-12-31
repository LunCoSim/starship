model StageAero
  "Air on one stage near the tower: LunCoSim's slender body and control surfaces in the standard atmosphere, with this vehicle's numbers"
  // World axes: X east, Y up, Z south. Body axes: +Y to the nose.
  parameter Real diameter_m = 9 "Hull diameter (m)";
  parameter Real length_m = 72.3 "Hull length (m)";
  parameter Real axial_scale = 1 "Factor on the axial drag table";
  parameter Real crossflow_cd = 0.7 "Drag coefficient of the hull broadside to the wind";
  parameter Real surface_area_m2 = 0 "Extra area broadside to the wind: flaps (m2)";
  parameter Real pressure_centre_m = 5 "Centre of cross-flow pressure above the centre of mass (m)";
  parameter Real control_area_m2 = 60 "Effective lift area of the control surfaces (m2)";
  parameter Real control_arm_m = 38 "Control surfaces above the centre of mass (m)";
  parameter Real control_axial = 1 "1: surfaces work in axial flow (grid fins). 0: in cross flow (flaps)";
  parameter Real drive_s = 0.12 "Lag of the surfaces' drives; assumed (s)";
  parameter Real drive_rate = 2 "Fastest drive, in full travels a second; assumed: 20 degrees in half a second";
  parameter Real gust_mps = 1.5 "Restless part of the wind, root mean square: light turbulence (m/s)";
  input Real quat_w = 1;
  input Real quat_x = 0;
  input Real quat_y = 0;
  input Real quat_z = 0;
  input Real height_m = 1000 "Height of the centre of mass above sea level (m)";
  input Real velocity_x = 0;
  input Real velocity_y = 0;
  input Real velocity_z = 0;
  input Real rate_x = 0 "Body rate about world X (rad/s)";
  input Real rate_y = 0 "Body rate about world Y (rad/s)";
  input Real rate_z = 0 "Body rate about world Z (rad/s)";
  input Real wind_x = 0 "Wind toward the east, the same at every height (m/s)";
  input Real wind_z = 0 "Wind toward the south (m/s)";
  input Real pitch_x_cmd = 0 "Surface torque demand about world X, -1..1";
  input Real pitch_z_cmd = 0 "Surface torque demand about world Z, -1..1";
  input Real roll_cmd = 0 "Surface torque demand about the long axis, -1..1";
  output Real force_x_n "Air force, world X (N)";
  output Real force_y_n "Air force, world Y (N)";
  output Real force_z_n "Air force, world Z (N)";
  output Real torque_x_nm "Air torque, world X (N.m)";
  output Real torque_y_nm "Air torque, world Y (N.m)";
  output Real torque_z_nm "Air torque, world Z (N.m)";
  output Real airspeed_mps;
  output Real mach;
  output Real dynamic_pressure_pa;
  output Real density_kgm3;
  output Real drag_n "Size of the air force (N)";
  output Real surface_authority_nm "Largest torque the control surfaces give now (N.m)";
  output Real angle_of_attack_deg "Angle between the nose and the motion through the air (deg)";
  output Real surface_x "Where the surfaces stand now, of their full travel: about world X, -1..1";
  output Real surface_z "About world Z, -1..1";
  output Real surface_roll "About the long axis, -1..1";
  // The surfaces follow the guidance as fast as their drives can, and the wind is never quite steady.
  LunCo.Aerodynamics.Gusts air_gusts(strength_mps = gust_mps, airspeed = airspeed_mps);
  // The axial drag table is the library's: Super Heavy descending engines first, Herberhold et al. 2025, Fig. 6.
  LunCo.Aerodynamics.SlenderBodyDrag hull(diameter = diameter_m, length = length_m, side_area = diameter_m*length_m*0.92 + surface_area_m2,
    crossflow_drag = crossflow_cd, pressure_centre = pressure_centre_m, wind_exponent = 0,
    axial_drag_1 = 0.55*axial_scale, axial_drag_2 = 0.55*axial_scale, axial_drag_3 = 0.85*axial_scale, axial_drag_4 = 1.47*axial_scale, axial_drag_5 = 1.52*axial_scale,
    density = density_kgm3, sound_speed = sound, quat_w = quat_w, quat_x = quat_x, quat_y = quat_y, quat_z = quat_z,
    velocity_x = velocity_x, velocity_y = velocity_y, velocity_z = velocity_z, rate_x = rate_x, rate_y = rate_y, rate_z = rate_z,
    wind_x = wind_x + air_gusts.gust_x, wind_z = wind_z + air_gusts.gust_z);
  // Of the fins and flaps only the torque acts on the vehicle. Their sideways push is left out: the guidance does not
  // know it, and its numbers were found without it.
  LunCo.Aerodynamics.ControlSurfaces surfaces(area = control_area_m2, arm = control_arm_m,
    pressure = if control_axial > 0.5 then hull.dynamic_pressure_along else hull.dynamic_pressure_across,
    quat_w = quat_w, quat_x = quat_x, quat_y = quat_y, quat_z = quat_z, tilt_x_cmd = moved[1], tilt_z_cmd = moved[2], roll_cmd = moved[3]);
protected
  Real moved[3](each start = 0, each fixed = true);
  Real air[3] = LunCo.Atmosphere.standardAtmosphere1976(height_m) "Temperature, pressure, density";
  Real sound = LunCo.Atmosphere.speedOfSound1976(height_m) "Speed of sound (m/s)";
equation
  der(moved[1]) = drive_rate*tanh((max(-1, min(1, pitch_x_cmd)) - moved[1])/(drive_s*drive_rate));
  der(moved[2]) = drive_rate*tanh((max(-1, min(1, pitch_z_cmd)) - moved[2])/(drive_s*drive_rate));
  der(moved[3]) = drive_rate*tanh((max(-1, min(1, roll_cmd)) - moved[3])/(drive_s*drive_rate));
  surface_x = moved[1];
  surface_z = moved[2];
  surface_roll = moved[3];
  density_kgm3 = air[3];
  force_x_n = hull.force_x;
  force_y_n = hull.force_y;
  force_z_n = hull.force_z;
  torque_x_nm = hull.torque_x + surfaces.torque_x;
  torque_y_nm = hull.torque_y + surfaces.torque_y;
  torque_z_nm = hull.torque_z + surfaces.torque_z;
  airspeed_mps = hull.airspeed;
  mach = hull.mach;
  dynamic_pressure_pa = hull.dynamic_pressure;
  drag_n = sqrt(force_x_n^2 + force_y_n^2 + force_z_n^2);
  surface_authority_nm = surfaces.authority;
  angle_of_attack_deg = hull.angle_of_attack;
end StageAero;
