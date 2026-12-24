model LaunchFlight "Liftoff to the booster's arrival over the pad: a point mass in three dimensions"
  // Position is in the pad's own turning axes, x east, y up, z south, from the Earth's centre.
  // The nose is steered, not balanced: in the vertical plane of a compass heading.
  parameter Real booster_dry_kg = 300000 "Booster without propellant (kg)";
  parameter Real booster_propellant_kg = 2845187.3766 "Booster propellant at liftoff (kg)";
  parameter Real ship_mass_kg = 1203388.1 "Ship with propellant and payload (kg)";
  parameter Real engine_vacuum_n = 2600600 "Thrust of one engine in vacuum: its sea-level thrust times 350/330, the two specific impulses (N)";
  parameter Real engine_sea_level_n = 2452000 "Thrust of one engine at sea level (N)";
  parameter Real isp_vacuum_s = 350 "Specific impulse in vacuum (s)";
  parameter Real first_throttle = 0.785758 "Throttle until the largest air load";
  parameter Real bucket_throttle = 0.661716 "Throttle after it, while the air thins";
  parameter Real ascent_throttle = 0.66604 "Throttle for the rest of the climb";
  parameter Real bucket_start_s = 58;
  parameter Real bucket_end_s = 76;
  parameter Real pitch_start_s = 10 "End of the vertical climb (s)";
  parameter Real pitch_rate_dps = 0.374438 "First turn downrange (deg/s)";
  parameter Real pitch_two_s = 70 "Start of the faster turn (s)";
  parameter Real pitch_two_dps = 0.88702 "Second turn downrange (deg/s)";
  parameter Real pitch_max_deg = 75.0 "Largest angle from vertical before staging (deg)";
  parameter Real heading_deg = 107.5 "Compass direction of the climb (deg)";
  parameter Real meco_s = 138 "Main engine cutoff (s)";
  parameter Real staging_s = 140 "Separation (s)";
  parameter Real boostback_s = 145 "Boostback start (s)";
  parameter Real boostback_engines = 33 "At its start";
  parameter Real boostback_inner_s = 165.4419 "From then on only the 13 inner engines burn (s)";
  parameter Real boostback_throttle = 0.439613;
  parameter Real boostback_angle_deg = -97.9847 "Thrust direction during boostback, from vertical (deg)";
  parameter Real range_bias_m = -4159.6279 "Predicted miss, vacuum, at which boostback stops (m)";
  parameter Real handover_height_m = 4000 "Centre of mass above the pad at handover to the landing scene (m)";
  parameter Real handover_east_m = 25;
  parameter Real handover_south_m = 110;
  parameter Real handover_east_mps = -2;
  parameter Real handover_south_mps = -5;
  parameter Real pad_height_m = 45.5 "Booster's reference point above the ground on the pad (m)";
  parameter Real hold_s = 3 "Seconds shown on the pad before liftoff";
  parameter Real area_m2 = 63.6 "Frontal area (m2)";
  parameter Real fall_drag = 1.8898 "Drag of the falling booster over the straight engines-first value: it flies at an angle, with grid fins out";
  parameter Real lift_fraction = 0.35 "Largest side force of the falling booster as a part of its drag";
  parameter Real earth_radius_m = 6373900 "Earth radius at the pad; the Earth is a ball here (m)";
  parameter Real mu = 3.986004418e14 "Earth's gravity (m3/s2)";
  parameter Real j2 = 1.08263e-3 "Pull of the Earth's bulge";
  parameter Real spin_rad_s = 7.292115e-5 "Earth's turn (rad/s)";
  parameter Real sin_lat = 0.438321 "Pad latitude 25.996766 deg";
  parameter Real cos_lat = 0.898819;
  parameter Real start_tau_s = 0.25 "Time constant of the flame's start and end, as in LandingEngines.mo (s)";
  input Real warp = 0 "Mission seconds per simulated second; 0: faster while little happens";
  output Real clock_s "Time since liftoff (s)";
  output Real released "1 once the ship is let go";
  output Real pace "Mission seconds per simulated second";
  output Real place_x_m "Place in the scene: x east, y up, z south, from the ground under the mount (m)";
  output Real place_y_m;
  output Real place_z_m;
  output Real velocity_x_mps "Speed over the turning Earth, same axes (m/s)";
  output Real velocity_y_mps;
  output Real velocity_z_mps;
  output Real nose_x "Direction of the nose, same axes";
  output Real nose_y;
  output Real nose_z;
  output Real back_x "Direction of the hull's own +Z side, same axes";
  output Real back_y;
  output Real back_z;
  output Real heading_x "Direction of the climb over the ground, same axes";
  output Real heading_y;
  output Real heading_z;
  output Real height_m "Height of the booster's reference point, its landing centre of mass, above the pad's ground (m)";
  output Real range_m "Distance from the pad over the ground (m)";
  output Real east_m;
  output Real south_m;
  output Real climb_mps;
  output Real downrange_mps "Speed over the ground (m/s)";
  output Real east_mps;
  output Real south_mps;
  output Real speed_mps "Speed relative to the air (m/s)";
  output Real mach;
  output Real dynamic_pressure_pa;
  output Real thrust_n;
  output Real throttle_out;
  output Real engines_lit;
  output Real air_pressure_pa "Pressure of the air around the stage (Pa)";
  output Real flame_engines(start=0, fixed=true) "Engines whose flame shows: engines_lit with the flame's start and end";
  output Real flame_thrust_n(start=0, fixed=true) "Thrust that the flame shows (N)";
  output Real flame_light_lm "Light of the flames: 0.02 % of the jet power, 200 lm for each watt of it, the values of LunCo.Propulsion.PlumePhotometry (lm)";
  output Real mass_kg;
  output Real propellant_kg;
  output Real load_factor "Acceleration without gravity (g)";
  output Real pitch_deg "Nose from vertical, positive downrange (deg)";
  output Real phase_out "0 pad, 1 ascent, 2 staging, 3 boostback, 4 coast and fall, 5 handover";
  output Real predicted_miss_m;
  output Real largest_q_pa;
  output Real largest_q_time_s;
  output Real staging_height_m;
  output Real staging_speed_mps;
  output Real staging_range_m;
  output Real boostback_end_s;
  output Real highest_m "Highest point of the booster (m)";
  output Real handover_time_s;
