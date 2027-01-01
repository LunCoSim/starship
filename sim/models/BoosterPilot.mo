model BoosterPilot "Autopilot that holds the booster's hull to its path with swivelling engines, gas jets and grid fins, and the hull and the drives it works with"
  // LaunchFlight.mo says where the nose and the back should point. Here the hull has inertia: something has to turn
  // it there. Axes of the booster: x across, to the east fin; y to the nose; z to the south fin.
  //
  // While engines burn, the inner 13 swivel. In space without engines four vents in the ring between the stages, at
  // right angles to each other (9), blow gas from the tanks in pulses, longer ones the further the hull is off: far above the centre of mass, each pushes the
  // top of the hull away from the side it blows to. In the fall the three grid fins turn about their arms: the pair
  // on the sides against pitch, the third against yaw, the pair against each other against roll.
  // sim/scripts/sequence.rhai says which of them are in charge.
  //
  // Not modelled: the sideways push of jets and fins on the path, and gas running out.
  parameter Real gyration_long_m = 21 "Radius of gyration across the nose, as in LandingEngines.mo (m)";
  parameter Real gyration_roll_m = 4 "About the nose (m)";
  parameter Real engine_arm_m = 25 "Swivelling engines below the centre of mass (m)";
  parameter Real roll_arm_m = 1.4 "Lever of the engines swivelled round the nose's axis (m)";
  parameter Real swivel_max_deg = 15;
  parameter Real swivel_s = 0.1 "Lag of the engines' drives (s)";
  parameter Real jet_n = 43000 "Thrust of one vent while it is open: 30 kN on average over the longest pulses; assumed (N)";
  parameter Real jet_isp_s = 90 "Specific impulse of tank gas; assumed (s)";
  parameter Real jet_arm_m = 40 "Vents above the centre of mass (m)";
  parameter Real roll_jet_n = 4000 "Thrust of one of the two small nozzles of a pair that rolls the hull; assumed (N)";
  parameter Real hull_radius_m = 4.5;
  parameter Real fin_m2 = 10 "Lift area of one grid fin at full travel: the 11 walls of 6 m by 0.3 m that a turn sets against the stream, 4/sqrt(M^2 - 1) for each radian at Mach 3 (m2)";
  parameter Real fin_arm_m = 36 "Fins above the centre of mass (m)";
  parameter Real fin_side_m = 8 "Middle of a fin beside the nose's axis (m)";
  parameter Real fin_max_deg = 20;
  parameter Real fin_rate_dps = 40 "Fastest drive; assumed (deg/s)";
  parameter Real fin_s = 0.12 "Lag of the fins' drives; assumed (s)";
  parameter Real side_m2 = 600 "Hull from the side (m2)";
  parameter Real front_m2 = 63.6 "Hull from the front (m2)";
  parameter Real crossflow_cd = 0.7 "As in StageAero.mo";
  parameter Real pressure_centre_m = 5 "Centre of pressure above the centre of mass, as in StageAero.mo (m)";
  parameter Real bandwidth = 0.9 "Of the attitude loop (rad/s)";
  parameter Real damping = 0.8;
  parameter Real learn_s = 5 "Time in which the autopilot learns a steady push (s)";
  parameter Real dead_deg = 0.5 "Error at which a pulse of gas starts (deg)";
  parameter Real lead_s = 3 "Rate counts as this many seconds of error";
  parameter Real full_deg = 1 "Error from which pulses are as long as they get (deg)";
  parameter Real period_steps = 30 "Steps from one pulse to the next: 0.5 s; assumed";
  parameter Real least_pulse = 0.2 "Shortest pulse as a share of that: 0.1 s; assumed";
  parameter Real most_pulse = 0.7 "Longest pulse as a share of it, so that the feed line fills again; assumed";
  parameter Real least_pa = 300 "Air load from which the fins steer (Pa)";
  parameter Real step_s(unit = "s") = 1/60 "Step of the autopilot";
  input Real mass_kg = 375000 "(kg)";
  input Real thrust_n = 0 "Of all engines (N)";
  input Real engines = 0 "That burn";
  input Real dynamic_pressure = 0 "(Pa)";
  input Real airspeed = 0 "(m/s)";
  input Real velocity_x = 0 "Through the air, in the axes of the nose (m/s)";
  input Real velocity_y = -1;
  input Real velocity_z = 0;
  input Real nose_x = 0 "Attitude wanted: nose";
  input Real nose_y = 1;
  input Real nose_z = 0;
  input Real back_x = 0 "Attitude wanted: side of the third fin";
  input Real back_y = 0;
  input Real back_z = 1;
  input Real engines_on = 1 "1: the engines may steer, while they burn";
  input Real jets_on = 0 "1: the gas jets may steer";
  input Real fins_on = 0 "1: the grid fins may steer, once the air is thick enough";
  input Real pace = 1 "Mission seconds per second of the scene: in time-lapse the turns of the path count at their true speed, jets and fins move at the scene's";
  input Real gust_x = 0 "Restless air, in the booster's axes (m/s)";
  input Real gust_y = 0;
  input Real gust_z = 0;
  output Real pitch_deg "Hull off the attitude wanted, about x (deg)";
  output Real roll_deg "About the nose (deg)";
  output Real yaw_deg "About z (deg)";
  output Real swivel_x_deg "Inner engines turned about x (deg)";
  output Real swivel_z_deg "About z (deg)";
  output Real swivel_roll_deg "Round the nose's axis (deg)";
  output Real fin_east_deg "Grid fins on the sides, turned about x (deg)";
  output Real fin_west_deg;
  output Real fin_south_deg "Third grid fin, turned about z (deg)";
  output Real jet_east "Vents that blow now, 0 or 1: to the east side";
  output Real jet_west;
  output Real jet_south;
  output Real jet_north;
  output Real jet_roll_right;
  output Real jet_roll_left;
  output Real jet_flow_kgs "Gas used now (kg/s)";
  output Real gas_used_kg(start = 0, fixed = true) "Gas used so far (kg)";
  output Real fins_moved_deg(start = 0, fixed = true) "Way of the fins so far, their mean (deg)";
