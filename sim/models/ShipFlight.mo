model ShipFlight
  "Ship from staging to orbit, and from orbit back to the start of its landing. Point mass over a round, turning Earth"
  // The flight stays in one vertical plane through the landing site. Angles are
  // from the vertical, positive downrange (east). All rates are multiplied by `warp`.
  parameter Real start_phase = 1 "0: rides on the booster until `released`; 1: starts during the burn to orbit; 4: starts in orbit, before the deorbit burn";
  parameter Real start_clock_s = 141 "Mission time at the start (s)";
  parameter Real start_height_m = 52500 "Height at the start (m)";
  parameter Real start_climb_mps = 762;
  parameter Real start_ground_mps = 1638 "Eastward speed over the turning Earth (m/s)";
  parameter Real start_range_m = 65150 "Distance over the ground, east of the tower; negative: still to fly (m)";
  parameter Real dry_kg = 126000 "Ship without propellant (kg)";
  parameter Real payload_kg = 41000 "Payload on board (kg)";
  parameter Real propellant_start_kg = 1500000 "Propellant at the start (kg)";
  parameter Real sea_engine_n = 2697000 "Vacuum thrust of one sea-level engine (N)";
  parameter Real sea_isp_s = 350;
  parameter Real vacuum_engine_n = 3000000 "Thrust of one vacuum engine (N)";
  parameter Real vacuum_isp_s = 380;
  parameter Real ascent_throttle = 0.82;
  parameter Real cutoff_height_m = 150000 "Height aimed for at engine cutoff (m)";
  parameter Real apogee_m = 276000 "Apogee aimed for (m)";
  parameter Real perigee_m = -140000 "Perigee of the first orbit (m)";
  parameter Real insertion_lead_mps = 5 "Climb rate just before apogee at which the insertion burn starts (m/s)";
  parameter Real single_throttle = 0.4 "Throttle of the one engine used in orbit";
  parameter Real deorbit_s = 77757 "Deorbit burn start (s)";
  parameter Real deorbit_burn_s = 9 "Length of the deorbit burn (s)";
  parameter Real handover_height_m = 1700 "Centre of mass above the ground at handover to the landing scene (m)";
  parameter Real handover_range_m = -90 "Distance over the ground from the tower at handover, along the flight (m)";
  parameter Real handover_ground_mps = 15 "Speed over the ground at handover (m/s)";
  parameter Real belly_area_m2 = 380 "Drag area falling belly first below Mach 0.8 (m2)";
  parameter Real entry_area_m2 = 670 "Drag area belly first above Mach 3 (m2)";
  parameter Real entry_tilt_deg = 25 "Belly turned from the air stream for lift: 90 less the angle of attack (deg)";
  parameter Real steer_speed_mps = 2500 "Below this speed the ship steers for the tower directly (m/s)";
  parameter Real steer_tilt_deg = 30 "Largest tilt used for that (deg)";
  parameter Real earth_radius_m = 6373900;
  parameter Real mu = 3.986004418e14;
  parameter Real spin_rad_s = 6.5e-5 "Earth's turn seen in the flight plane (rad/s)";
  parameter Real above_booster_m = 67.3 "Ship's reference point above the booster's on the stack (m)";
  input Real released = 1 "Riding on the booster: above 0.5 the ship is let go";
  input Real carrier_clock_s = 0 "Flight of the booster the ship rides on";
  input Real carrier_height_m = 0;
  input Real carrier_range_m = 0;
  input Real carrier_climb_mps = 0;
  input Real carrier_ground_mps = 0;
  input Real carrier_pitch_deg = 0;
  input Real warp = 0 "Mission seconds per simulated second; 0: faster while little happens";
  output Real clock_s "Time since liftoff (s)";
  output Real pace "Mission seconds per simulated second";
  output Real height_m;
  output Real range_m "Distance over the ground from the tower, east positive (m)";
  output Real climb_mps;
  output Real downrange_mps "Eastward speed over the ground (m/s)";
  output Real speed_mps "Speed relative to the air (m/s)";
  output Real inertial_speed_mps;
  output Real mach;
  output Real dynamic_pressure_pa;
  output Real thrust_n;
  output Real throttle_out;
  output Real engines_lit;
  output Real mass_kg;
  output Real propellant_kg;
  output Real load_factor "Acceleration without gravity (g)";
  output Real pitch_deg "Nose from vertical, positive downrange (deg)";
  output Real bank_fraction "Part of the lift that points up";
  output Real heating_w_m2 "Stagnation heating of a 4.5 m sphere, Sutton-Graves (W/m2)";
  output Real apogee_now_m;
  output Real perigee_now_m;
  output Real phase_out "0 on the booster, 1 ascent, 2 coast, 3 insertion burn, 4 orbit, 5 deorbit burn, 6 coast and entry, 7 handover";
  output Real cutoff_time_s;
  output Real entry_time_s "Passing 120 km downwards (s)";
  output Real transonic_time_s "Passing Mach 1.2 (s)";
  output Real handover_time_s;
  output Real largest_load "Largest deceleration in the entry (g)";
  output Real largest_heating_w_m2;
  Real tau(start=start_clock_s, fixed=true);
  Real r(start=earth_radius_m + start_height_m, fixed=true);
  Real arc(start=start_range_m/earth_radius_m, fixed=true);
  Real vr(start=start_climb_mps, fixed=true);
  Real vg(start=start_ground_mps, fixed=true);
  Real propellant(start=propellant_start_kg, fixed=true);
  Real nose(start=if start_phase < 0.5 then 0 elseif start_phase < 1.5 then 1.1 else -1.5708, fixed=true) "Nose from vertical (rad)";
  discrete Real phase(start=start_phase, fixed=true);
  discrete Real t_cut(start=0, fixed=true);
  discrete Real t_entry(start=0, fixed=true);
  discrete Real t_sonic(start=0, fixed=true);
  discrete Real t_end(start=0, fixed=true);
  discrete Real g_top(start=0, fixed=true);
  discrete Real q_top(start=0, fixed=true);
