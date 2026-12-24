model TankFog
  "Fog that damp air makes on the frosted wall of a full tank, and the layer of cold air that carries it down the hull: picture only, no force on anything"
  input Real propellant_kg = 0 "Propellant behind the wall (kg)";
  input Real air_pressure_pa = 101325 "Pressure of the air round the stage (Pa)";
  input Real height_m = 0 "Height above the pad (m)";
  input Real speed_mps = 0 "Speed through the air (m/s)";
  input Real mach = 0 "The same as a Mach number";
  parameter Real full_kg = 2882552 "Propellant that wets the whole wall (kg)";
  parameter Real wall_m = 61.5 "Length of the frosted wall along the hull (m)";
  parameter Real ground_air_k = 295.15 "Air at the pad: 22 C, an afternoon in December at Brownsville (K)";
  parameter Real humidity = 0.65 "Relative humidity of the air, taken the same at every height";
  parameter Real lapse_k_m = 0.0065 "Cooling of the air with height, standard atmosphere (K/m)";
  parameter Real frost_k = 110 "Surface of the frost: oxygen boils at 90 K and methane at 112 K, and the frost is a little warmer than the steel (K)";
  parameter Real cold_share = 0.35 "Share of fully cooled air in the mix that holds the most fog";
  parameter Real spread = 0.1 "Widening of the fog once it has left the wall: metres for each metre it travels";
  output Real fog_per_m "Light lost in each metre of the thickest fog (1/m)";
  output Real water_gm3 "Liquid water in the thickest fog (g/m3)";
  output Real layer_m "Thickness of the layer of cooled air at the lower end of the wall (m)";
  output Real stream_mps "Speed of the fog along the hull, towards the tail (m/s)";
  output Real edge "Share of the layer's thickness that holds fog, counted from the wall";
  output Real trail_m "How far the fog lasts once it has left the wall (m)";
protected
  constant Real cp = 1005 "Heat capacity of air (J/kg/K)";
  constant Real latent = 2.5e6 "Heat that condensing water gives off (J/kg)";
  constant Real prandtl = 0.71;
  Real wet, air_k, warm_k, vapour, sat_warm, slope_warm, mix_k, sat_mix, slope_mix, water, thin_share;
  Real density, viscosity, wall, grashof, fall_mps, fall_layer_m, swept_mps, swept_layer_m;
equation
  wet = max(0, min(1, propellant_kg/full_kg));
  air_k = max(190, ground_air_k - lapse_k_m*max(0, height_m));
  // Water that the air holds (kg for each kg of air). Saturation pressure: the Magnus formula.
  vapour = 0.622*humidity*610.94*exp(17.625*(air_k - 273.15)/(air_k - 30.11))/max(100, air_pressure_pa);
  // Air that is stopped against the hull is warmed by its own speed (recovery factor 0.89).
  warm_k = air_k*(1 + 0.178*mach^2);
  sat_warm = 0.622*610.94*exp(17.625*(warm_k - 273.15)/(warm_k - 30.11))/max(100, air_pressure_pa);
  slope_warm = sat_warm*4283.6/(warm_k - 30.11)^2;
  // The mix that holds the most fog: the water it carries, less what air at its temperature can hold as
  // vapour; condensing warms the mix, which the divisor allows for. Fully cooled air has left its water on the wall as frost.
  mix_k = warm_k - cold_share*(warm_k - frost_k);
  sat_mix = 0.622*610.94*exp(17.625*(mix_k - 273.15)/(mix_k - 30.11))/max(100, air_pressure_pa);
  slope_mix = sat_mix*4283.6/(mix_k - 30.11)^2;
  water = max(0, ((1 - cold_share)*vapour - sat_mix)/(1 + latent/cp*slope_mix));
  water_gm3 = 1000*water*air_pressure_pa/(287.05*mix_k)*min(1, wet/0.05);
  // Light lost in fog of that much water: Kunkel's fit to measured fogs, 144.7 W^0.88 for each kilometre.
  fog_per_m = 0.1447*max(0, water_gm3)^0.88;
  // The thinnest mix that still holds fog: where the mixing line leaves the saturation curve, to first order.
  thin_share = if (warm_k - frost_k)*slope_warm > vapour + 1e-9 then max(0.003, min(1, (sat_warm - vapour)/((warm_k - frost_k)*slope_warm - vapour))) else 1;
  // The temperature across a turbulent layer goes with the seventh root of the distance from the wall.
  edge = (1 - thin_share)^7;
  // The layer of cooled air. Still air: it falls by its own weight (Eckert and Jackson's turbulent layer on a
  // cold vertical wall). In flight: the air stream sweeps it along (turbulent layer on a flat plate).
  density = air_pressure_pa/(287.05*air_k);
  viscosity = 1.716e-5*(air_k/273.15)^1.5*383.55/(air_k + 110.4)/max(1e-6, density);
  wall = max(1, wall_m*wet);
  grashof = 9.80665*(air_k - frost_k)/(0.5*(air_k + frost_k))*wall^3/viscosity^2;
  fall_layer_m = 0.565*wall*grashof^(-0.1)*prandtl^(-8/15)*(1 + 0.494*prandtl^(2/3))^0.1;
  // The fog rides at some 0.3 of the layer's reference speed (its speed profile, weighted with the fog).
  fall_mps = 0.3*1.185*viscosity/wall*sqrt(grashof)/sqrt(1 + 0.494*prandtl^(2/3));
  swept_mps = 0.7*max(0, speed_mps);
  swept_layer_m = 0.37*wall*(max(1, speed_mps)*wall/viscosity)^(-0.2);
  stream_mps = (fall_mps^3 + swept_mps^3)^(1/3);
  layer_m = (fall_layer_m*fall_mps + swept_layer_m*swept_mps)/(fall_mps + swept_mps);
  // Past the wall the layer widens and takes in dry air; the fog is gone when its mean mix (an eighth of
  // fully cooled air) has thinned to the thinnest that holds fog.
  trail_m = min(80, layer_m*max(0, 0.125/thin_share - 1)/spread);
end TankFog;
