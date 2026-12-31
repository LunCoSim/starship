model ShipFlight "The ship from staging to orbit, or from orbit to its landing: a point mass in three dimensions"
  // Position is in the pad's own turning axes, x east, y up, z south, from the Earth's centre.
  parameter Real start_phase = 1 "0: rides on the booster until `released`; 1: starts during the burn to orbit; 4: starts in orbit, before the deorbit burn";
  parameter Real start_clock_s = 140 "Mission time at the start (s)";
  parameter Real start_x_m = 0 "Place in the scene at the start (m)";
  parameter Real start_y_m = 112.8;
  parameter Real start_z_m = 0;
  parameter Real start_vx_mps = 0 "Speed over the turning Earth at the start (m/s)";
  parameter Real start_vy_mps = 0;
  parameter Real start_vz_mps = 0;
  parameter Real dry_kg = 126000 "Ship without propellant (kg)";
  parameter Real payload_kg = 40900 "Payload on board (kg)";
  parameter Real propellant_start_kg = 1036488.1 "Propellant at the start (kg)";
  parameter Real sea_engine_n = 2600600 "Vacuum thrust of one sea-level engine: 2452 kN at sea level times 350/330, the two specific impulses (N)";
  parameter Real sea_isp_s = 350;
  parameter Real vacuum_engine_n = 2697000 "Thrust of one vacuum engine: 275 t, Raptor 3 (N)";
  parameter Real vacuum_isp_s = 380;
  parameter Real ascent_throttle = 0.645147;
  parameter Real cutoff_height_m = 150000 "Height aimed for at engine cutoff (m)";
  parameter Real apogee_m = 274000 "Apogee aimed for, above the equator radius (m)";
  parameter Real perigee_m = -132464 "Perigee of the first orbit (m)";
  parameter Real orbit_m = 267000 "Mean height at which the insertion burn stops, above the equator radius (m)";
  parameter Real inclination_target_deg = 30.49 "Tilt of the orbit (deg)";
  parameter Real node_deg = -122.53 "Where the orbit rises through the equator, from the pad's longitude at liftoff (deg)";
  parameter Real node_drift_rad_s = -1.48e-6 "The bulge turns the orbit's plane (rad/s)";
  parameter Real plane_steer = 0.3 "Largest part of the thrust used to steer into that plane";
  parameter Real insertion_lead_mps = 5 "Climb rate just before apogee at which the insertion burn starts (m/s)";
  parameter Real single_throttle = 0.414827 "Throttle of the one engine used in orbit";
  parameter Real deorbit_s = 77727 "Deorbit burn start (s)";
  parameter Real deorbit_burn_s = 9.4 "Length of the deorbit burn (s)";
  parameter Real entry_clock_s = 79801 "Time of the published 'Starship entry' (s)";
  parameter Real handover_height_m = 1700 "Centre of mass above the ground at handover to the landing scene (m)";
  parameter Real handover_east_m = 6;
  parameter Real handover_south_m = -90;
  parameter Real handover_east_mps = 0;
  parameter Real handover_south_mps = 15;
  parameter Real belly_area_m2 = 440 "Drag area falling belly first below Mach 0.8 (m2)";
  parameter Real entry_area_m2 = 870 "Drag area with the belly square to the stream above Mach 3 (m2)";
  parameter Real entry_tilt_deg = 39 "Belly turned from square for lift: 90 less the angle of attack (deg)";
  parameter Real steer_speed_mps = 1700 "Below this speed the ship steers for the tower directly (m/s)";
  parameter Real bank_least_deg = 12 "Smallest bank in the entry: keeps some sideways steering (deg)";
  parameter Real aim_past_m = 35000 "The glide aims this far past the tower, to reach it with speed in hand (m)";
  parameter Real flat_up = 0.9659 "Lift part pointing up in the first reference glide";
  parameter Real steep_up = 0.7071 "The same in the second, steeper one";
  parameter Real bank_fixed_deg = -1 "Not below 0: hold this bank, to fly the reference glides (deg)";
  parameter Real sink_mps = 25 "Sinking speed the glide holds (m/s)";
  parameter Real skip_mps = 250 "Climbing by this much more turns the lift fully over: stops the ship from skipping (m/s)";
  parameter Real aside_deg = 3 "Heading error at which the bank changes sides (deg)";
  parameter Real earth_radius_m = 6373900 "Earth radius at the pad; the Earth is a ball here (m)";
  parameter Real mu = 3.986004418e14 "Earth's gravity (m3/s2)";
  parameter Real j2 = 1.08263e-3 "Pull of the Earth's bulge";
  parameter Real spin_rad_s = 7.292115e-5 "Earth's turn (rad/s)";
  parameter Real sin_lat = 0.438321 "Pad latitude 25.996766 deg";
  parameter Real cos_lat = 0.898819;
  parameter Real above_booster_m = 67.3 "Ship's reference point above the booster's on the stack (m)";
  parameter Real carrier_delay_s = 0 "Age of the carrier's values when they arrive: none when both stages are solved together, a part of a step in a simulator that solves them in turn (s)";
  parameter Real vacuum_light_s = 138.9 "On the booster the three outer engines light first, before it lets go at 140 s; assumed (s)";
  parameter Real sea_light_s = 139.4 "Then the three inner ones; assumed (s)";
  parameter Real dome_below_m = 25 "The booster's dome below the ship's reference point on the stack: there the ship's exhaust turns aside (m)";
  parameter Real spill = 30 "Once the stages part the exhaust flows round the booster: way it gains for each metre of the gap; by eye";
  parameter Real start_tau_s = 0.25 "Time constant of the flame's start and end, as in LandingEngines.mo (s)";
  parameter Real start_engines = 0 "Engines that burn at the start";
  parameter Real start_thrust_n = 0 "Their thrust (N)";
  input Real released = 1 "Riding on the booster: above 0.5 the ship is let go";
  input Real carrier_clock_s = 0 "Flight of the booster the ship rides on";
  input Real carrier_x_m = 0;
  input Real carrier_y_m = 0;
  input Real carrier_z_m = 0;
  input Real carrier_vx_mps = 0;
  input Real carrier_vy_mps = 0;
  input Real carrier_vz_mps = 0;
  input Real carrier_nose_x = 0;
  input Real carrier_nose_y = 1;
  input Real carrier_nose_z = 0;
  input Real carrier_heading_x = 1;
  input Real carrier_heading_y = 0;
  input Real carrier_heading_z = 0;
  input Real warp = 0 "Mission seconds per simulated second; 0: faster while little happens";
  output Real clock_s "Time since liftoff (s)";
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
  output Real back_x "Direction of the side without tiles, same axes";
  output Real back_y;
  output Real back_z;
  output Real heading_x "Direction of flight over the ground, same axes";
  output Real heading_y;
  output Real heading_z;
  output Real height_m;
  output Real range_m "Distance from the pad over the ground (m)";
  output Real east_m;
  output Real south_m;
  output Real climb_mps;
  output Real downrange_mps "Speed over the ground (m/s)";
  output Real east_mps;
  output Real south_mps;
  output Real speed_mps "Speed relative to the air (m/s)";
  output Real inertial_speed_mps;
  output Real mach;
  output Real dynamic_pressure_pa;
  output Real thrust_n;
  output Real throttle_out;
  output Real engines_lit;
  output Real air_pressure_pa "Pressure of the air around the ship (Pa)";
  output Real flame_engines(start=start_engines, fixed=true) "Engines whose flame shows: engines_lit with the flame's start and end";
  output Real flame_thrust_n(start=start_thrust_n, fixed=true) "Thrust that the flame shows (N)";
  output Real flame_light_lm "Light of the flames: 0.02 % of the jet power, 200 lm for each watt of it, the values of LunCo.Propulsion.PlumePhotometry (lm)";
  output Real mass_kg;
  output Real propellant_kg;
  output Real load_factor "Acceleration without gravity (g)";
  output Real pitch_deg "Nose from vertical (deg)";
  output Real bank_deg "Lift turned from straight up, right positive (deg)";
  output Real heating_w_m2 "Stagnation heating of a 4.5 m sphere, Sutton-Graves (W/m2)";
  output Real apogee_now_m "Above the equator radius, 6378.1 km (m)";
  output Real perigee_now_m;
  output Real inclination_deg "Tilt of the orbit against the equator (deg)";
  output Real phase_out "0 on the booster, 1 ascent, 2 coast, 3 insertion burn, 4 orbit, 5 deorbit burn, 6 coast and entry, 7 handover";
  output Real room_m "Way that the exhaust has below the ship's reference point (m)";
  output Real cutoff_time_s;
  output Real insertion_start_s;
  output Real insertion_end_s;
  output Real entry_height_m "Height when `entry_clock_s` passes (m)";
  output Real interface_time_s "Passing 120 km downwards (s)";
  output Real transonic_time_s "Passing Mach 1.2 (s)";
  output Real handover_time_s;
  output Real largest_load "Largest deceleration in the entry (g)";
  output Real largest_heating_w_m2;