protected
  Real ha, temperature_k, pressure_pa, density_kgm3;
  Real ride;
  Real g, run, vs, vi, axis, ecc, energy, ang;
  Real a1, e1, r1, vh1, vr1, dvh, ve, acc, t_go, up_cmd, up_frac;
  Real n_sea, n_vac, burn_kgs, full_n, full_kgs;
  Real area, tilt, normal, dragf, liftf, t_down, want_h, have_h, vc, lod, togo, nose_cmd;
  Real ar, ag;
algorithm
  when sample(0, 1/60) then
    phase := if pre(phase) < 0.5 then (if released > 0.5 then 1 else 0)
      elseif pre(phase) < 1.5 then (if (apogee_now_m >= apogee_m and perigee_now_m > -3000000) or propellant < 500 then 2 else 1)
      elseif pre(phase) < 2.5 then (if vr <= insertion_lead_mps then 3 else 2)
      elseif pre(phase) < 3.5 then (if axis >= earth_radius_m + apogee_m - 1500 or propellant < 500 then 4 else 3)
      elseif pre(phase) < 4.5 then (if tau >= deorbit_s then 5 else 4)
      elseif pre(phase) < 5.5 then (if tau >= deorbit_s + deorbit_burn_s then 6 else 5)
      elseif pre(phase) < 6.5 then (if height_m <= handover_height_m then 7 else 6)
      else 7;
    t_cut := if phase > 1.5 and pre(phase) < 1.5 then tau else pre(t_cut);
    t_entry := if phase > 5.5 and height_m < 120000 and pre(t_entry) < 1 then tau else pre(t_entry);
    t_sonic := if phase > 5.5 and height_m < 60000 and mach < 1.2 and pre(t_sonic) < 1 then tau else pre(t_sonic);
    t_end := if phase > 6.5 and pre(phase) < 6.5 then tau else pre(t_end);
    g_top := if phase > 5.5 then max(pre(g_top), load_factor) else pre(g_top);
    q_top := if phase > 5.5 then max(pre(q_top), heating_w_m2) else pre(q_top);
  end when;
