model Flight "A vehicle with its own six-degree-of-freedom body: the four models of sim/models in closed loop, without LunCoSim"
  parameter Real x0 = 25, y0 = 4000, z0 = 110, vx0 = -2, vy0 = -390, vz0 = -5;
  parameter Real pitch0 = 0 "Initial rotation about X (rad)";
  parameter Real failed = 0, wind_east = 0, wind_south = 0;
  LandingEngines engines(
    engines_cmd = guidance.engines_cmd,
    throttle_cmd = guidance.throttle_cmd,
    gimbal_x_cmd = guidance.gimbal_x_cmd,
    gimbal_z_cmd = guidance.gimbal_z_cmd,
    roll_cmd = guidance.roll_cmd,
    failed_engines = failed);
  StageAero aero(
    quat_w = q[1],
    quat_x = q[2],
    quat_y = q[3],
    quat_z = q[4],
    height_m = p[2],
    velocity_x = v[1],
    velocity_y = v[2],
    velocity_z = v[3],
    rate_x = w[1],
    rate_y = w[2],
    rate_z = w[3],
    wind_x = wind_east,
    wind_z = wind_south,
    pitch_x_cmd = guidance.surface_x_cmd,
    pitch_z_cmd = guidance.surface_z_cmd,
    roll_cmd = if guidance.phase < 0.5 then guidance.roll_cmd else 0);
  CatchArms arms(
    quat_w = q[1],
    quat_x = q[2],
    quat_y = q[3],
    quat_z = q[4],
    position_x = p[1],
    position_y = p[2],
    position_z = p[3],
    velocity_x = v[1],
    velocity_y = v[2],
    velocity_z = v[3],
    rate_x = w[1],
    rate_y = w[2],
    rate_z = w[3],
    close_cmd = guidance.close_cmd);
  CatchGuidance guidance(
    quat_w = q[1],
    quat_x = q[2],
    quat_y = q[3],
    quat_z = q[4],
    position_x = p[1],
    position_y = p[2],
    position_z = p[3],
    velocity_x = v[1],
    velocity_y = v[2],
    velocity_z = v[3],
    rate_x = w[1],
    rate_y = w[2],
    rate_z = w[3],
    mass_kg = engines.mass_kg,
    inertia_long_kgm2 = engines.inertia_long_kgm2,
    thrust_n = engines.thrust_n,
    engines_lit = engines.engines_lit,
    failed_engines = failed,
    air_force_x_n = aero.force_x_n,
    air_force_y_n = aero.force_y_n,
    air_force_z_n = aero.force_z_n,
    rail_load_n = arms.load_n,
    surface_authority_nm = aero.surface_authority_nm);
  Real p[3](start={x0, y0, z0}, each fixed=true), v[3](start={vx0, vy0, vz0}, each fixed=true);
  Real q[4](start={cos(pitch0/2), sin(pitch0/2), 0, 0}, each fixed=true) "w x y z";
  Real L[3](each start=0, each fixed=true) "Angular momentum";
  Real w[3], n[3], bx[3], bz[3], F[3], T[3], Lp, qn;
equation
  qn = q*q;
  n = {2*(q[2]*q[3] - q[1]*q[4]), 1 - 2*(q[2]^2 + q[4]^2), 2*(q[3]*q[4] + q[1]*q[2])};
  bx = {1 - 2*(q[3]^2 + q[4]^2), 2*(q[2]*q[3] + q[1]*q[4]), 2*(q[2]*q[4] - q[1]*q[3])};
  bz = {2*(q[2]*q[4] + q[1]*q[3]), 2*(q[3]*q[4] - q[1]*q[2]), 1 - 2*(q[2]^2 + q[3]^2)};
  Lp = L*n;
  w = (L - Lp*n)/engines.inertia_long_kgm2 + Lp*n/engines.inertia_roll_kgm2;
  F = engines.force_x_n*bx + engines.force_y_n*n + engines.force_z_n*bz
    + {aero.force_x_n, aero.force_y_n, aero.force_z_n} + {arms.force_x_n, arms.force_y_n, arms.force_z_n};
  T = engines.torque_x_nm*bx + engines.torque_y_nm*n + engines.torque_z_nm*bz
    + {aero.torque_x_nm, aero.torque_y_nm, aero.torque_z_nm} + {arms.torque_x_nm, arms.torque_y_nm, arms.torque_z_nm};
  der(p) = v;
  der(v) = F/engines.mass_kg - {0, 9.80665, 0};
  der(L) = T;
  der(q[1]) = -0.5*(w[1]*q[2] + w[2]*q[3] + w[3]*q[4]) + (1 - qn)*q[1];
  der(q[2]) = 0.5*(w[1]*q[1] + w[2]*q[4] - w[3]*q[3]) + (1 - qn)*q[2];
  der(q[3]) = 0.5*(w[2]*q[1] + w[3]*q[2] - w[1]*q[4]) + (1 - qn)*q[3];
  der(q[4]) = 0.5*(w[3]*q[1] + w[1]*q[3] - w[2]*q[2]) + (1 - qn)*q[4];
end Flight;

model Booster "Super Heavy Booster 23, one centre engine out"
  extends Flight(failed = 1);
end Booster;

model Ship "Ship 43: belly first, flip, catch"
  extends Flight(x0 = 6, y0 = 1700, z0 = -90, vx0 = 0, vy0 = -90, vz0 = 15, pitch0 = -1.5707963,
    engines(dry_mass_kg = 126000, initial_propellant_kg = 30000, engine_arm_m = 20, gyration_long_m = 14.5, gyration_roll_m = 4, roll_arm_m = 1.0),
    aero(length_m = 52.1, surface_area_m2 = 90, axial_scale = 0.5, pressure_centre_m = 0, control_area_m2 = 40, control_arm_m = 18, control_axial = 0),
    arms(base_below_m = 21, pin_height_m = 18.5, pin_reach_m = 5.0, rail_stiffness = 3e6, rail_damping = 6e5),
    guidance(belly_first = 1, pin_height_m = 18.5, engine_arm_m = 20, engines_a = 3, engines_b = 2, engines_c = 1,
      decel_a = 13, decel_b = 4.3, decel_c = 1.7, speed_b = 32.6, speed_c = 2.5, ignition_height_m = 660,
      lateral_frequency = 0.5, lateral_decel = 3.0, percussion_m = 10.5, belly_drift_mps = 15,
      max_tilt_rad = 0.6, attitude_frequency = 2.5, close_height_m = 45));
end Ship;
