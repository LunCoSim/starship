model ReentryAir "The air stream of the ship's flight as LunCo.Effects.EntryShockLayer takes it: density, and velocity in the ship's own axes"
  // The ship's axes: y to the nose, z to the side without tiles, x across. ShipFlight.mo gives the
  // directions of nose and back neither of length one nor quite square to each other while the ship turns.
  input Real speed_mps = 0 "Speed relative to the air (m/s)";
  input Real dynamic_pressure_pa = 0;
  input Real velocity_x_mps = 0 "Velocity relative to the air, in the axes of the scene (m/s)";
  input Real velocity_y_mps = 0;
  input Real velocity_z_mps = 0;
  input Real nose_x = 0 "Direction of the nose, same axes";
  input Real nose_y = 1;
  input Real nose_z = 0;
  input Real back_x = 0 "Direction of the side without tiles, same axes";
  input Real back_y = 0;
  input Real back_z = 1;
  output Real density_kgm3 "Of the air round the ship (kg/m3)";
  output Real across_mps "Velocity along the ship's x (m/s)";
  output Real nose_mps "Along its y (m/s)";
  output Real back_mps "Along its z (m/s)";
protected
  Real nose, ax, ay, az, side, bx, by, bz;
equation
  density_kgm3 = 2*max(0, dynamic_pressure_pa)/max(1, speed_mps)^2;
  nose = max(1e-3, sqrt(nose_x^2 + nose_y^2 + nose_z^2));
  // x is the nose crossed with the back; z is x crossed with the nose.
  ax = nose_y*back_z - nose_z*back_y;
  ay = nose_z*back_x - nose_x*back_z;
  az = nose_x*back_y - nose_y*back_x;
  side = max(1e-3, sqrt(ax^2 + ay^2 + az^2));
  bx = (ay*nose_z - az*nose_y)/(side*nose);
  by = (az*nose_x - ax*nose_z)/(side*nose);
  bz = (ax*nose_y - ay*nose_x)/(side*nose);
  across_mps = (ax*velocity_x_mps + ay*velocity_y_mps + az*velocity_z_mps)/side;
  nose_mps = (nose_x*velocity_x_mps + nose_y*velocity_y_mps + nose_z*velocity_z_mps)/nose;
  back_mps = bx*velocity_x_mps + by*velocity_y_mps + bz*velocity_z_mps;
end ReentryAir;
