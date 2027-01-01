model TankVents "Cold gas that a stage lets out of its tanks and engines, and the air that passes its hull: picture only, no force on anything"
  // Before a burn a little gas cools the engines; while they burn more leaves round them; afterwards the tanks are
  // emptied of their pressure. SpaceX publishes no flow: all are chosen by eye from films (reference 39).
  parameter Real idle_kgs = 15 "Before the engines burn (kg/s)";
  parameter Real burn_kgs = 100 "While they burn at full throttle (kg/s)";
  parameter Real after_kgs = 60 "As the last one stops (kg/s)";
  parameter Real after_s = 9 "Time in which that fades (s)";
  input Real engines_lit = 0;
  input Real throttle_out = 0;
  input Real quat_w = 1 "Attitude of the hull in the world";
  input Real quat_x = 0;
  input Real quat_y = 0;
  input Real quat_z = 0;
  input Real velocity_x = 0 "Of the hull, in the world (m/s)";
  input Real velocity_y = 0;
  input Real velocity_z = 0;
  input Real wind_x = 0 "In the world (m/s)";
  input Real wind_z = 0;
  output Real flow_kgs "Gas that leaves each vent (kg/s)";
  output Real stream_x "Air that passes, the way it moves, in the hull's axes (m/s)";
  output Real stream_y;
  output Real stream_z;
protected
  Real burnt(start = 0, fixed = true) "Goes to 1 with the first burn";
  Real since(start = 0, fixed = true) "Time since the last engine stopped (s)";
  Real burning, ax, ay, az;
equation
  burning = noEvent(if engines_lit > 0.5 then 1 else 0);
  der(burnt) = 5*burning*(1 - burnt);
  der(since) = noEvent(if burnt > 0.5 and burning < 0.5 then 1 else 0);
  flow_kgs = noEvent(if burning > 0.5 then burn_kgs*max(0.4, throttle_out) elseif burnt > 0.5 then after_kgs*exp(-since/after_s) else idle_kgs);
  ax = wind_x - velocity_x;
  ay = -velocity_y;
  az = wind_z - velocity_z;
  stream_x = (1 - 2*(quat_y^2 + quat_z^2))*ax + 2*(quat_x*quat_y + quat_w*quat_z)*ay + 2*(quat_x*quat_z - quat_w*quat_y)*az;
  stream_y = 2*(quat_x*quat_y - quat_w*quat_z)*ax + (1 - 2*(quat_x^2 + quat_z^2))*ay + 2*(quat_y*quat_z + quat_w*quat_x)*az;
  stream_z = 2*(quat_x*quat_z + quat_w*quat_y)*ax + 2*(quat_y*quat_z - quat_w*quat_x)*ay + (1 - 2*(quat_x^2 + quat_y^2))*az;
end TankVents;
