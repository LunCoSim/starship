model HeatShield "One tile on the hull through the reentry: outer face, depth of the tile, steel behind it"
  // Heat moves only inwards; the outer face also radiates to space. Nothing cools the steel from inside.
  parameter Real thickness_m = 0.04 "Tile thickness; next to nothing: the tile is missing (m)";
  parameter Real tile_density_kgm3 = 144 "NASA LI-900";
  parameter Real tile_heat_jkgk = 628 "Heat capacity of LI-900 at room temperature, held constant (J/kg/K)";
  parameter Real emissivity = 0.88 "Of the tile's glass coating";
  parameter Real steel_thickness_m = 0.00397;
  parameter Real steel_density_kgm3 = 7900;
  parameter Real steel_heat_jkgk = 500 "(J/kg/K)";
  parameter Real heating_part = 1 "Heating here as a part of that at the point the stream meets head-on";
  parameter Real start_k = 290 "Temperature before the reentry (K)";
  input Real heating_w_m2 = 0 "Heating of a cold wall at the head-on point (W/m2)";
  input Real pace = 1 "Mission seconds per simulated second";
  output Real surface_k "Outer face (K)";
  output Real steel_k "Steel hull behind the tile (K)";
  output Real largest_surface_k;
  output Real largest_steel_k;
  output Real absorbed_w_m2 "Heat that is not radiated away again (W/m2)";
protected
  Real t1(start=start_k, fixed=true), t2(start=start_k, fixed=true), t3(start=start_k, fixed=true), t4(start=start_k, fixed=true), t5(start=start_k, fixed=true), ts(start=start_k, fixed=true);
  discrete Real top(start=start_k, fixed=true);
  discrete Real top_steel(start=start_k, fixed=true);
  Real bare, d, cap, q1, q2, q3, q4, q5, steel, k1, k2, k3, k4, k5;
algorithm
  when sample(0, 1/60) then
    top := max(pre(top), surface_k);
    top_steel := max(pre(top_steel), ts);
  end when;
equation
  bare = if thickness_m < 0.002 then 1 else 0;
  d = max(0.002, thickness_m)/5;
  cap = tile_density_kgm3*tile_heat_jkgk*d;
  steel = steel_density_kgm3*steel_heat_jkgk*steel_thickness_m;
  // Conductivity of LI-900 in thin air (0.01 atm) at the mean temperature of two neighbours, W/m/K
  k1 = 0.02576 + 4.612e-05*max(0, (t1 + t2)/2 - 117) + 1.98e-05*max(0, (t1 + t2)/2 - 394) + 8.499e-05*max(0, (t1 + t2)/2 - 811) + 0.000106*max(0, (t1 + t2)/2 - 1228);
  k2 = 0.02576 + 4.612e-05*max(0, (t2 + t3)/2 - 117) + 1.98e-05*max(0, (t2 + t3)/2 - 394) + 8.499e-05*max(0, (t2 + t3)/2 - 811) + 0.000106*max(0, (t2 + t3)/2 - 1228);
  k3 = 0.02576 + 4.612e-05*max(0, (t3 + t4)/2 - 117) + 1.98e-05*max(0, (t3 + t4)/2 - 394) + 8.499e-05*max(0, (t3 + t4)/2 - 811) + 0.000106*max(0, (t3 + t4)/2 - 1228);
  k4 = 0.02576 + 4.612e-05*max(0, (t4 + t5)/2 - 117) + 1.98e-05*max(0, (t4 + t5)/2 - 394) + 8.499e-05*max(0, (t4 + t5)/2 - 811) + 0.000106*max(0, (t4 + t5)/2 - 1228);
  k5 = 0.02576 + 4.612e-05*max(0, (t5 + ts)/2 - 117) + 1.98e-05*max(0, (t5 + ts)/2 - 394) + 8.499e-05*max(0, (t5 + ts)/2 - 811) + 0.000106*max(0, (t5 + ts)/2 - 1228);
  surface_k = if bare > 0.5 then ts else t1;
  absorbed_w_m2 = heating_part*heating_w_m2 - emissivity*5.670374e-8*(surface_k^4 - 250.0^4);
  q1 = k1*(t1 - t2)/d;
  q2 = k2*(t2 - t3)/d;
  q3 = k3*(t3 - t4)/d;
  q4 = k4*(t4 - t5)/d;
  q5 = k5*(t5 - ts)/(d/2);
  der(t1) = if bare > 0.5 then 0 else pace*(absorbed_w_m2 - q1)/cap;
  der(t2) = pace*(q1 - q2)/cap;
  der(t3) = pace*(q2 - q3)/cap;
  der(t4) = pace*(q3 - q4)/cap;
  der(t5) = pace*(q4 - q5)/cap;
  der(ts) = pace*(if bare > 0.5 then absorbed_w_m2 else q5)/steel;
  steel_k = ts;
  largest_surface_k = top;
  largest_steel_k = top_steel;
end HeatShield;
