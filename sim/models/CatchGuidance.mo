model CatchGuidance
  "Guidance, sequencing and autopilot from the last kilometres down to the tower arms, for the booster (engines first) and the ship (belly first, then the flip)"
  // World axes with the origin on the ground under the launch mount: X east, Y up,
  // Z south. Body +Y is the nose. All heights are of the centre of mass.
  parameter Real belly_first = 0 "1: starts belly down and flips (ship)";
  parameter Real rail_height_m = 118 "Height of the unloaded rails (m)";
  parameter Real pin_height_m = 35 "Catch points above the centre of mass (m)";
  parameter Real engines_a = 13 "Engines in the first part of the landing burn";
  parameter Real engines_b = 5 "Engines in the second part";
  parameter Real engines_c = 3 "Engines in the last part";
  parameter Real decel_a = 42 "Net deceleration of the first part (m/s2)";
  parameter Real decel_b = 8 "Net deceleration of the second part (m/s2)";
  parameter Real decel_c = 1.3 "Net deceleration of the last part (m/s2)";
  parameter Real speed_b = 60 "Speed at which the second part begins (m/s)";
  parameter Real speed_c = 15 "Speed at which the last part begins (m/s)";
  parameter Real touch_speed = 0.8 "Speed at which the catch points meet the rails (m/s)";
  parameter Real ignition_lead_s = 0.45 "Allowance for engine start (s)";
  parameter Real ignition_height_m = 0 "Ship: height above the catch at which the burn starts; 0 lets the speed profile decide (m)";
  parameter Real thrust_sl_n = 2452000 "Sea-level thrust of one engine (N)";
  parameter Real min_throttle = 0.4 "Lowest throttle";
  parameter Real engine_arm_m = 25 "Gimbal plane below the centre of mass (m)";
  parameter Real slide_ratio = 0.10 "Approach slope: metres south of the catch per metre of height";
  parameter Real slide_max_m = 60 "Largest distance south of the catch to aim for (m)";
  parameter Real lateral_frequency = 0.28 "Bandwidth of the position loop; attitude_frequency/6 puts all four poles together (rad/s)";
  parameter Real lateral_damping = 0.82 "Damping ratio of the position loop";
  parameter Real slope_feed_max = 10 "Largest vertical deceleration fed into the approach slope (m/s2)";
  parameter Real lateral_decel = 1.5 "Sideways deceleration the approach speed is planned for (m/s2)";
  parameter Real percussion_m = 17.6 "Centre of percussion of the engines above the centre of mass: gyration^2/engine arm (m)";
  parameter Real belly_drift_mps = 0 "Ship: southward drift held before the flip, against the push of the flip (m/s)";
  parameter Real flip_throttle = 0.5 "Throttle while the ship is far from upright";
  parameter Real flip_surfaces = 1 "Ship: largest travel of the flaps that helps the engines through the flip";
  parameter Real max_tilt_rad = 0.20 "Largest tilt from vertical under power (rad)";
  parameter Real attitude_frequency = 1.7 "Bandwidth of the attitude loop (rad/s)";
  parameter Real attitude_damping = 0.82 "Damping ratio of the attitude loop";
  parameter Real close_height_m = 28 "Height above the catch at which the arms are told to close (m)";
  constant Real g = 9.80665;
  input Real position_x = 0;
  input Real position_y = 4000;
  input Real position_z = 0;
  input Real velocity_x = 0;
  input Real velocity_y = -400;
  input Real velocity_z = 0;
  input Real quat_w = 1;
  input Real quat_x = 0;
  input Real quat_y = 0;
  input Real quat_z = 0;
  input Real rate_x = 0;
  input Real rate_y = 0;
  input Real rate_z = 0;
  input Real mass_kg = 375000;
  input Real inertia_long_kgm2 = 1.6e8;
  input Real thrust_n = 0;
  input Real engines_lit = 0;
  input Real failed_engines = 0 "Engines known not to light";
  input Real air_force_x_n = 0;
  input Real air_force_y_n = 0;
  input Real air_force_z_n = 0;
  input Real rail_load_n = 0;
  input Real surface_authority_nm = 1e7 "Largest torque of the control surfaces (N.m)";
  output Real engines_cmd;
  output Real throttle_cmd;
  output Real gimbal_x_cmd;
  output Real gimbal_z_cmd;
  output Real roll_cmd;
  output Real surface_x_cmd;
  output Real surface_z_cmd;
  output Real surface_roll_cmd "Roll demand on the surfaces, before the burn";
  output Real close_cmd;
  output Real phase_out "0 descent, 1 to 3 the parts of the landing burn, 4 engines off on the arms";
  output Real height_to_catch_m "Height above the catch position (m)";
  output Real speed_reference_mps;
  output Real miss_m "Distance from the catch axis (m)";
  output Real tilt_deg "Nose from vertical (deg)";
  output Real burn_time_s "Time since the landing burn began (s)";
  output Real burn_start_height_m "Height above the catch when the burn began (m)";
  output Real burn_start_speed_mps;
  output Real catch_speed_mps "Descent speed when the rails took a quarter of the weight (m/s)";
  output Real catch_time_s "Landing burn start to engine cutoff (s)";
  discrete Real phase(start=0, fixed=true);
  discrete Real start_time(start=0, fixed=true);
  discrete Real start_height(start=0, fixed=true);
  discrete Real start_speed(start=0, fixed=true);
  discrete Real touch_down(start=0, fixed=true);
  discrete Real stop_time(start=0, fixed=true);
