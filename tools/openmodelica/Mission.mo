// The far flights with the start values that tools/build_scenes.py gives the scenes.

model Launch "Liftoff to the booster's handover, the ship riding along and then flying on"
  LaunchFlight booster;
  ShipFlight ship(start_clock_s = -3, start_x_m = 0, start_y_m = 112.8, start_z_m = 0, start_vx_mps = 0, start_vy_mps = 0, start_vz_mps = 0, start_phase = 0,
    released = booster.released, warp = booster.pace, carrier_clock_s = booster.clock_s,
    carrier_x_m = booster.place_x_m, carrier_vx_mps = booster.velocity_x_mps, carrier_nose_x = booster.nose_x, carrier_heading_x = booster.heading_x,
    carrier_y_m = booster.place_y_m, carrier_vy_mps = booster.velocity_y_mps, carrier_nose_y = booster.nose_y, carrier_heading_y = booster.heading_y,
    carrier_z_m = booster.place_z_m, carrier_vz_mps = booster.velocity_z_mps, carrier_nose_z = booster.nose_z, carrier_heading_z = booster.heading_z);
  // Picture only: the fog off the booster's tanks and the shape of its flame, as the launch scene wires them.
  TankFog fog(propellant_kg = booster.propellant_kg, air_pressure_pa = booster.air_pressure_pa, height_m = booster.height_m, speed_mps = booster.speed_mps, mach = booster.mach);
  EnginePlume plume(engines = booster.flame_engines, thrust_n = booster.flame_thrust_n, air_pressure_pa = booster.air_pressure_pa, ground_m = booster.height_m, nozzle_below_m = 27);
end Launch;

model Orbit "The ship from the booster's catch to its orbit"
  ShipFlight ship(start_clock_s = 389.008, start_x_m = 682473.4, start_y_m = 97791.1, start_z_m = 204823.3, start_vx_mps = 4092.886, start_vy_mps = -400.562, start_vz_mps = 1380.072, start_phase = 1, propellant_start_kg = 323988, start_engines = 6, start_thrust_n = 10321254.9);
end Orbit;

model Coast "The orbits between insertion and the deorbit burn"
  OrbitCoast ship(start_clock_s = 1576.4, start_momentum = 51466306369.38073, start_ex = 0.0003142746259328363, start_ey = 0.0005331254016132047, start_inclination_rad = 0.5327684225460806, start_node_rad = -2.140583315005358, start_angle_rad = -2.7117310124614367, propellant_start_kg = 32893);
end Coast;

model Return "The ship from orbit to its landing scene, and the tile at its hottest place"
  ShipFlight ship(start_clock_s = 77706.503, start_x_m = 946642.8, start_y_m = -12930047.2, start_z_m = 541875.3, start_vx_mps = -7246.307, start_vy_mps = -1050.844, start_vz_mps = -149.029, start_phase = 4, payload_kg = 0, propellant_start_kg = 32893);
  HeatShield shield(heating_w_m2 = ship.heating_w_m2, pace = ship.pace);
end Return;
