model EnginePlume
  "Shape of the exhaust of a cluster of engines, from the gas at the nozzles and the air round it: picture only, no force on anything"
  input Real engines = 0 "Engines that burn";
  input Real thrust_n = 0 "Their thrust together (N)";
  input Real thrust_full_n = 0 "Thrust that the grains' `veil_m` stands for (N)";
  input Real air_pressure_pa = 101325 "Pressure of the air round the stage (Pa)";
  input Real stream_pa = 0 "Dynamic pressure of the air that streams past the stage: it presses on the plume too (Pa)";
  input Real ground_m = 1e6 "Height of the stage's reference point above the ground (m)";
  parameter Real nozzle_below_m = 0 "Nozzles below that reference point (m)";
  parameter Real engine_vacuum_n = 2697000 "Thrust of one engine at full throttle in vacuum (N)";
  parameter Real engine_sea_level_n = 2452000 "The same at sea level (N)";
  parameter Real chamber_pa = 3.5e7 "Pressure in the chamber at full throttle: Raptor 3, 350 bar (Pa)";
  parameter Real gamma = 1.2 "Ratio of specific heats of the exhaust";
  parameter Real exit_mach = 4.133 "Mach number at the nozzle's exit: what an exit 34.34 times the throat's area gives at this gamma";
  parameter Real chamber_k = 3600 "Temperature in the chamber (K)";
  parameter Real gas_constant = 370 "Of the exhaust: 8314.5 over a mean molar mass of 22.5 (J/(kg.K))";
  parameter Real stream_share = 0.5 "Share of the stream's dynamic pressure that presses on the plume, a mean over its side and front; assumed";
  parameter Real nozzle_m = 0.65 "Exit radius of one engine (m)";
  parameter Real glow_lengths = 1.3 "Length of the flame that shows, in lengths of the supersonic core; by eye from films";
  parameter Real burn_off_s = 3 "Seconds for which gas left in the engines burns under them once the last has stopped; by eye from films (reference 39)";
  parameter Real ground_share = 0.5 "Of the flame's length left where it meets the ground, the share that shows along the ground; by eye";
  parameter Real frozen = 0.01 "Share of the exhaust, nearly half of it water, that freezes to grains; assumed, the same as for the gas jets";
  parameter Real grain_m = 1e-6 "Radius of a grain; assumed, as for the gas jets (m)";
  output Real throttle "Chamber pressure against its full value";
  output Real pressure_ratio "Pressure of the gas at the exit against the air's: below 1 the air squeezes the jet, above 1 the jet spreads";
  output Real jet_mach "Mach number of the gas once it has the air's pressure";
  output Real widen "Radius of the jet at the air's pressure against its radius at the exit";
  output Real radius_m "Radius of the merged jet at the air's pressure (m)";
  output Real spread_deg "Turn of the jet's edge at the nozzle's lip, outwards positive (deg)";
  output Real cell_m "Spacing of the shock diamonds in one engine's jet (m)";
  output Real core_m "Length of the merged jet's supersonic core (m)";
  output Real length_m "Length of the flame that shows (m)";
  output Real exit_pa "Pressure of the gas at an engine's exit (Pa)";
  output Real exit_k "Its temperature (K)";
  output Real exit_mps "Its speed (m/s)";
  output Real exit_kgm3 "Its density (kg/m3)";
  output Real fan_power "How the density falls beside the axis in free space: as this power of the cosine of the angle";
  output Real veil_m "Light that the frozen part of the exhaust stops per metre on the axis, times the square of the distance: LunCo.Propulsion.grainVeil, the same law as for the gas jets (m)";
  output Real shock_m "Distance below the nozzles at which the air stops the free expansion of the merged jet (m)";
  output Real barrel_m "Largest radius of the merged jet before the air turns it back (m)";
  output Real glow "Light of the gas at the exit against that at full throttle";
  output Real nozzle_height_m "Height of the nozzles above the ground (m)";
  output Real splash_m "Radius of the flame that spreads over the ground (m)";
  output Real burn_off "Fire of the gas left in the engines after the last has stopped: near 1 as it stops, fading to 0";
protected
  Real warm(start = 0, fixed = true) "Follows the burning engines up at once and down slowly";
  Real burning, chamber, air, k, area_exit, area_jet, turn_exit, turn_jet;
