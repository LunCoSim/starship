// The far flights with the start values that tools/build_scenes.py gives the scenes.

model Launch "Liftoff to the booster's handover, the ship riding along and then flying on"
  LaunchFlight booster;
  ShipFlight ship(start_clock_s = -3, start_x_m = 0, start_y_m = 112.8, start_z_m = 0, start_vx_mps = 0, start_vy_mps = 0, start_vz_mps = 0, start_phase = 0,
    released = booster.released, warp = booster.pace, carrier_clock_s = booster.clock_s,
    carrier_x_m = booster.place_x_m, carrier_vx_mps = booster.velocity_x_mps, carrier_nose_x = booster.nose_x, carrier_heading_x = booster.heading_x,
    carrier_y_m = booster.place_y_m, carrier_vy_mps = booster.velocity_y_mps, carrier_nose_y = booster.nose_y, carrier_heading_y = booster.heading_y,
    carrier_z_m = booster.place_z_m, carrier_vz_mps = booster.velocity_z_mps, carrier_nose_z = booster.nose_z, carrier_heading_z = booster.heading_z);
  // The booster's hull is held to the path by its own autopilot; sim/scripts/sequence.rhai chooses with what, here by the same rules.
  LunCo.Aerodynamics.Gusts gusts(strength_mps = 6, airspeed = booster.speed_mps);
  BoosterPilot pilot(mass_kg = booster.mass_kg, thrust_n = booster.thrust_n, engines = booster.engines_lit, dynamic_pressure = booster.dynamic_pressure_pa, airspeed = booster.speed_mps, pace = booster.pace,
    velocity_x = booster.velocity_x_mps, velocity_y = booster.velocity_y_mps, velocity_z = booster.velocity_z_mps,
    nose_x = booster.nose_x, nose_y = booster.nose_y, nose_z = booster.nose_z, back_x = booster.back_x, back_y = booster.back_y, back_z = booster.back_z,
    gust_x = gusts.gust_x, gust_y = gusts.gust_y, gust_z = gusts.gust_z,
    engines_on = if booster.phase_out < 3.5 then 1 else 0, jets_on = if booster.phase_out > 1.5 then 1 else 0, fins_on = if booster.phase_out > 3.5 then 1 else 0);
  // Picture only: the fog off the booster's tanks and the shape of its flame, as the launch scene wires them.
  FogAir damp(propellant_kg = booster.propellant_kg, height_m = booster.height_m);
  LunCo.Effects.ColdWallFog fog(wetted = damp.wetted, air_k = damp.air_k, air_pressure_pa = booster.air_pressure_pa, speed = booster.speed_mps, wind_x = -3, wind_z = 2);
  LunCo.Propulsion.ClusterPlume plume(engine_vacuum_n = 2600600, engine_sea_level_n = 2452000, chamber_pa = 3.5e7, exit_mach = 4.133, nozzle_m = 0.65,
    engines = booster.engines_lit, thrust_n = booster.thrust_n, air_pressure_pa = booster.air_pressure_pa, stream_pa = booster.dynamic_pressure_pa, ground_m = booster.height_m, nozzle_below_m = 27);
end Launch;

model Orbit "The ship from the booster's catch to its orbit"
  ShipFlight ship(start_clock_s = 389.008, start_x_m = 685200.0, start_y_m = 97294.9, start_z_m = 211059.5, start_vx_mps = 4131.830, start_vy_mps = -405.192, start_vz_mps = 1302.420, start_phase = 1, propellant_start_kg = 322561, start_engines = 6, start_thrust_n = 10253192.2);
end Orbit;

model Coast "The orbits between insertion and the deorbit burn"
  OrbitCoast ship(start_clock_s = 1568.501, start_momentum = 51467130004.488335, start_ex = 0.00016790348754863155, start_ey = 0.0004580041787517119, start_inclination_rad = 0.5327501677250173, start_node_rad = -2.1405288261050264, start_angle_rad = -2.7201386426096836, propellant_start_kg = 32892);
end Coast;

model Return "The ship from orbit to its landing scene, and the tile at its hottest place"
  ShipFlight ship(start_clock_s = 77706.519, start_x_m = 962518.9, start_y_m = -12927152.9, start_z_m = 542039.1, start_vx_mps = -7244.455, start_vy_mps = -1069.294, start_vz_mps = -146.719, start_phase = 4, payload_kg = 0, propellant_start_kg = 32892);
  ReentryAir wind(speed_mps = ship.speed_mps, dynamic_pressure_pa = ship.dynamic_pressure_pa, velocity_x_mps = ship.velocity_x_mps, velocity_y_mps = ship.velocity_y_mps, velocity_z_mps = ship.velocity_z_mps,
    nose_x = ship.nose_x, nose_y = ship.nose_y, nose_z = ship.nose_z, back_x = ship.back_x, back_y = ship.back_y, back_z = ship.back_z);
  LunCo.Effects.EntryShockLayer air(density = wind.density_kgm3, velocity_x = wind.across_mps, velocity_y = wind.nose_mps, velocity_z = wind.back_mps);
  LunCo.Effects.HeatShieldTile shield(heating_w_m2 = air.heating_w_m2, pace = ship.pace);
end Return;