protected
  constant Real deg = 57.29577951308232;
  constant Integer x = 1, y = 2, z = 3;
  Real inertia[3] = {mass_kg*gyration_long_m^2, mass_kg*gyration_roll_m^2, mass_kg*gyration_long_m^2};
  Real e[3](each start = 0, each fixed = true) "Hull off its attitude (rad)";
  Real w[3](each start = 0, each fixed = true) "Its rate (rad/s)";
  discrete Real learnt[3](each start = 0, each fixed = true) "(rad/s2)";
  discrete Real ask[3](each start = 0, each fixed = true) "Turning asked for (rad/s2)";
  discrete Real swivel_ask[3](each start = 0, each fixed = true) "(rad)";
  discrete Real fin_ask[3](each start = 0, each fixed = true) "Share of full travel";
  discrete Real count(start = -1, fixed = true) "Steps into the period of the jets";
  discrete Real share[3](each start = 0, each fixed = true) "Of the period for which the jets blow, with the sign of the turn";
  discrete Real blow[3](each start = 0, each fixed = true) "Turn that the jets make now: -1, 0 or 1";
  Real swivel[3](each start = 0, each fixed = true) "(rad)";
  Real fin[3](each start = 0, each fixed = true) "Share of full travel for pitch, roll and yaw";
  Real nf[3], bf[3] "Attitude wanted, a moment ago";
  Real rf[3](each start = 0, each fixed = true) "Rate wanted, a moment ago";
  Real rg[3](each start = 0, each fixed = true) "And a moment before that";
  Real n[3], b[3], a[3], nl, bl, al, turn[3], ahead[3], move[3];
  Real q, power, live, engine_room[3], fin_room[3], jet_room[3], air[3], slip, side_a, side_b;
algorithm
  when sample(0, step_s) then
    for k in 1:3 loop
      learnt[k] := if live <= 0 then 0 elseif abs(pre(fin_ask[k])) < 0.99 then pre(learnt[k]) + step_s*bandwidth/learn_s*(bandwidth*e[k] + w[k]) else pre(learnt[k]);
      // The turn that the path is about to make is asked for beforehand.
      ask[k] := ahead[k] - (bandwidth^2*e[k] + 2*damping*bandwidth*w[k]) - learnt[k];
      swivel_ask[k] := if power > 0 then max(-swivel_max_deg/deg, min(swivel_max_deg/deg, ask[k]*inertia[k]/engine_room[k])) else 0;
      fin_ask[k] := if live > 0 then max(-1, min(1, ask[k]*inertia[k]/fin_room[k])) else 0;
    end for;
    count := if pre(count) >= period_steps - 1 then 0 else pre(count) + 1;
    for k in 1:3 loop
      // Once a period the autopilot decides how long the next pulse is.
      share[k] := if count < 0.5 then LunCo.GNC.pulseShare(e[k] + lead_s*w[k], dead_deg/deg, full_deg/deg, least_pulse, most_pulse) else pre(share[k]);
      blow[k] := if jets_on < 0.5 or live > 0.5 then 0 elseif share[k]*period_steps > count + 0.5 then 1 elseif -share[k]*period_steps > count + 0.5 then -1 else 0;
    end for;
  end when;
initial equation
  nf = n;
  bf = b;
