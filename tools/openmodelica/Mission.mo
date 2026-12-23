// The far flights with the start values that tools/build_scenes.py gives the scenes.

model Launch "Liftoff to the booster's handover, the ship riding along and then flying on"
  LaunchFlight booster;
  ShipFlight ship(start_phase = 0, start_clock_s = -3, start_height_m = 112.8, start_climb_mps = 0, start_ground_mps = 0, start_range_m = 0,
    released = booster.released, warp = booster.pace, carrier_clock_s = booster.clock_s, carrier_height_m = booster.height_m,
    carrier_range_m = booster.range_m, carrier_climb_mps = booster.climb_mps, carrier_ground_mps = booster.downrange_mps, carrier_pitch_deg = booster.pitch_deg);
end Launch;

model Orbit "The ship from the booster's catch to its orbit"
  ShipFlight ship(start_phase = 1, start_clock_s = 409, start_height_m = 136658, start_climb_mps = 119.6, start_ground_mps = 4857.2,
    start_range_m = 842754, propellant_start_kg = 451191);
end Orbit;

model Return "The ship from orbit to its landing scene"
  ShipFlight ship(start_phase = 4, start_clock_s = 77740, start_height_m = 276000, start_climb_mps = 0, start_ground_mps = 7304,
    start_range_m = -18.3e6, payload_kg = 0, propellant_start_kg = 33000);
end Return;