equation
  burning = max(0, engines);
  // Thrust is the chamber's pressure less the air's push on the exit: the difference between the two rated thrusts.
  throttle = if burning > 0.01 then max(0.2, min(1.2, (thrust_n/burning + (engine_vacuum_n - engine_sea_level_n)*air_pressure_pa/101325)/engine_vacuum_n)) else 0.2;
  chamber = throttle*chamber_pa;
  // Thinner air than 0.1 Pa (some 95 km) changes nothing that shows: the plume is then larger than any picture of it.
  air = max(0.1, air_pressure_pa + stream_share*max(0, stream_pa));
  pressure_ratio = chamber*(1 + 0.5*(gamma - 1)*exit_mach^2)^(-gamma/(gamma - 1))/air;
  // Gas that expands without loss from the chamber to the air's pressure.
  jet_mach = sqrt(2/(gamma - 1)*((chamber/air)^((gamma - 1)/gamma) - 1));
  // Area of a stream tube against its throat, at the exit and at the air's pressure.
  k = (gamma + 1)/(2*(gamma - 1));
  area_exit = (2/(gamma + 1)*(1 + 0.5*(gamma - 1)*exit_mach^2))^k/exit_mach;
  area_jet = (2/(gamma + 1)*(1 + 0.5*(gamma - 1)*jet_mach^2))^k/jet_mach;
  widen = sqrt(area_jet/area_exit);
  // Jets that have merged carry the area of all of them.
  radius_m = nozzle_m*sqrt(max(burning, 0.01))*widen;
  // Prandtl-Meyer turn from the exit's Mach number to the jet's.
  turn_exit = sqrt((gamma + 1)/(gamma - 1))*atan(sqrt((gamma - 1)/(gamma + 1)*(exit_mach^2 - 1))) - atan(sqrt(exit_mach^2 - 1));
  turn_jet = sqrt((gamma + 1)/(gamma - 1))*atan(sqrt((gamma - 1)/(gamma + 1)*(jet_mach^2 - 1))) - atan(sqrt(jet_mach^2 - 1));
  spread_deg = (turn_jet - turn_exit)*57.29578;
  // Prandtl and Pack: the cells of a jet that is nearly at the air's pressure are 1.306 diameters long for each unit of sqrt(M^2 - 1).
  cell_m = 1.306*2*nozzle_m*widen*sqrt(jet_mach^2 - 1);
  // Lau, Morris and Fisher: the supersonic core is 4.2 + 1.1 M^2 diameters long.
  core_m = 2*radius_m*(4.2 + 1.1*jet_mach^2);
  length_m = glow_lengths*core_m;
  // The gas as it leaves the nozzle, from the chamber without loss.
  exit_k = chamber_k/(1 + 0.5*(gamma - 1)*exit_mach^2);
  exit_pa = pressure_ratio*air;
  exit_kgm3 = exit_pa/(gas_constant*exit_k);
  exit_mps = exit_mach*sqrt(gamma*gas_constant*exit_k);
  // Free expansion (Roberts 1963): from the nozzle the gas flies straight on, and its density falls with the square of
  // the distance and with this power of the cosine of the angle.
  fan_power = gamma*(gamma - 1)*exit_mach^2;
  veil_m = LunCo.Propulsion.grainVeil(max(0, thrust_full_n)/exit_mps, exit_mps, fan_power, frozen, grain_m, 917);
  // Ashkenas and Sherman (1966): a free jet ends at 0.67 throat diameters times the root of chamber over outer pressure.
  // Merged jets have the throat of all; the widest place of the barrel is about 0.4 of that distance (Crist et al. 1966).
  shock_m = 0.67*2*nozzle_m*sqrt(max(burning, 0.01)/area_exit)*sqrt(chamber/air);
  barrel_m = 0.4*shock_m;
  // Light from molecules that meet goes with the square of the density.
  glow = if burning > 0.01 then throttle^2 else 0;
  nozzle_height_m = ground_m - nozzle_below_m;
  splash_m = if burning > 0.01 then ground_share*max(0, length_m - max(0, nozzle_height_m)) else 0;
  // What is left of `warm` with no engine burning is the gas that still burns off.
  der(warm) = (min(1, burning) - warm)*(if burning > warm then 10 else 1/burn_off_s);
  burn_off = max(0, warm - min(1, burning));
end EnginePlume;