protected
  Real tau(start=0, fixed=true) "Time since liftoff";
  Real px(start=0, fixed=true), py(start=earth_radius_m + pad_height_m, fixed=true), pz(start=0, fixed=true);
  Real vx(start=0, fixed=true), vy(start=0, fixed=true), vz(start=0, fixed=true);
  Real propellant(start=booster_propellant_kg, fixed=true);
  Real nose(start=0, fixed=true) "Nose from vertical in the heading's plane (rad)";
  Real psi(start=(heading_deg - 90)/57.29578, fixed=true) "Heading, from east towards south (rad)";
  discrete Real phase(start=0, fixed=true);
  discrete Real psi_want(start=(heading_deg - 90)/57.29578, fixed=true);
  discrete Real q_top(start=0, fixed=true);
  discrete Real q_time(start=0, fixed=true);
  discrete Real h_top(start=0, fixed=true);
  discrete Real s_h(start=0, fixed=true);
  discrete Real s_v(start=0, fixed=true);
  discrete Real s_x(start=0, fixed=true);
  discrete Real bb_end(start=0, fixed=true);
  discrete Real end_time(start=0, fixed=true);
  Real ha, temperature_k, pressure_pa, density_kgm3;
  Real r, ux, uy, uz, flat, e1x, e1y, e3x, e3y, e3z, vr, v1, v3, vs, g, s_lat, bulge, gx, gy, gz;
  Real run, on, n, burn_kgs, drag, cd, cd_up, cd_down, axial, push, slow;
  Real hx, hy, hz, vh, spin_east, fall_g, t_fall, t_go, want, miss1, miss3, lift, w1, w3, share, s1, s3, ax, ay, az;
