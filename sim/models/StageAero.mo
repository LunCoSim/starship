model StageAero
  "Aerodynamics of a slender stage at any angle of attack: axial drag from a Mach table, cross-flow drag, control surfaces and rate damping, in the ISA troposphere with wind"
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
  parameter Real rate_damping = 1 "Factor on the cross-flow damping of a turning hull";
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
  input Real wind_x = 0 "Wind toward the east (m/s)";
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
protected
  constant Real pi = 3.141592653589793;
  Real h, temperature, sound;
  Real ax, ay, az "Nose direction in the world";
  Real ux, uy, uz "Velocity through the air";
  Real ua "Along the nose";
  Real cx, cy, cz "Across the hull";
  Real uc;
  Real area, side, cd_axial, m;
  Real fc "Cross-flow force per m/s (N.s/m)";
  Real q_control;
  Real damp;
equation
  h = max(0, min(11000, height_m));
  temperature = 288.15 - 0.0065*h;
  density_kgm3 = 1.225*exp(4.25588*log(temperature/288.15));
  sound = sqrt(1.4*287.053*temperature);
  ax = 2*(quat_x*quat_y - quat_w*quat_z);
  ay = 1 - 2*(quat_x^2 + quat_z^2);
  az = 2*(quat_y*quat_z + quat_w*quat_x);
  ux = velocity_x - wind_x;
  uy = velocity_y;
  uz = velocity_z - wind_z;
  airspeed_mps = sqrt(ux^2 + uy^2 + uz^2 + 1e-6);
  mach = airspeed_mps/sound;
  dynamic_pressure_pa = 0.5*density_kgm3*airspeed_mps^2;
  ua = ux*ax + uy*ay + uz*az;
  cx = ux - ua*ax;
  cy = uy - ua*ay;
  cz = uz - ua*az;
  uc = sqrt(cx^2 + cy^2 + cz^2 + 1e-6);
  area = pi*diameter_m^2/4;
  side = diameter_m*length_m*0.92 + surface_area_m2;
  // Super Heavy descending engines first, zero lift: Herberhold et al. 2025,
  // Fig. 6, read by eye to about 0.05. Reference area: the hull's circle.
  m = min(2.0, mach);
  cd_axial = axial_scale*(if m < 0.5 then 0.55
    else if m < 0.8 then 0.55 + (m - 0.5)*1.0
    else if m < 1.25 then 0.85 + (m - 0.8)*1.38
    else 1.47 + (m - 1.25)*0.067);
  fc = 0.5*density_kgm3*crossflow_cd*side*uc;
  force_x_n = -0.5*density_kgm3*cd_axial*area*sqrt(ua^2 + 1e-6)*ua*ax - fc*cx;
  force_y_n = -0.5*density_kgm3*cd_axial*area*sqrt(ua^2 + 1e-6)*ua*ay - fc*cy;
  force_z_n = -0.5*density_kgm3*cd_axial*area*sqrt(ua^2 + 1e-6)*ua*az - fc*cz;
  q_control = 0.5*density_kgm3*(if control_axial > 0.5 then ua^2 else uc^2);
  surface_authority_nm = q_control*control_area_m2*control_arm_m;
  damp = rate_damping*0.5*density_kgm3*crossflow_cd*diameter_m*length_m^3/12*airspeed_mps/2;
  // Cross-flow pressure at pressure_centre along the nose: r x F, r = pc*a.
  torque_x_nm = pressure_centre_m*(ay*(-fc*cz) - az*(-fc*cy)) + surface_authority_nm*min(1, max(-1, pitch_x_cmd))
    + surface_authority_nm*0.15*min(1, max(-1, roll_cmd))*ax - damp*rate_x;
  torque_y_nm = pressure_centre_m*(az*(-fc*cx) - ax*(-fc*cz))
    + surface_authority_nm*0.15*min(1, max(-1, roll_cmd))*ay - damp*rate_y*0.05;
  torque_z_nm = pressure_centre_m*(ax*(-fc*cy) - ay*(-fc*cx)) + surface_authority_nm*min(1, max(-1, pitch_z_cmd))
    + surface_authority_nm*0.15*min(1, max(-1, roll_cmd))*az - damp*rate_z;
  drag_n = sqrt(force_x_n^2 + force_y_n^2 + force_z_n^2);
  angle_of_attack_deg = 57.29578*acos(max(-1, min(1, ua/airspeed_mps)));
end StageAero;
