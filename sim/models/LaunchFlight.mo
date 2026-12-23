model LaunchFlight
  "Liftoff to booster return: the stack climbs, stages, and the booster flies back to the start of its landing. Point mass over a round, turning Earth"
  // The flight stays in one vertical plane through the pad. Angles are measured
  // from the vertical, positive downrange (east). All rates are multiplied by
  // `warp`, so mission time can run faster than the simulation.
  parameter Real booster_dry_kg = 300000 "Booster without propellant (kg)";
  parameter Real booster_propellant_kg = 3650000 "Booster propellant at liftoff (kg)";
  parameter Real ship_mass_kg = 1667000 "Ship with propellant and payload (kg)";
  parameter Real engine_vacuum_n = 2697000 "Thrust of one engine in vacuum (N)";
  parameter Real engine_sea_level_n = 2452000 "Thrust of one engine at sea level (N)";
  parameter Real isp_vacuum_s = 350 "Specific impulse in vacuum (s)";
  parameter Real ascent_throttle = 0.9225 "Throttle on the way up, outside the bucket";
  parameter Real bucket_throttle = 0.75 "Throttle around the largest dynamic pressure";
  parameter Real bucket_start_s = 50;
  parameter Real bucket_end_s = 68;
  parameter Real pitch_start_s = 10 "End of the vertical climb (s)";
  parameter Real pitch_rate_dps = 0.55 "Turn downrange (deg/s)";
  parameter Real pitch_max_deg = 62 "Largest angle from vertical before staging (deg)";
  parameter Real meco_s = 139 "Main engine cutoff (s)";
  parameter Real staging_s = 141 "Separation (s)";
  parameter Real boostback_s = 146 "Boostback start (s)";
  parameter Real boostback_engines = 33;
  parameter Real boostback_throttle = 0.4;
  parameter Real boostback_angle_deg = -90 "Thrust direction during boostback, from vertical (deg)";
  parameter Real range_bias_m = -2500 "Predicted miss, vacuum, at which boostback stops (m)";
  parameter Real handover_height_m = 4000 "Centre of mass above the pad at handover to the landing scene (m)";
  parameter Real handover_range_m = 25 "Range east of the pad at handover (m)";
  parameter Real pad_height_m = 45.5 "Booster's reference point above the ground on the pad (m)";
  parameter Real hold_s = 3 "Seconds shown on the pad before liftoff";
  parameter Real area_m2 = 63.6 "Frontal area (m2)";
  parameter Real fall_drag = 1.88 "Drag of the falling booster over the straight engines-first value: it flies at an angle, with grid fins out";
  parameter Real lift_fraction = 0.35 "Largest side force of the falling booster as a part of its drag";
  parameter Real earth_radius_m = 6373900 "Earth radius at the pad (m)";
  parameter Real mu = 3.986004418e14;
  parameter Real spin_rad_s = 6.5e-5 "Earth's turn seen in the flight plane: 7.292e-5 x cos(latitude) (rad/s)";
  input Real warp = 0 "Mission seconds per simulated second; 0: faster while little happens";
  output Real clock_s "Time since liftoff (s)";
  output Real released "1 once the ship is let go";
  output Real pace "Mission seconds per simulated second";
  output Real height_m "Height of the booster's reference point, its landing centre of mass, above the pad's ground (m)";
  output Real range_m "Distance downrange of the pad over the ground (m)";
  output Real climb_mps;
  output Real downrange_mps "Speed over the ground, east (m/s)";
  output Real speed_mps "Speed relative to the air (m/s)";
  output Real mach;
  output Real dynamic_pressure_pa;
  output Real thrust_n;
  output Real throttle_out;
  output Real engines_lit;
  output Real mass_kg;
  output Real propellant_kg;
  output Real load_factor "Acceleration without gravity (g)";
  output Real pitch_deg "Nose from vertical, positive downrange (deg)";
  output Real phase_out "0 pad, 1 ascent, 2 staging, 3 boostback, 4 coast and fall, 5 handover";
  output Real predicted_miss_m;
  output Real largest_q_pa;
  output Real largest_q_time_s;
  output Real staging_height_m;
  output Real staging_climb_mps;
  output Real staging_downrange_mps;
  output Real staging_range_m;
  output Real boostback_end_s;
  output Real highest_m "Highest point of the booster (m)";
  output Real handover_time_s;
  Real tau(start=0, fixed=true) "Mission time (s)";
  Real r(start=earth_radius_m + pad_height_m, fixed=true);
  Real arc(start=0, fixed=true) "Angle over the turning Earth (rad)";
  Real vr(start=0, fixed=true);
  Real vg(start=0, fixed=true) "Eastward speed relative to the turning Earth (m/s)";
  Real propellant(start=booster_propellant_kg, fixed=true);
  Real nose(start=0, fixed=true) "Nose from vertical (rad)";
  discrete Real phase(start=0, fixed=true);
  discrete Real q_top(start=0, fixed=true);
  discrete Real q_time(start=0, fixed=true);
  discrete Real h_top(start=0, fixed=true);
  discrete Real s_h(start=0, fixed=true);
  discrete Real s_vr(start=0, fixed=true);
  discrete Real s_vg(start=0, fixed=true);
  discrete Real s_x(start=0, fixed=true);
  discrete Real bb_end(start=0, fixed=true);
  discrete Real end_time(start=0, fixed=true);