protected
  Real tau(start=start_clock_s, fixed=true);
  Real px(start=start_x_m, fixed=true), py(start=earth_radius_m + start_y_m, fixed=true), pz(start=start_z_m, fixed=true);
  Real vx(start=start_vx_mps, fixed=true), vy(start=start_vy_mps, fixed=true), vz(start=start_vz_mps, fixed=true);
  Real propellant(start=propellant_start_kg, fixed=true);
  // Smoothed attitude; not of length one while it turns.
  Real nx(start=if start_phase < 0.5 then 0 else (if start_phase > 3.5 then -1 else 1)*start_vx_mps/7000, fixed=true);
  Real ny(start=if start_phase < 0.5 then 1 else (if start_phase > 3.5 then -1 else 1)*start_vy_mps/7000, fixed=true);
  Real nz(start=if start_phase < 0.5 then 0 else (if start_phase > 3.5 then -1 else 1)*start_vz_mps/7000, fixed=true);
  Real bx(start=if start_phase < 0.5 then -1 else start_x_m/earth_radius_m, fixed=true);
  Real by(start=if start_phase < 0.5 then 0 else 1 + start_y_m/earth_radius_m, fixed=true);
  Real bz(start=if start_phase < 0.5 then 0 else start_z_m/earth_radius_m, fixed=true);
  Real hx(start=if start_phase < 0.5 then 1 else start_vx_mps/7000, fixed=true);
  Real hy(start=if start_phase < 0.5 then 0 else start_vy_mps/7000, fixed=true);
  Real hz(start=if start_phase < 0.5 then 0 else start_vz_mps/7000, fixed=true);
  discrete Real phase(start=start_phase, fixed=true);
  discrete Real side(start=1, fixed=true) "Side of the bank: 1 right, -1 left";
  discrete Real t_cut(start=0, fixed=true);
  discrete Real t_in(start=0, fixed=true);
  discrete Real t_in_end(start=0, fixed=true);
  discrete Real h_entry(start=0, fixed=true);
  discrete Real t_entry(start=0, fixed=true);
  discrete Real t_sonic(start=0, fixed=true);
  discrete Real t_end(start=0, fixed=true);
  discrete Real g_top(start=0, fixed=true);
  discrete Real q_top(start=0, fixed=true);
  Real ha, temperature_k, pressure_pa, density_kgm3;
  Real r, ux, uy, uz, flat, e1x, e1y, e3x, e3y, e3z, vr, v1, v3, vs, vh, g, s_lat, bulge, gx, gy, gz;
  Real run, ride, wx, wy, wz, node, ox, oy, oz, fx, fy, fz, along, off, off_rate, vi, energy, lx, ly, lz, ang, axis, ecc;
  Real a1, e1, r1, vh1, vr1, dvh, ve, acc, t_go, up_cmd, up_frac, side_frac, along_frac;
  Real n_sea, n_vac, burn_kgs, full_n, full_kgs;
  Real area, tilt, normal, far_flat, far_steep, tx, ty, tz, near, dx, dy, dz, dd, togo, err, rx, ry, rz, up_part, bank_part;
  Real t_down, w1, w3, cx, cy, cz, cv, kx, ky, kz, kk, qx, qy, qz;
  Real push, drag_a, lift_a, tdx, tdy, tdz, ax, ay, az, falling, mix, mx, my, mz, mb, mm, gnx, gny, gnz, gbx, gby, gbz, rate, hh;