equation
  pace = if warp > 0 then warp
    elseif phase < 1.5 then (if tau < start_clock_s + 8 then 1 elseif apogee_now_m > 150000 and vi > 7300 then 2 else 8)
    elseif phase < 2.5 then (if vr > insertion_lead_mps + 15 then 30 else 4)
    elseif phase < 3.5 then 2
    elseif phase < 4.5 then (if start_phase > 3.5 then 4 else 30)
    elseif phase < 5.5 then 2
    elseif height_m > 125000 then 40
    elseif vs > 1500 then 12
    elseif height_m > 5000 then 5 else 1;
  run = if phase < 0.5 or phase > 6.5 then 0 else pace;
  // Riding on the booster every state follows it; the pull is quick and small.
  ride = if phase < 0.5 then 1 else 0;
  der(tau) = run + ride*(pace + 20*(carrier_clock_s - tau));
  height_m = r - earth_radius_m;
  range_m = arc*earth_radius_m;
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
  vs = sqrt(vr^2 + vg^2 + 1e-6);
  speed_mps = vs;
  mach = vs/sqrt(1.4*287.053*temperature_k);
  dynamic_pressure_pa = 0.5*density_kgm3*vs^2;
  heating_w_m2 = 1.7415e-4*sqrt(density_kgm3/4.5)*vs^3;
  g = mu/r^2;
  // Orbit
  vi = vg + spin_rad_s*r;
  inertial_speed_mps = sqrt(vi^2 + vr^2);
  energy = (vi^2 + vr^2)/2 - mu/r;
  ang = r*vi;
  axis = -mu/(2*energy);
  ecc = sqrt(max(0, 1 + 2*energy*ang^2/mu^2));
  apogee_now_m = axis*(1 + ecc) - earth_radius_m;
  perigee_now_m = axis*(1 - ecc) - earth_radius_m;
  // Engines: three of each kind to orbit, one sea-level engine in orbit
  n_sea = if phase < 0.5 then 0 elseif phase < 1.5 then 3 elseif phase > 2.5 and phase < 3.5 or phase > 4.5 and phase < 5.5 then 1 else 0;
  n_vac = if phase > 0.5 and phase < 1.5 then 3 else 0;
  engines_lit = n_sea + n_vac;
  throttle_out = if phase < 1.5 then ascent_throttle elseif n_sea > 0.5 then single_throttle else 0;
  full_n = n_sea*sea_engine_n + n_vac*vacuum_engine_n;
  full_kgs = (n_sea*sea_engine_n/sea_isp_s + n_vac*vacuum_engine_n/vacuum_isp_s)/9.80665;
  thrust_n = throttle_out*full_n;
  burn_kgs = throttle_out*full_kgs;
  der(propellant) = -run*burn_kgs;
  mass_kg = dry_kg + payload_kg + propellant;
  // Ascent steering: reach the cutoff height with the climb rate of the wanted orbit
  a1 = earth_radius_m + (apogee_m + perigee_m)/2;
  e1 = (apogee_m - perigee_m)/2/a1;
  r1 = earth_radius_m + cutoff_height_m;
  vh1 = sqrt(mu*a1*(1 - e1^2))/r1;
  vr1 = sqrt(max(0, mu*(2/r1 - 1/a1) - vh1^2));
  dvh = max(1, vh1 - vi);
  ve = 9.80665*365;
  acc = max(0.1, thrust_n/mass_kg);
  t_go = max(2.5, ve/acc*(1 - exp(-dvh/(0.95*ve))));
  up_cmd = 6*(r1 - r)/t_go^2 - (4*vr + 2*vr1)/t_go + g - vi^2/r;
  up_frac = max(-0.3, min(0.75, up_cmd/acc));
  // Air: force across the hull, turned by `tilt` from the stream towards the sky
  area = if mach > 3 then entry_area_m2 elseif mach > 0.8 then belly_area_m2 + (entry_area_m2 - belly_area_m2)*(mach - 0.8)/2.2 else belly_area_m2;
  vc = sqrt(g*r);
  togo = max(0, handover_range_m - range_m);
  lod = tan(entry_tilt_deg/57.29578);
  bank_fraction = if phase < 5.5 or vs < steer_speed_mps then 1
    else max(-1, min(1, 2*togo/(r*lod*log(1/max(0.002, 1 - min(0.999, (vi/vc)^2))))));
  t_down = max(4, (height_m - handover_height_m)/max(60, -vr));
  want_h = -6*(range_m - handover_range_m)/t_down^2 - (4*vg + 2*handover_ground_mps)/t_down;
  normal = dynamic_pressure_pa*area/mass_kg;
  have_h = -normal*vg/vs;
  tilt = if phase < 5.5 then 0 elseif vs > steer_speed_mps then entry_tilt_deg/57.29578
    else max(-steer_tilt_deg/57.29578, min(steer_tilt_deg/57.29578, (want_h - have_h)/max(0.5, normal)));
  dragf = if phase > 5.5 then normal*cos(tilt)^3 else 0;
  liftf = if phase > 5.5 then normal*cos(tilt)^2*sin(tilt)*bank_fraction else 0;
  // Lift is at right angles to the motion, up while the ship flies east.
  ar = thrust_n/mass_kg*(if phase < 1.5 then up_frac else 0) - dragf*vr/vs + liftf*vg/vs;
  ag = thrust_n/mass_kg*(if phase < 1.5 then sqrt(1 - up_frac^2) elseif phase > 4.5 then -1 else 1) - dragf*vg/vs + liftf*(-vr)/vs;
  der(r) = run*vr + ride*(pace*carrier_climb_mps + 20*(earth_radius_m + carrier_height_m + above_booster_m*cos(carrier_pitch_deg/57.29578) - r));
  der(arc) = run*vg/r + ride*(pace*carrier_ground_mps/earth_radius_m + 20*((carrier_range_m + above_booster_m*sin(carrier_pitch_deg/57.29578))/earth_radius_m - arc));
  der(vr) = run*(ar - g + vi^2/r) + ride*20*(carrier_climb_mps - vr);
  der(vg) = run*(ag - vr*(vg + 2*spin_rad_s*r)/r) + ride*20*(carrier_ground_mps - vg);
  load_factor = sqrt(ar^2 + ag^2)/9.80665;
  nose_cmd = if phase < 1.5 then asin(sqrt(1 - up_frac^2)) elseif phase < 4.5 and start_phase < 1.5 then 1.5708 elseif phase < 5.5 then -1.5708
    else 1.5708 - atan2(vg, -vr) + tilt*bank_fraction "Belly into the stream";
  der(nose) = run*max(-0.15, min(0.15, 0.8*(nose_cmd - nose))) + ride*20*(carrier_pitch_deg/57.29578 - nose);
  pitch_deg = nose*57.29578;
  clock_s = tau;
  climb_mps = vr;
  downrange_mps = vg;
  propellant_kg = propellant;
  phase_out = phase;
  cutoff_time_s = t_cut;
  entry_time_s = t_entry;
  transonic_time_s = t_sonic;
  handover_time_s = t_end;
  largest_load = g_top;
  largest_heating_w_m2 = q_top;
end ShipFlight;