protected
  Real ha, temperature_k, pressure_pa, density_kgm3;
  Real g, run, on, n, burn_kgs, drag, cd, cd_up, cd_down, axial;
  Real ar, ag, side, t_fall, t_go, want, nose_cmd, vs, lift;
algorithm
  when sample(0, 1/60) then
    phase := if pre(phase) < 0.5 then (if time >= hold_s then 1 else 0)
      elseif pre(phase) < 1.5 then (if tau >= staging_s then 2 else 1)
      elseif pre(phase) < 2.5 then (if tau >= boostback_s then 3 else 2)
      elseif pre(phase) < 3.5 then (if predicted_miss_m <= range_bias_m or propellant < 1000 then 4 else 3)
      elseif pre(phase) < 4.5 then (if height_m <= handover_height_m and vr < 0 then 5 else 4)
      else 5;
    q_top := if phase < 1.5 and dynamic_pressure_pa > pre(q_top) then dynamic_pressure_pa else pre(q_top);
    q_time := if q_top > pre(q_top) then tau else pre(q_time);
    h_top := max(pre(h_top), height_m);
    s_h := if phase > 1.5 and pre(phase) < 1.5 then height_m else pre(s_h);
    s_vr := if phase > 1.5 and pre(phase) < 1.5 then vr else pre(s_vr);
    s_vg := if phase > 1.5 and pre(phase) < 1.5 then vg else pre(s_vg);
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
  // Nose first (stack) and engines first (booster).
  cd_up = if mach < 0.8 then 0.3 elseif mach < 1.2 then 0.3 + 0.625*(mach - 0.8) elseif mach < 4 then 0.55 - 0.09*(mach - 1.2) else 0.3;
  cd_down = if mach < 0.6 then 0.55 elseif mach < 0.8 then 0.55 + 1.5*(mach - 0.6) elseif mach < 1.25 then 0.85 + 1.378*(mach - 0.8) elseif mach < 5 then 1.47 - 0.04*(mach - 1.25) else 1.32;
  cd = if phase < 1.5 or vr > 0 then cd_up else cd_down;
  drag = dynamic_pressure_pa*area_m2*cd*(if phase > 3.5 and vr < 0 then fall_drag else 1);
  // Engines
  on = if phase > 0.5 and phase < 1.5 and tau < meco_s then 1 elseif phase > 0.5 and phase < 1.5 then 1 elseif phase > 2.5 and phase < 3.5 then 1 else 0;
  n = if phase < 1.5 and tau < meco_s then 33 elseif phase < 1.5 then 5 else boostback_engines "Five inner engines stay lit for hot staging";
  throttle_out = on*(if phase > 1.5 then boostback_throttle elseif tau >= meco_s then 0.5 elseif tau > bucket_start_s and tau < bucket_end_s then bucket_throttle else ascent_throttle);
  engines_lit = on*n;
  axial = engine_vacuum_n - (engine_vacuum_n - engine_sea_level_n)*pressure_pa/101325;
  thrust_n = n*throttle_out*axial;
  burn_kgs = n*throttle_out*engine_vacuum_n/(isp_vacuum_s*9.80665);
  der(propellant) = -run*burn_kgs;
  mass_kg = booster_dry_kg + propellant + (if phase < 1.5 then ship_mass_kg else 0);
  // Steering
  want = if phase < 1.5 then min(pitch_max_deg, max(0, pitch_rate_dps*(tau - pitch_start_s)))
    elseif phase < 3.5 then boostback_angle_deg else 57.29578*atan2(-vg, max(1, -vr));
  nose_cmd = want/57.29578;
  der(nose) = run*max(-0.3, min(0.3, 0.8*(nose_cmd - nose)));
  g = mu/r^2;
  // Where the booster would come down, seen from the handover height without air.
  t_fall = (vr + sqrt(max(0, vr^2 + 2*(g - (vg + spin_rad_s*r)^2/r)*max(0, height_m - handover_height_m))))/(g - (vg + spin_rad_s*r)^2/r);
  predicted_miss_m = range_m + vg*t_fall - handover_range_m;
  // Grid fins and body lift trim the fall towards the pad.
  lift = lift_fraction*drag/mass_kg;
  t_go = max(3, (height_m - handover_height_m)/max(50, -vr));
  side = if phase > 3.5 and vr < 0 then max(-lift, min(lift, -6*(range_m - handover_range_m)/t_go^2 - 4*vg/t_go)) else 0;
  ar = (thrust_n*cos(nose) - drag*vr/vs)/mass_kg;
  ag = (thrust_n*sin(nose) - drag*vg/vs)/mass_kg + side;
  der(r) = run*vr;
  der(arc) = run*vg/r;
  der(vr) = run*(ar - g + (vg + spin_rad_s*r)^2/r);
  der(vg) = run*(ag - vr*(vg + 2*spin_rad_s*r)/r);
  load_factor = sqrt(ar^2 + ag^2)/9.80665;
  clock_s = if phase < 0.5 then min(0, time - hold_s) else tau;
  climb_mps = vr;
  downrange_mps = vg;
  propellant_kg = propellant;
  pitch_deg = nose*57.29578;
  phase_out = phase;
  released = if phase > 1.5 then 1 else 0;
  largest_q_pa = q_top;
  largest_q_time_s = q_time;
  staging_height_m = s_h;
  staging_climb_mps = s_vr;
  staging_downrange_mps = s_vg;
  staging_range_m = s_x;
  boostback_end_s = bb_end;
  highest_m = h_top;
  handover_time_s = end_time;
end LaunchFlight;