algorithm
  when sample(0, 1/60) then
    phase := if pre(phase) < 0.5 then (if released > 0.5 then 1 else 0)
      elseif pre(phase) < 1.5 then (if (apogee_now_m >= apogee_m and perigee_now_m > -3000000) or propellant < 500 then 2 else 1)
      elseif pre(phase) < 2.5 then (if vr <= insertion_lead_mps then 3 else 2)
      elseif pre(phase) < 3.5 then (if axis >= 6378137 + orbit_m or propellant < 500 then 4 else 3)
      elseif pre(phase) < 4.5 then (if tau >= deorbit_s then 5 else 4)
      elseif pre(phase) < 5.5 then (if tau >= deorbit_s + deorbit_burn_s then 6 else 5)
      elseif pre(phase) < 6.5 then (if height_m <= handover_height_m then 7 else 6)
      else 7;
    side := if phase < 5.5 or height_m > 118000 then (if err > 0 then 1 else -1)
      elseif err*pre(side) < -aside_deg/57.29578 then -pre(side) else pre(side);
    t_cut := if phase > 1.5 and pre(phase) < 1.5 then tau else pre(t_cut);
    t_in := if phase > 2.5 and pre(phase) < 2.5 then tau else pre(t_in);
    t_in_end := if phase > 3.5 and pre(phase) < 3.5 then tau else pre(t_in_end);
    h_entry := if tau >= entry_clock_s and pre(h_entry) < 1 then height_m else pre(h_entry);
    t_entry := if phase > 5.5 and height_m < 120000 and pre(t_entry) < 1 then tau else pre(t_entry);
    t_sonic := if phase > 5.5 and height_m < 60000 and mach < 1.2 and pre(t_sonic) < 1 then tau else pre(t_sonic);
    t_end := if phase > 6.5 and pre(phase) < 6.5 then tau else pre(t_end);
  end when;