protected
  Real h, hb, hc, vv "Height to the catch, profile corners, descent speed";
  Real h_lead;
  Real nx, ny, nz, bx, by, bz, cx, cy, cz "Body axes Y, X and Z in the world";
  Real zt "Aim south of the catch";
  Real slope, vzt;
  Real sx, sz, svx, svz, sd, sv "Offset and speed of the centre of percussion from the aim, distance, planned speed";
  Real ax_cmd, az_cmd, ay_cmd, lat, lat_max, scale;
  Real fy "Upward thrust asked for (N)";
  Real fd "Upward thrust to expect: the engines cannot throttle down to every demand (N)";
  Real fx_n, fz_n "Sideways thrust asked for (N)";
  Real n_c "Engines wanted in the last part";
  Real dx, dy, dz, dn "Wanted nose direction";
  Real belly_pitch;
  Real burning;
  Real ex, ey, ez "n x d";
  Real tx, ty, tz "Torque demand, world (N.m)";
  Real tbx, tbz "Torque demand, body (N.m)";
  Real wn "Rate about the nose";
  Real roll_error;
  Real leverage "Torque per radian of gimbal (N.m)";
  Real n_b "Engines of the second part";
  Real upright;
  Real gain;
algorithm
  when sample(0, 1/60) then
    phase := if pre(phase) < 0.5 and ((ignition_height_m > 0 and h < ignition_height_m)
        or (ignition_height_m <= 0 and vv^2 >= speed_b^2 + 2*decel_a*max(0, h_lead - hb))) then 1
      elseif pre(phase) > 0.5 and pre(phase) < 1.5 and vv < speed_b and ny > 0.85 then 2
      elseif pre(phase) > 1.5 and pre(phase) < 2.5 and vv < speed_c then 3
      elseif pre(phase) > 1.5 and pre(phase) < 3.5 and rail_load_n > 0.25*mass_kg*g then 4
      else pre(phase);
    start_time := if pre(phase) < 0.5 and phase > 0.5 then time else pre(start_time);
    start_height := if pre(phase) < 0.5 and phase > 0.5 then h else pre(start_height);
    start_speed := if pre(phase) < 0.5 and phase > 0.5 then vv else pre(start_speed);
    touch_down := if pre(phase) < 3.5 and phase > 3.5 then vv else pre(touch_down);
    stop_time := if pre(phase) < 3.5 and phase > 3.5 then time else pre(stop_time);
  end when;
