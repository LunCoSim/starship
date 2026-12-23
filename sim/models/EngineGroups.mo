model EngineGroups
  "Which engines burn: shares the lit engines over groups that light in order and shut down in reverse, for the plumes"
  parameter Real n1 = 2 "Engines in the group that burns longest";
  parameter Real n2 = 1 "Engines in the group that fails to light when engines are out";
  parameter Real n3 = 2;
  parameter Real n4 = 1;
  parameter Real n5 = 7;
  parameter Real isp_s = 327;
  input Real engines_lit = 0;
  input Real failed_engines = 0;
  input Real thrust_per_engine_n = 0;
  output Real thrust_1 "Thrust of one engine of each group (N)";
  output Real thrust_2;
  output Real thrust_3;
  output Real thrust_4;
  output Real thrust_5;
  output Real flow_1 "Propellant flow of one engine of each group (kg/s)";
  output Real flow_2;
  output Real flow_3;
  output Real flow_4;
  output Real flow_5;
protected
  Real m2 "Engines of group 2 that can burn";
equation
  m2 = max(0, n2 - failed_engines);
  thrust_1 = thrust_per_engine_n*min(1, max(0, engines_lit/n1));
  thrust_2 = if m2 > 0.5 then thrust_per_engine_n*min(1, max(0, (engines_lit - n1)/m2)) else 0;
  thrust_3 = thrust_per_engine_n*min(1, max(0, (engines_lit - n1 - m2)/n3));
  thrust_4 = thrust_per_engine_n*min(1, max(0, (engines_lit - n1 - m2 - n3)/n4));
  thrust_5 = thrust_per_engine_n*min(1, max(0, (engines_lit - n1 - m2 - n3 - n4)/n5));
  flow_1 = thrust_1/(isp_s*9.80665);
  flow_2 = thrust_2/(isp_s*9.80665);
  flow_3 = thrust_3/(isp_s*9.80665);
  flow_4 = thrust_4/(isp_s*9.80665);
  flow_5 = thrust_5/(isp_s*9.80665);
end EngineGroups;