equation
  q = max(0, dynamic_pressure);
  power = if engines_on > 0.5 and engines > 0.5 then thrust_n*min(1, 13/max(1, engines)) else 0 "Thrust of the engines that swivel";
  live = (if fins_on > 0.5 then 1 else 0)*min(1, max(0, q/least_pa - 1));
  nl = max(1e-6, sqrt(nose_x^2 + nose_y^2 + nose_z^2));
  n = {nose_x/nl, nose_y/nl, nose_z/nl};
  bl = back_x*n[1] + back_y*n[2] + back_z*n[3];
  al = max(1e-6, sqrt((back_x - bl*n[1])^2 + (back_y - bl*n[2])^2 + (back_z - bl*n[3])^2));
  b = {(back_x - bl*n[1])/al, (back_y - bl*n[2])/al, (back_z - bl*n[3])/al};
  a = cross(n, b);
  // How fast the wanted attitude turns, about the booster's own axes, and how that changes.
  der(nf) = (n - nf)/0.1;
  der(bf) = (b - bf)/0.1;
  turn = {(n - nf)*b/0.1, (b - bf)*a/0.1, -((n - nf)*a)/0.1};
  der(rf) = (turn - rf)/0.2;
  // The attitude arrives in steps, and `turn` jumps with each: the turning wanted is taken from what has been smoothed twice.
  der(rg) = (rf - rg)/0.2;
  ahead = (rf - rg)/(0.2*max(1, pace)^2);
  engine_room = {max(1, power*engine_arm_m), max(1, power*roll_arm_m), max(1, power*engine_arm_m)} "Torque for each radian of swivel (N.m)";
  fin_room = {max(1, 2*q*fin_m2*fin_arm_m), max(1, 2*q*fin_m2*fin_side_m), max(1, q*fin_m2*fin_arm_m)} "Torque at full travel (N.m)";
  jet_room = {jet_n*jet_arm_m, 2*roll_jet_n*hull_radius_m, jet_n*jet_arm_m};
  slip = 1/max(30, airspeed);
  // Share of the stream that comes from the side: that of the path's attitude, of the hull's error and of the gusts.
  side_a = (velocity_x*a[1] + velocity_y*a[2] + velocity_z*a[3] - gust_x)*slip - e[3];
  side_b = (velocity_x*b[1] + velocity_y*b[2] + velocity_z*b[3] - gust_z)*slip + e[1];
  // The push of a slender body and of the stream across it, above the centre of mass.
  air = q*{-pressure_centre_m*side_b*(2*front_m2 + crossflow_cd*side_m2*abs(side_b)), 0.03*side_m2*hull_radius_m*(gust_x + gust_z)*slip,
    pressure_centre_m*side_a*(2*front_m2 + crossflow_cd*side_m2*abs(side_a))};
  for k in 1:3 loop
    der(swivel[k]) = (swivel_ask[k] - swivel[k])/swivel_s;
    move[k] = fin_rate_dps/fin_max_deg*tanh((fin_ask[k] - fin[k])/(fin_s*fin_rate_dps/fin_max_deg));
    der(fin[k]) = move[k];
    der(e[k]) = w[k];
    der(w[k]) = ((if power > 0 then engine_room[k]*sin(swivel[k]) else 0) + jet_room[k]*blow[k] + live*fin_room[k]*fin[k] + air[k])/inertia[k] - ahead[k];
  end for;
  pitch_deg = e[1]*deg;
  roll_deg = e[2]*deg;
  yaw_deg = e[3]*deg;
  swivel_x_deg = swivel[1]*deg;
  swivel_roll_deg = swivel[2]*deg;
  swivel_z_deg = swivel[3]*deg;
  // Falling tail first, a fin turned about x sends the air to the south and is pushed to the north.
  fin_east_deg = fin_max_deg*max(-1, min(1, 0.5*fin[2] - fin[1]));
  fin_west_deg = fin_max_deg*max(-1, min(1, -0.5*fin[2] - fin[1]));
  fin_south_deg = -fin_max_deg*fin[3];
  // A jet pushes against the way it blows, and stands above the centre of mass: to the south it turns the nose to the north.
  jet_south = if blow[1] < -0.5 then 1 else 0;
  jet_north = if blow[1] > 0.5 then 1 else 0;
  jet_east = if blow[3] > 0.5 then 1 else 0;
  jet_west = if blow[3] < -0.5 then 1 else 0;
  jet_roll_right = if blow[2] > 0.5 then 1 else 0;
  jet_roll_left = if blow[2] < -0.5 then 1 else 0;
  jet_flow_kgs = (jet_n*(abs(blow[1]) + abs(blow[3])) + 2*roll_jet_n*abs(blow[2]))/(jet_isp_s*9.80665);
  der(gas_used_kg) = jet_flow_kgs;
  der(fins_moved_deg) = fin_max_deg*(abs(move[1]) + abs(move[2]) + abs(move[3]))/3;
end BoosterPilot;