algorithm
  when sample(0, 1/60) then
    phase := if pre(phase) < 0.5 then (if time >= hold_s then 1 else 0)
      elseif pre(phase) < 1.5 then (if tau >= staging_s then 2 else 1)
      elseif pre(phase) < 2.5 then (if tau >= boostback_s then 3 else 2)
      elseif pre(phase) < 3.5 then (if predicted_miss_m <= range_bias_m or propellant < 1000 then 4 else 3)
      elseif pre(phase) < 4.5 then (if height_m <= handover_height_m and vr < 0 then 5 else 4)
      else 5;
    psi_want := if phase > 1.5 and pre(phase) < 1.5 then atan2(miss3, miss1) else pre(psi_want);
    q_top := if phase < 1.5 and dynamic_pressure_pa > pre(q_top) then dynamic_pressure_pa else pre(q_top);
    q_time := if q_top > pre(q_top) then tau else pre(q_time);
    h_top := max(pre(h_top), height_m);
    s_h := if phase > 1.5 and pre(phase) < 1.5 then height_m else pre(s_h);
    s_v := if phase > 1.5 and pre(phase) < 1.5 then vs else pre(s_v);
    s_x := if phase > 1.5 and pre(phase) < 1.5 then range_m else pre(s_x);
    bb_end := if phase > 3.5 and pre(phase) < 3.5 then tau else pre(bb_end);
    end_time := if phase > 4.5 and pre(phase) < 4.5 then tau else pre(end_time);
  end when;
