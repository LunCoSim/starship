model FogAir "What LunCo.Effects.ColdWallFog needs to know of a stage in the damp air over the pad: picture only, no force on anything"
  input Real propellant_kg = 0 "Propellant behind the wall (kg)";
  input Real height_m = 0 "Height above the pad (m)";
  parameter Real full_kg = 2882552 "Propellant that wets the whole wall (kg)";
  parameter Real ground_air_k = 295.15 "Air at the pad: 22 C, an afternoon in December at Brownsville (K)";
  parameter Real lapse_k_m = 0.0065 "Cooling of the air with height, standard atmosphere (K/m)";
  output Real wetted "Share of the wall with propellant behind it";
  output Real air_k "Temperature of the air (K)";
equation
  wetted = max(0, min(1, propellant_kg/full_kg));
  air_k = max(190, ground_air_k - lapse_k_m*max(0, height_m));
end FogAir;
