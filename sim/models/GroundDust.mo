model GroundDust
  "How much dust and steam the exhaust has raised round the mount: picture only, no force on anything"
  input Real thrust_n = 0 "Thrust of the stage above the mount (N)";
  input Real height_m = 10000 "Height of its engines above the ground (m)";
  parameter Real full_thrust_n = 7.6e7 "Thrust that raises the full cloud: 33 engines (N)";
  parameter Real reach_m = 320 "Height from which the exhaust reaches the ground; set by eye (m)";
  parameter Real rise_s = 1.2 "Time for the cloud to build; set by eye (s)";
  parameter Real settle_s = 16 "Time for it to thin once the exhaust is gone; set by eye (s)";
  output Real dust "0 clear air, 1 the full cloud";
protected
  Real level(start = 0, fixed = true);
  Real target;
equation
  target = sqrt(max(0, min(1, thrust_n/full_thrust_n)))*max(0, min(1, (reach_m - height_m)/(0.6*reach_m)));
  der(level) = (target - level)/(if target > level then rise_s else settle_s);
  dust = level;
end GroundDust;