equation
  pace = if warp > 0 then warp
    elseif phase < 1.5 then (if tau < 25 or tau > meco_s - 6 then 1 else 3)
    elseif phase < 2.5 then 1
    elseif phase < 3.5 then 2
    elseif height_m < 9000 then 1
    elseif height_m < 30000 and vr < 0 then 3 else 6;
  run = if phase > 0.5 and phase < 4.5 then pace else 0;
  der(tau) = run;
  // Axes at the vehicle: up, and east and south seen from the pad.
  r = sqrt(px^2 + py^2 + pz^2);
  ux = px/r; uy = py/r; uz = pz/r;
  flat = sqrt(ux^2 + uy^2);
  e1x = uy/flat; e1y = -ux/flat;
  e3x = -uz*ux/flat; e3y = -uz*uy/flat; e3z = flat;
  height_m = r - earth_radius_m;
  east_m = earth_radius_m*atan2(px, py);
  south_m = earth_radius_m*atan2(uz, flat);
  range_m = earth_radius_m*atan2(sqrt(px^2 + pz^2), py) ;
  vr = vx*ux + vy*uy + vz*uz;
  v1 = vx*e1x + vy*e1y;
  v3 = vx*e3x + vy*e3y + vz*e3z;
  vs = sqrt(vx^2 + vy^2 + vz^2 + 1e-6);
  // Gravity with the Earth's bulge, and the turning frame's own terms.
  g = mu/r^2;
  s_lat = uy*sin_lat - uz*cos_lat;
  bulge = 1.5*j2*g*(6378137/r)^2;
  gx = -g*ux - bulge*(1 - 5*s_lat^2)*ux + spin_rad_s^2*px - 2*spin_rad_s*(sin_lat*vz + cos_lat*vy);
  gy = -g*uy - bulge*((1 - 5*s_lat^2)*uy + 2*s_lat*sin_lat) + spin_rad_s^2*(py - r*s_lat*sin_lat) + 2*spin_rad_s*cos_lat*vx;
  gz = -g*uz - bulge*((1 - 5*s_lat^2)*uz - 2*s_lat*cos_lat) + spin_rad_s^2*(pz + r*s_lat*cos_lat) + 2*spin_rad_s*sin_lat*vx;
  // US Standard Atmosphere 1976 to 71 km, exponential above.
  ha = max(0, height_m)*6356766/(6356766 + max(0, height_m));
  temperature_k = if ha < 11000 then 288.15 - 0.0065*ha elseif ha < 20000 then 216.65
    elseif ha < 32000 then 216.65 + 0.001*(ha - 20000) elseif ha < 47000 then 228.65 + 0.0028*(ha - 32000)
    elseif ha < 51000 then 270.65 elseif ha < 71000 then 270.65 - 0.0028*(ha - 51000) else 214.65;
  pressure_pa = if ha < 11000 then 101325*(temperature_k/288.15)^5.25588
    elseif ha < 20000 then 22632.1*exp(-(ha - 11000)/6341.62)
    elseif ha < 32000 then 5474.89*(temperature_k/216.65)^(-34.1632)
    elseif ha < 47000 then 868.019*(temperature_k/228.65)^(-12.2011)
    elseif ha < 51000 then 110.906*exp(-(ha - 47000)/7922.26)
    elseif ha < 71000 then 66.9389*(temperature_k/270.65)^(12.2011)
    else 3.95642*exp(-(ha - 71000)/6283);
  density_kgm3 = pressure_pa/(287.053*temperature_k);
  speed_mps = vs;
  mach = vs/sqrt(1.4*287.053*temperature_k);
  dynamic_pressure_pa = 0.5*density_kgm3*vs^2;
  // Nose first (stack) and engines first (booster).
  cd_up = if mach < 0.8 then 0.3 elseif mach < 1.2 then 0.3 + 0.625*(mach - 0.8) elseif mach < 4 then 0.55 - 0.09*(mach - 1.2) else 0.3;
  cd_down = if mach < 0.6 then 0.55 elseif mach < 0.8 then 0.55 + 1.5*(mach - 0.6) elseif mach < 1.25 then 0.85 + 1.378*(mach - 0.8) elseif mach < 5 then 1.47 - 0.04*(mach - 1.25) else 1.32;
  cd = if phase < 1.5 or vr > 0 then cd_up else cd_down;
  drag = dynamic_pressure_pa*area_m2*cd*(if phase > 3.5 and vr < 0 then fall_drag else 1);
  // Engines. Five inner engines stay lit for hot staging.
  on = if phase > 0.5 and phase < 1.5 then 1 elseif phase > 2.5 and phase < 3.5 then 1 else 0;
  n = if phase < 1.5 and tau < meco_s then 33 elseif phase < 1.5 then 5 elseif tau < boostback_inner_s then boostback_engines else 13;
  throttle_out = on*(if phase > 1.5 then boostback_throttle elseif tau >= meco_s then 0.5 elseif tau < bucket_start_s then first_throttle
    elseif tau < bucket_end_s then bucket_throttle else ascent_throttle);
  engines_lit = on*n;
  axial = engine_vacuum_n - (engine_vacuum_n - engine_sea_level_n)*pressure_pa/101325;
  thrust_n = n*throttle_out*axial;
  burn_kgs = n*throttle_out*engine_vacuum_n/(isp_vacuum_s*9.80665);
  air_pressure_pa = pressure_pa;
  // The flame on screen. The flight takes an engine's thrust at once; the flame comes and goes
  // with the time constant of LandingEngines.mo. In time-lapse it takes as long on screen as
  // at real speed, or the picture would jump.
  der(flame_engines) = min(run, 1)*(engines_lit - flame_engines)/start_tau_s;
  der(flame_thrust_n) = min(run, 1)*(thrust_n - flame_thrust_n)/start_tau_s;
  // Jet power: half the flow times the square of the exhaust speed, here thrust*Isp*g0/2.
  flame_light_lm = 0.5*max(0, flame_thrust_n)*isp_vacuum_s*9.80665*0.0002*200;
  der(propellant) = -run*burn_kgs;
  mass_kg = booster_dry_kg + propellant + (if phase < 1.5 then ship_mass_kg else 0);
  // Steering
  der(psi) = run*0.3*(psi_want - psi);
  hx = cos(psi)*e1x + sin(psi)*e3x;
  hy = cos(psi)*e1y + sin(psi)*e3y;
  hz = sin(psi)*e3z;
  vh = v1*cos(psi) + v3*sin(psi) "Speed along the heading";
  want = if phase < 1.5 then min(pitch_max_deg, max(0, pitch_rate_dps*(min(tau, pitch_two_s) - pitch_start_s)) + max(0, pitch_two_dps*(tau - pitch_two_s)))
    elseif phase < 3.5 then boostback_angle_deg else 57.29578*atan2(-vh, max(1, -vr));
  der(nose) = run*max(-0.3, min(0.3, 0.8*(want/57.29578 - nose)));
  nose_x = sin(nose)*hx + cos(nose)*ux;
  nose_y = sin(nose)*hy + cos(nose)*uy;
  nose_z = sin(nose)*hz + cos(nose)*uz;
  back_x = hy*uz - hz*uy;
  back_y = hz*ux - hx*uz;
  back_z = hx*uy - hy*ux;
  // Where the booster would come down, seen from the handover height without air.
  spin_east = spin_rad_s*r*cos_lat;
  fall_g = g - ((v1 + spin_east)^2 + v3^2)/r;
  t_fall = (vr + sqrt(max(0, vr^2 + 2*fall_g*max(0, height_m - handover_height_m))))/fall_g;
  miss1 = east_m + v1*t_fall - handover_east_m;
  miss3 = south_m + v3*t_fall - handover_south_m;
  predicted_miss_m = miss1*cos(psi) + miss3*sin(psi);
  // Grid fins and body lift trim the fall towards the pad.
  lift = lift_fraction*drag/mass_kg;
  t_go = max(3, (height_m - handover_height_m)/max(50, -vr));
  w1 = -6*(east_m - handover_east_m)/t_go^2 - (4*v1 + 2*handover_east_mps)/t_go;
  w3 = -6*(south_m - handover_south_m)/t_go^2 - (4*v3 + 2*handover_south_mps)/t_go;
  share = if phase > 3.5 and vr < 0 then min(1, lift/max(1e-6, sqrt(w1^2 + w3^2))) else 0;
  s1 = share*w1;
  s3 = share*w3;
  push = thrust_n/mass_kg;
  slow = drag/mass_kg/vs;
  ax = push*nose_x - slow*vx + s1*e1x + s3*e3x;
  ay = push*nose_y - slow*vy + s1*e1y + s3*e3y;
  az = push*nose_z - slow*vz + s3*e3z;
  der(px) = run*vx;
  der(py) = run*vy;
  der(pz) = run*vz;
  der(vx) = run*(ax + gx);
  der(vy) = run*(ay + gy);
  der(vz) = run*(az + gz);
  load_factor = sqrt(ax^2 + ay^2 + az^2)/9.80665;
  clock_s = if phase < 0.5 then min(0, time - hold_s) else tau;
  place_x_m = px;
  place_y_m = py - earth_radius_m;
  place_z_m = pz;
  velocity_x_mps = vx;
  velocity_y_mps = vy;
  velocity_z_mps = vz;
  heading_x = hx;
  heading_y = hy;
  heading_z = hz;
  climb_mps = vr;
  downrange_mps = sqrt(v1^2 + v3^2);
  east_mps = v1;
  south_mps = v3;
  propellant_kg = propellant;
  pitch_deg = nose*57.29578;
  phase_out = phase;
  released = if phase > 1.5 then 1 else 0;
  largest_q_pa = q_top;
  largest_q_time_s = q_time;
  staging_height_m = s_h;
  staging_speed_mps = s_v;
  staging_range_m = s_x;
  boostback_end_s = bb_end;
  highest_m = h_top;
  handover_time_s = end_time;
end LaunchFlight;