equation
  h = position_y - (rail_height_m - pin_height_m);
  vv = -velocity_y;
  hc = (speed_c^2 - touch_speed^2)/(2*decel_c);
  hb = hc + (speed_b^2 - speed_c^2)/(2*decel_b);
  h_lead = h - vv*ignition_lead_s;
  speed_reference_mps = if h > hb then sqrt(speed_b^2 + 2*decel_a*(h - hb))
    elseif h > hc then sqrt(speed_c^2 + 2*decel_b*(h - hc))
    else sqrt(touch_speed^2 + 2*decel_c*max(0, h));
  nx = 2*(quat_x*quat_y - quat_w*quat_z);
  ny = 1 - 2*(quat_x^2 + quat_z^2);
  nz = 2*(quat_y*quat_z + quat_w*quat_x);
  bx = 1 - 2*(quat_y^2 + quat_z^2);
  by = 2*(quat_x*quat_y + quat_w*quat_z);
  bz = 2*(quat_x*quat_z - quat_w*quat_y);
  cx = 2*(quat_x*quat_z + quat_w*quat_y);
  cy = 2*(quat_y*quat_z - quat_w*quat_x);
  cz = 1 - 2*(quat_x^2 + quat_y^2);
  burning = if phase > 0.5 and phase < 3.5 then 1 else 0;
  upright = if ny > 0.7 then 1 else 0;
  // Slide in from the south along the open arms, straight down at the end.
  zt = min(slide_max_m, slide_ratio*max(0, h - 5));
  slope = if h > 5 and slide_ratio*(h - 5) < slide_max_m then slide_ratio else 0;
  vzt = slope*velocity_y;
  // The engines push the centre of percussion straight along the nose, so steering
  // that point is free of the tail-wag that steering the centre of mass has.
  sx = position_x + percussion_m*nx;
  sz = position_z + percussion_m*nz - zt;
  svx = velocity_x + percussion_m*(rate_y*nz - rate_z*ny);
  svz = velocity_z + percussion_m*(rate_x*ny - rate_y*nx) - vzt;
  sd = sqrt(sx^2 + sz^2 + 1e-6);
  sv = min(lateral_frequency/(2*lateral_damping)*sd, sqrt(2*lateral_decel*sd));
  ax_cmd = 2*lateral_damping*lateral_frequency*(-sv*sx/sd - svx);
  az_cmd = 2*lateral_damping*lateral_frequency*(-sv*sz/sd - svz)
    + slope*min(ay_cmd, slope_feed_max) "The aim point slows down along the slope with the vehicle";
  // The planned deceleration belongs to the planned speed: a vehicle that comes slower needs less of it, by the
  // square of its speed. Fed in full, it would hold a slow vehicle hovering just above the rails.
  ay_cmd = (if h > hb then decel_a elseif h > hc then decel_b else decel_c)
    *(if h > 0 then 1 else 0)*min(1, (max(0, vv)/max(0.5, speed_reference_mps))^2) + 1.2*(vv - speed_reference_mps);
  fy = max(0.2*mass_kg*g, mass_kg*(g + ay_cmd) - air_force_y_n);
  // The tilt follows from the thrust there is. Taken from the demand alone, every
  // sideways correction of a light vehicle at lowest throttle would be too strong.
  fd = if upright > 0.5 then max(fy, thrust_n*ny) else fy;
  fx_n = ax_cmd*mass_kg - air_force_x_n;
  fz_n = az_cmd*mass_kg - air_force_z_n;
  lat = sqrt(fx_n^2 + fz_n^2 + 1);
  lat_max = tan(max_tilt_rad)*fd;
  scale = min(1, lat_max/lat);
  belly_pitch = max(-0.2, min(0.2, 0.05*(belly_drift_mps - velocity_z)));
  dn = sqrt((fx_n*scale)^2 + fd^2 + (fz_n*scale)^2 + 1);
  // Before the burn the booster points engines into the motion; the ship lies flat.
  dx = if burning > 0.5 then fx_n*scale/dn elseif phase > 3.5 then 0
    elseif belly_first > 0.5 then 0 else -velocity_x/sqrt(velocity_x^2 + velocity_y^2 + velocity_z^2 + 1);
  dy = if burning > 0.5 then fd/dn elseif phase > 3.5 then 1
    elseif belly_first > 0.5 then sin(belly_pitch) else -velocity_y/sqrt(velocity_x^2 + velocity_y^2 + velocity_z^2 + 1);
  dz = if burning > 0.5 then fz_n*scale/dn elseif phase > 3.5 then 0
    elseif belly_first > 0.5 then -cos(belly_pitch) else -velocity_z/sqrt(velocity_x^2 + velocity_y^2 + velocity_z^2 + 1);
  ex = ny*dz - nz*dy;
  ey = nz*dx - nx*dz;
  ez = nx*dy - ny*dx;
  wn = rate_x*nx + rate_y*ny + rate_z*nz;
  gain = inertia_long_kgm2*attitude_frequency;
  tx = gain*(attitude_frequency*ex - 2*attitude_damping*(rate_x - wn*nx));
  ty = gain*(attitude_frequency*ey - 2*attitude_damping*(rate_y - wn*ny));
  tz = gain*(attitude_frequency*ez - 2*attitude_damping*(rate_z - wn*nz));
  tbx = tx*bx + ty*by + tz*bz;
  tbz = tx*cx + ty*cy + tz*cz;
  leverage = engine_arm_m*max(thrust_n, 0.3*thrust_sl_n);
  gimbal_x_cmd = if burning > 0.5 then max(-0.5, min(0.5, tbz/leverage)) else 0;
  gimbal_z_cmd = if burning > 0.5 then max(-0.5, min(0.5, -tbx/leverage)) else 0;
  // The ship's flaps help the engines through the flip: the front ones spread and the rear ones fold away, until it is upright.
  surface_x_cmd = if phase < 0.5 then max(-1, min(1, tx/max(1e4, surface_authority_nm)))
    elseif belly_first > 0.5 and burning > 0.5 and upright < 0.5 then max(-flip_surfaces, min(flip_surfaces, tx/max(1e4, surface_authority_nm))) else 0;
  surface_z_cmd = if phase < 0.5 then max(-1, min(1, tz/max(1e4, surface_authority_nm))) else 0;
  // Roll: keep body +X, the side of a catch point, over the east arm.
  roll_error = ny*(-bz) + nz*by;
  roll_cmd = if phase > 3.5 then 0 else max(-1, min(1, 4*(-roll_error) - 6*wn));
  // The last part burns two engines when three cannot throttle below the weight.
  n_c = if engines_c > 2.5 and 3*min_throttle*thrust_sl_n > 0.97*mass_kg*g then 2 else engines_c;
  // The ship's second part burns one engine instead of two when two at lowest throttle push more than its profile asks.
  n_b = if engines_b > 1.5 and engines_b < 2.5 and engines_b*min_throttle*thrust_sl_n > mass_kg*(g + decel_b) then engines_b - 1 else engines_b;
  engines_cmd = if phase < 0.5 or phase > 3.5 then 0 elseif phase < 1.5 then engines_a
    elseif phase < 2.5 then n_b + (if engines_b > engines_c + 1 then failed_engines else 0)
    else min(max(3, engines_c), n_c + failed_engines);
  throttle_cmd = if burning < 0.5 then min_throttle elseif upright < 0.5 then flip_throttle
    else fy/max(0.7, ny)/(thrust_sl_n*max(1, if phase < 1.5 then engines_a - failed_engines elseif phase < 2.5 then n_b else engines_lit));
  surface_roll_cmd = if phase < 0.5 then roll_cmd else 0;
  close_cmd = if h < close_height_m then 1 else 0;
  phase_out = phase;
  height_to_catch_m = h;
  miss_m = sqrt(position_x^2 + position_z^2 + 1e-9);
  tilt_deg = 57.29578*acos(max(-1, min(1, ny)));
  burn_time_s = if phase < 0.5 then 0 elseif phase < 3.5 then time - start_time else stop_time - start_time;
  burn_start_height_m = start_height;
  burn_start_speed_mps = start_speed;
  catch_speed_mps = touch_down;
  catch_time_s = stop_time - start_time;
end CatchGuidance;
