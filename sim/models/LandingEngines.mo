model LandingEngines
  "Raptor landing engines of one vehicle: up to three rings lit in steps, common throttle, gimbal, propellant, mass and inertia"
  // Frame: body axes, +Y to the nose, origin at the centre of mass.
  parameter Real thrust_sl_n = 2452000 "Sea-level thrust of one Raptor 3 (N)";
  parameter Real isp_sl_s = 327 "Sea-level specific impulse (s)";
  parameter Real min_throttle = 0.4 "Lowest stable throttle, fraction of full thrust";
  parameter Real max_gimbal_rad = 0.2618 "Gimbal limit, 15 deg (rad)";
  parameter Real start_tau_s = 0.25 "Time constant of one ring's start and shutdown (s)";
  parameter Real throttle_tau_s = 0.15 "Time constant of the throttle (s)";
  parameter Real gimbal_tau_s = 0.10 "Time constant of the gimbal actuators (s)";
  parameter Real engine_arm_m = 25 "Distance from the engines' gimbal plane up to the centre of mass (m)";
  parameter Real roll_arm_m = 1.4 "Radius at which the lit engines act for roll (m)";
  parameter Real dry_mass_kg = 300000 "Mass without landing propellant (kg)";
  parameter Real initial_propellant_kg = 75000 "Landing propellant at the start of the scene (kg)";
  parameter Real gyration_long_m = 21 "Radius of gyration about a transverse axis (m)";
  parameter Real gyration_roll_m = 4.0 "Radius of gyration about the long axis (m)";
  constant Real g0 = 9.80665 "Standard gravity (m/s2)";
  input Real engines_cmd = 0 "Engines commanded to burn";
  input Real throttle_cmd = 0 "Throttle command, fraction of full thrust";
  input Real gimbal_x_cmd = 0 "Commanded thrust tilt toward body +X (rad)";
  input Real gimbal_z_cmd = 0 "Commanded thrust tilt toward body +Z (rad)";
  input Real roll_cmd = 0 "Roll torque demand, -1..1 of what the lit engines give";
  input Real failed_engines = 0 "Commanded engines that do not light";
  output Real force_x_n "Thrust along body X (N)";
  output Real force_y_n "Thrust along body Y (N)";
  output Real force_z_n "Thrust along body Z (N)";
  output Real torque_x_nm "Torque about body X (N.m)";
  output Real torque_y_nm "Torque about body Y (N.m)";
  output Real torque_z_nm "Torque about body Z (N.m)";
  output Real thrust_n "Total thrust (N)";
  output Real thrust_per_engine_n "Thrust of one burning engine (N)";
  output Real engines_lit "Engines burning";
  output Real flow_kgs "Propellant flow (kg/s)";
  output Real mass_kg "Vehicle mass (kg)";
  output Real inertia_long_kgm2 "Inertia about a transverse axis (kg.m2)";
  output Real inertia_roll_kgm2 "Inertia about the long axis (kg.m2)";
  output Real propellant_kg "Landing propellant left (kg)";
  output Real burnt_kg "Landing propellant burnt (kg)";
  output Real gimbal_deg "Gimbal angle (deg)";
  output Real gimbal_x_rad "Thrust tilt toward body +X (rad)";
  output Real gimbal_z_rad "Thrust tilt toward body +Z (rad)";
  output Real throttle_out "Delivered throttle, fraction of full thrust";
  output Real flame_light_lm "Light of the flames: 0.02 % of the jet power, 200 lm for each watt of it, the values of LunCo.Propulsion.PlumePhotometry; a tenth of that for up to three engines, whose jets are clear (lm)";
  Real lit(start=0, fixed=true) "Engines burning, with start-up and shutdown";
  Real throttle(start=0.4, fixed=true);
  Real gx(start=0, fixed=true);
  Real gz(start=0, fixed=true);
  Real used(start=0, fixed=true);
protected
  Real available "Fades to zero over the last 200 kg";
  Real target;
  Real tilt "Size of the commanded tilt (rad)";
  Real fit "Scales the commanded tilt into the gimbal circle";
  Real roll_limit "Roll torque with every lit engine at 3 deg (N.m)";
equation
  propellant_kg = initial_propellant_kg - used;
  available = min(1, max(0, propellant_kg/200));
  target = max(0, engines_cmd - (if engines_cmd > 0.5 then failed_engines else 0));
  der(lit) = (target - lit)/start_tau_s;
  der(throttle) = (min(1, max(min_throttle, throttle_cmd)) - throttle)/throttle_tau_s;
  tilt = sqrt(gimbal_x_cmd^2 + gimbal_z_cmd^2 + 1e-12);
  fit = min(1, max_gimbal_rad/tilt);
  der(gx) = (gimbal_x_cmd*fit - gx)/gimbal_tau_s;
  der(gz) = (gimbal_z_cmd*fit - gz)/gimbal_tau_s;
  engines_lit = lit*available;
  thrust_per_engine_n = thrust_sl_n*throttle*available;
  thrust_n = thrust_sl_n*throttle*engines_lit;
  flow_kgs = thrust_n/(isp_sl_s*g0);
  // Jet power: half the flow times the square of the exhaust speed, here thrust*Isp*g0/2.
  // The orange fire of a large cluster gives most of its light; the clear jets of one to three engines light nothing
  // round them that shows in daylight (by eye from films, reference 39).
  flame_light_lm = 0.5*max(0, thrust_n)*isp_sl_s*g0*0.0002*200*min(1, max(0.1, 0.1 + (engines_lit - 3)/10));
  der(used) = flow_kgs;
  force_x_n = thrust_n*sin(gx);
  force_z_n = thrust_n*sin(gz);
  force_y_n = thrust_n*sqrt(max(0, 1 - sin(gx)^2 - sin(gz)^2));
  // The engines push at (0, -arm, 0): r x F = (-arm*Fz, 0, arm*Fx).
  torque_x_nm = -engine_arm_m*force_z_n;
  torque_z_nm = engine_arm_m*force_x_n;
  roll_limit = 0.0523*thrust_n*roll_arm_m;
  torque_y_nm = min(1, max(-1, roll_cmd))*roll_limit;
  burnt_kg = used;
  mass_kg = dry_mass_kg + propellant_kg;
  inertia_long_kgm2 = mass_kg*gyration_long_m^2;
  inertia_roll_kgm2 = mass_kg*gyration_roll_m^2;
  gimbal_deg = sqrt(gx^2 + gz^2 + 1e-12)*57.29578;
  gimbal_x_rad = gx;
  gimbal_z_rad = gz;
  throttle_out = if engines_lit > 0.5 then throttle else 0;
end LandingEngines;