algorithm
  // In a block of its own: the load at this moment follows from the phase above.
  when sample(0, 1/60) then
    g_top := if phase > 5.5 then max(pre(g_top), load_factor) else pre(g_top);
    q_top := if phase > 5.5 then max(pre(q_top), heating_w_m2) else pre(q_top);
  end when;
equation
  pace = if warp > 0 then warp
    elseif phase < 1.5 then (if tau < start_clock_s + 8 then 1 elseif apogee_now_m > 150000 and vi > 7300 then 2 else 8)
    elseif phase < 2.5 then (if vr > insertion_lead_mps + 15 then 30 else 4)
    elseif phase < 3.5 then 2
    elseif phase < 4.5 then 5
    elseif phase < 5.5 then 2
    elseif height_m > 125000 then 40
    elseif vs > 1700 then 20
    elseif height_m > 4000 then 6 else 1;
  run = if phase < 0.5 or phase > 6.5 then 0 else pace;
  // Riding on the booster every state follows it; the pull is quick and small.
  ride = if phase < 0.5 then 1 else 0;
  der(tau) = run + ride*(pace + 20*(carrier_clock_s - tau));
  // Axes at the vehicle: up, and east and south seen from the pad.
  r = sqrt(px^2 + py^2 + pz^2);
  ux = px/r; uy = py/r; uz = pz/r;
  flat = sqrt(ux^2 + uy^2);
  e1x = uy/flat; e1y = -ux/flat;
  e3x = -uz*ux/flat; e3y = -uz*uy/flat; e3z = flat;
  height_m = r - earth_radius_m;
  east_m = earth_radius_m*atan2(px, py);
  south_m = earth_radius_m*atan2(uz, flat);
  range_m = earth_radius_m*atan2(sqrt(px^2 + pz^2), py);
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
  vh = sqrt(v1^2 + v3^2);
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
  heating_w_m2 = 1.7415e-4*sqrt(density_kgm3/4.5)*vs^3;
  // Orbit: speed without the Earth's turn, plane wanted (o is its axis), direction of flight in it (f).
  wx = vx + spin_rad_s*(sin_lat*pz + cos_lat*py);
  wy = vy - spin_rad_s*cos_lat*px;
  wz = vz - spin_rad_s*sin_lat*px;
  inertial_speed_mps = sqrt(wx^2 + wy^2 + wz^2);
  node = node_deg/57.29578 - (spin_rad_s - node_drift_rad_s)*tau;
  ox = -sin(inclination_target_deg/57.29578)*cos(node);
  oy = sin(inclination_target_deg/57.29578)*sin(node)*cos_lat + cos(inclination_target_deg/57.29578)*sin_lat;
  oz = sin(inclination_target_deg/57.29578)*sin(node)*sin_lat - cos(inclination_target_deg/57.29578)*cos_lat;
  along = sqrt((oy*uz - oz*uy)^2 + (oz*ux - ox*uz)^2 + (ox*uy - oy*ux)^2);
  fx = (oy*uz - oz*uy)/along;
  fy = (oz*ux - ox*uz)/along;
  fz = (ox*uy - oy*ux)/along;
  off = px*ox + py*oy + pz*oz;
  off_rate = wx*ox + wy*oy + wz*oz;
  lx = py*wz - pz*wy;
  ly = pz*wx - px*wz;
  lz = px*wy - py*wx;
  ang = sqrt(lx^2 + ly^2 + lz^2);
  vi = ang/r;
  energy = inertial_speed_mps^2/2 - mu/r;
  axis = -mu/(2*energy);
  ecc = sqrt(max(0, 1 + 2*energy*ang^2/mu^2));
  apogee_now_m = axis*(1 + ecc) - 6378137;
  perigee_now_m = axis*(1 - ecc) - 6378137;
  inclination_deg = 57.29578*acos(max(-1, min(1, (ly*sin_lat - lz*cos_lat)/max(1, ang))));
  // Engines: three of each kind to orbit, one sea-level engine in orbit
  // Still on the booster they light one ring after the other. Their push on the ship goes straight into the booster under
  // it, so the pair flies on as before; the propellant of that second is not counted.
  n_sea = if phase < 0.5 then (if tau >= sea_light_s then 3 else 0) elseif phase < 1.5 then 3 elseif phase > 2.5 and phase < 3.5 or phase > 4.5 and phase < 5.5 then 1 else 0;
  n_vac = if phase < 0.5 then (if tau >= vacuum_light_s then 3 else 0) elseif phase < 1.5 then 3 else 0;
  room_m = if start_phase < 0.5 then dome_below_m + (if phase < 0.5 then 0 else spill*max(0, sqrt((px - carrier_x_m - carrier_delay_s*pace*carrier_vx_mps)^2 + (py - earth_radius_m - carrier_y_m - carrier_delay_s*pace*carrier_vy_mps)^2 + (pz - carrier_z_m - carrier_delay_s*pace*carrier_vz_mps)^2) - above_booster_m)) else 1e6;
  engines_lit = n_sea + n_vac;
  throttle_out = if phase < 1.5 then ascent_throttle elseif n_sea > 0.5 then single_throttle else 0;
  full_n = n_sea*sea_engine_n + n_vac*vacuum_engine_n;
  full_kgs = (n_sea*sea_engine_n/sea_isp_s + n_vac*vacuum_engine_n/vacuum_isp_s)/9.80665;
  thrust_n = throttle_out*full_n;
  burn_kgs = throttle_out*full_kgs;
  air_pressure_pa = pressure_pa;
  // The flame on screen. The flight takes an engine's thrust at once; the flame comes and goes
  // with the time constant of LandingEngines.mo. In time-lapse it takes as long on screen as
  // at real speed, or the picture would jump.
  der(flame_engines) = min(run + ride*pace, 1)*(engines_lit - flame_engines)/start_tau_s;
  der(flame_thrust_n) = min(run + ride*pace, 1)*(thrust_n - flame_thrust_n)/start_tau_s;
  // Jet power: half the thrust times the exhaust speed, here that of the sea-level engines
  // (the vacuum engines' is 9 % more).
  flame_light_lm = 0.5*max(0, flame_thrust_n)*sea_isp_s*9.80665*0.0002*200;
  der(propellant) = -run*burn_kgs;
  mass_kg = dry_kg + payload_kg + propellant;
  push = if phase < 0.5 then 0 else thrust_n/mass_kg;
  // Ascent steering: reach the cutoff height with the climb rate of the wanted orbit, inside its plane
  a1 = 6378137 + (apogee_m + perigee_m)/2;
  e1 = (apogee_m - perigee_m)/2/a1;
  r1 = earth_radius_m + cutoff_height_m;
  vh1 = sqrt(mu*a1*(1 - e1^2))/r1;
  vr1 = sqrt(max(0, mu*(2/r1 - 1/a1) - vh1^2));
  dvh = max(1, vh1 - vi);
  ve = 9.80665*365;
  acc = max(0.1, push);
  t_go = max(2.5, ve/acc*(1 - exp(-dvh/(0.95*ve))));
  up_cmd = 6*(r1 - r)/t_go^2 - (4*vr + 2*vr1)/t_go + g - vi^2/r;
  up_frac = max(-0.3, min(0.75, up_cmd/acc));
  side_frac = max(-plane_steer, min(plane_steer, (-6*off/t_go^2 - 4*off_rate/t_go)/acc));
  along_frac = sqrt(1 - up_frac^2 - side_frac^2);
  tdx = if phase < 1.5 then up_frac*ux + side_frac*ox + along_frac*fx elseif phase < 3.5 then wx/inertial_speed_mps else -wx/inertial_speed_mps;
  tdy = if phase < 1.5 then up_frac*uy + side_frac*oy + along_frac*fy elseif phase < 3.5 then wy/inertial_speed_mps else -wy/inertial_speed_mps;
  tdz = if phase < 1.5 then up_frac*uz + side_frac*oz + along_frac*fz elseif phase < 3.5 then wz/inertial_speed_mps else -wz/inertial_speed_mps;
  // Air: force across the hull, turned by `tilt` from the stream towards the lift direction q
  area = if mach > 3 then entry_area_m2 elseif mach > 0.8 then belly_area_m2 + (entry_area_m2 - belly_area_m2)*(mach - 0.8)/2.2 else belly_area_m2;
  normal = dynamic_pressure_pa*area/mass_kg;
  // The tower: distance over the ground, and how far it lies to the right of the direction of flight
  tx = sin(handover_east_m/earth_radius_m);
  ty = cos(handover_east_m/earth_radius_m);
  tz = handover_south_m/earth_radius_m;
  near = (tx*ux + ty*uy + tz*uz);
  dx = tx - near*ux;
  dy = ty - near*uy;
  dz = tz - near*uz;
  dd = max(1e-9, sqrt((dx*dx + dy*dy + dz*dz)));
  togo = earth_radius_m*atan2(dd, near);
  rx = (vy*uz - vz*uy)/max(1, vh);
  ry = (vz*ux - vx*uz)/max(1, vh);
  rz = (vx*uy - vy*ux)/max(1, vh);
  err = atan2((dx*rx + dy*ry + dz*rz), (dx*vx + dy*vy + dz*vz)/max(1, vh));
  // Far away: bank so that the glide ends at the tower
  up_part = max(0.2, min(cos(bank_least_deg/57.29578), (if bank_fixed_deg >= 0 then cos(bank_fixed_deg/57.29578) elseif vs > 7300 or height_m > 90000 then 0.85 else flat_up + (togo + aim_past_m - far_flat)/min(-10000, far_steep - far_flat)*(steep_up - flat_up)) - (vr + sink_mps)/skip_mps));
  // Distance left at each speed in that glide, from tools/openmodelica/glides.py.
  far_flat = 110000
    + 192.46*max(0, min(500, vs - 1700))
    + 254.5*max(0, min(600, vs - 2200))
    + 344.21*max(0, min(700, vs - 2800))
    + 479.38*max(0, min(800, vs - 3500))
    + 667.09*max(0, min(700, vs - 4300))
    + 915.2*max(0, min(600, vs - 5000))
    + 1368.63*max(0, min(600, vs - 5600))
    + 2009.38*max(0, min(400, vs - 6200))
    + 3333.59*max(0, min(400, vs - 6600))
    + 7730.38*max(0, min(300, vs - 7000));
  far_steep = 110000
    + 174.58*max(0, min(500, vs - 1700))
    + 223.42*max(0, min(600, vs - 2200))
    + 290.72*max(0, min(700, vs - 2800))
    + 385.0*max(0, min(800, vs - 3500))
    + 522.16*max(0, min(700, vs - 4300))
    + 717.0*max(0, min(600, vs - 5000))
    + 1030.3*max(0, min(600, vs - 5600))
    + 1501.57*max(0, min(400, vs - 6200))
    + 3024.42*max(0, min(400, vs - 6600))
    + 4534.12*max(0, min(300, vs - 7000));
  bank_part = side*sqrt(1 - up_part^2);
  // Close by: tilt towards the sideways push that reaches the tower at the wanted speed
  t_down = max(1.5, (height_m - handover_height_m)/max(60, -vr));
  w1 = -6*(east_m - handover_east_m)/t_down^2 - (4*v1 + 2*handover_east_mps)/t_down + normal*v1/vs;
  w3 = -6*(south_m - handover_south_m)/t_down^2 - (4*v3 + 2*handover_south_mps)/t_down + normal*v3/vs;
  falling = if vs < steer_speed_mps then 1 else 0;
  cx = if falling > 0.5 then w1*e1x + w3*e3x else up_part*vh/vs*ux + bank_part*rx;
  cy = if falling > 0.5 then w1*e1y + w3*e3y else up_part*vh/vs*uy + bank_part*ry;
  cz = if falling > 0.5 then w3*e3z else up_part*vh/vs*uz + bank_part*rz;
  cv = (cx*vx + cy*vy + cz*vz)/vs^2;
  kx = cx - cv*vx;
  ky = cy - cv*vy;
  kz = cz - cv*vz;
  kk = max(1e-6, sqrt((kx*kx + ky*ky + kz*kz)));
  qx = kx/kk;
  qy = ky/kk;
  qz = kz/kk;
  tilt = if falling > 0.5 then min(entry_tilt_deg/57.29578, kk/max(0.5, normal)) else entry_tilt_deg/57.29578;
  bank_deg = if phase > 5.5 and falling < 0.5 then 57.29578*atan2(bank_part, up_part) else 0;
  drag_a = if phase > 5.5 then normal*cos(tilt)^3 else 0;
  lift_a = if phase > 5.5 then normal*cos(tilt)^2*sin(tilt) else 0;
  ax = push*tdx - drag_a*vx/vs + lift_a*qx;
  ay = push*tdy - drag_a*vy/vs + lift_a*qy;
  az = push*tdz - drag_a*vz/vs + lift_a*qz;
  der(px) = run*vx + ride*(pace*carrier_vx_mps + 20*(carrier_x_m + above_booster_m*carrier_nose_x + carrier_delay_s*pace*carrier_vx_mps - px));
  der(py) = run*vy + ride*(pace*carrier_vy_mps + 20*(earth_radius_m + carrier_y_m + above_booster_m*carrier_nose_y + carrier_delay_s*pace*carrier_vy_mps - py));
  der(pz) = run*vz + ride*(pace*carrier_vz_mps + 20*(carrier_z_m + above_booster_m*carrier_nose_z + carrier_delay_s*pace*carrier_vz_mps - pz));
  der(vx) = run*(ax + gx) + ride*20*(carrier_vx_mps - vx);
  der(vy) = run*(ay + gy) + ride*20*(carrier_vy_mps - vy);
  der(vz) = run*(az + gz) + ride*20*(carrier_vz_mps - vz);
  load_factor = sqrt((ax*ax + ay*ay + az*az))/9.80665;
  // Attitude. Under thrust the nose follows it; in the air the belly faces the stream, and the nose
  // swings from the direction of flight to north, where the landing scene has it.
  mix = max(0, min(1, (vs - 200)/600));
  mx = if phase > 5.5 then mix*vx/vs else tdx;
  my = if phase > 5.5 then mix*vy/vs else tdy;
  mz = if phase > 5.5 then mix*vz/vs - (1 - mix) else tdz;
  gbx = if phase > 5.5 then sin(tilt)*qx - cos(tilt)*vx/vs elseif phase < 1.5 then ux - hx else ux;
  gby = if phase > 5.5 then sin(tilt)*qy - cos(tilt)*vy/vs elseif phase < 1.5 then uy - hy else uy;
  gbz = if phase > 5.5 then sin(tilt)*qz - cos(tilt)*vz/vs elseif phase < 1.5 then uz - hz else uz;
  mb = if phase > 5.5 then (mx*gbx + my*gby + mz*gbz) else 0;
  gnx = mx - mb*gbx;
  gny = my - mb*gby;
  gnz = mz - mb*gbz;
  mm = max(0.05, sqrt((gnx*gnx + gny*gny + gnz*gnz)));
  // In space only small gas jets turn the ship (AttitudePilot): it starts to turn by about 2 deg/s and takes minutes.
  rate = run*(if phase < 1.5 then 0.8 elseif phase > 5.5 and vs < 1500 then 0.5 elseif height_m > 125000 then 0.01 else 0.05);
  der(nx) = rate*(gnx/mm - nx) + ride*20*(carrier_nose_x - nx);
  der(ny) = rate*(gny/mm - ny) + ride*20*(carrier_nose_y - ny);
  der(nz) = rate*(gnz/mm - nz) + ride*20*(carrier_nose_z - nz);
  der(bx) = rate*(gbx - bx) + ride*20*(ux - carrier_heading_x - bx);
  der(by) = rate*(gby - by) + ride*20*(uy - carrier_heading_y - by);
  der(bz) = rate*(gbz - bz) + ride*20*(uz - carrier_heading_z - bz);
  hh = if vh > 300 then 1 else 0;
  der(hx) = run*0.2*hh*((vx - vr*ux)/max(1, vh) - hx) + ride*20*(carrier_heading_x - hx);
  der(hy) = run*0.2*hh*((vy - vr*uy)/max(1, vh) - hy) + ride*20*(carrier_heading_y - hy);
  der(hz) = run*0.2*hh*((vz - vr*uz)/max(1, vh) - hz) + ride*20*(carrier_heading_z - hz);
  nose_x = nx;
  nose_y = ny;
  nose_z = nz;
  back_x = bx;
  back_y = by;
  back_z = bz;
  heading_x = hx;
  heading_y = hy;
  heading_z = hz;
  place_x_m = px;
  place_y_m = py - earth_radius_m;
  place_z_m = pz;
  velocity_x_mps = vx;
  velocity_y_mps = vy;
  velocity_z_mps = vz;
  pitch_deg = 57.29578*acos(max(-1, min(1, (nx*ux + ny*uy + nz*uz)/max(0.05, sqrt((nx*nx + ny*ny + nz*nz))))));
  clock_s = tau;
  climb_mps = vr;
  downrange_mps = vh;
  east_mps = v1;
  south_mps = v3;
  propellant_kg = propellant;
  phase_out = phase;
  cutoff_time_s = t_cut;
  insertion_start_s = t_in;
  insertion_end_s = t_in_end;
  entry_height_m = h_entry;
  interface_time_s = t_entry;
  transonic_time_s = t_sonic;
  handover_time_s = t_end;
  largest_load = g_top;
  largest_heating_w_m2 = q_top;
end ShipFlight;
