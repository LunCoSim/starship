model LandingEngines "The Raptor landing engines of one vehicle, and the light of their flames"
  // Thrust, throttle, gimbal, propellant, mass and inertia are LunCoSim's GimballedCluster; here are Raptor 3's numbers
  // and the booster's. The ship's are in tools/build_scenes.py.
  extends LunCo.Propulsion.GimballedCluster(
    engine_thrust_n = 2452000 "Sea-level thrust of one Raptor 3 (N)",
    specific_impulse_s = 327 "At sea level (s)",
    min_throttle = 0.4,
    max_gimbal_rad = 0.2618,
    start_tau_s = 0.25,
    throttle_tau_s = 0.15,
    gimbal_tau_s = 0.10,
    engine_arm_m = 25,
    roll_arm_m = 1.4,
    dry_mass_kg = 300000 "Without landing propellant (kg)",
    initial_propellant_kg = 75000 "Landing propellant at the start of the scene (kg)",
    fade_propellant_kg = 200,
    gyration_long_m = 21,
    gyration_roll_m = 4.0);
  output Real flame_light_lm "Light of the flames: 0.02 % of the jet power, 200 lm for each watt of it, the values of LunCo.Propulsion.PlumePhotometry; a tenth of that for up to three engines, whose jets are clear (lm)";
equation
  // Jet power: half the flow times the square of the exhaust speed, here thrust*Isp*g0/2.
  // The orange fire of a large cluster gives most of its light; the clear jets of one to three engines light nothing
  // round them that shows in daylight (by eye from films, reference 39).
  flame_light_lm = 0.5*max(0, thrust_n)*specific_impulse_s*g0*0.0002*200*min(1, max(0.1, 0.1 + (engines_lit - 3)/10));
end LandingEngines;
