# The model

## Frame

Metres, origin on the ground under the Pad 2 launch mount (25.996766° N,
97.158042° W). X points east, Y up, Z south. The tower stands to the north and
its arms point south. Every body's +Y runs to its nose, with the origin at the
landing centre of mass. USD body velocities are in the body's own axes.

## What computes what

LunCoSim's rigid-body engine integrates one body with six degrees of freedom at
60 steps a second. Modelica models give it forces, torques, mass and inertia.

| Model | Computes |
|---|---|
| `CatchGuidance.mo` | When the burn starts, how many engines burn, throttle, gimbal, fins and flaps, when the arms close |
| `LandingEngines.mo` | Thrust with start-up lag, throttle and gimbal limits, engines that do not light, propellant, mass, inertia |
| `StageAero.mo` | ISA air, axial drag over Mach number, cross-flow drag, control surfaces, rate damping, wind |
| `CatchArms.mo` | Arm swing, sprung rails under both catch points, side bumpers, friction, caught or missed |
| `LoadSum.mo` | Adds all loads in world axes |
| `EngineGroups.mo`, `SeaLevelPlume.mo` | Which plumes glow. Picture only |

**Booster guidance.** The burn starts when the speed meets a braking curve:
42 m/s² down to 60 m/s, 8 m/s² to 15 m/s, 1.3 m/s² to the rails. Engines go
13, 5, 3; with one centre engine out 12, 5, 2.

**Ship guidance.** The ship falls belly first at about 88 m/s, starts three
engines 560 m above the catch, flips, and goes from 3 to 2 to 1 engine.

**Steering.** The loop steers the point the engines push straight along the
nose (the centre of percussion), not the centre of mass. That removes the
first sideways kick that a gimballed rocket gives in the wrong direction.

**Catch.** Each catch point is held only while it is over its rail and came down
from above. Engines stop when the rails carry a quarter of the weight. A catch
point sticks to its rail until the friction limit and then slides (Dahl
friction), so a caught vehicle comes to rest. The contact is kept soft on
purpose: forces reach the body one step late, and a stiffer contact buzzes and
in the end throws the vehicle off the arms. Requirement SS-004 watches for this.

## Assumptions

These are the study's values, not published by SpaceX. Reference numbers point
to [REFERENCES.md](REFERENCES.md).

| Quantity | Value | Basis |
|---|---|---|
| Booster dry mass | 300 t | Between 275 t (9, Block 2) and 319 t (8) |
| Ship dry mass | 126 t | 8, V2 estimate |
| Landing propellant at scene start | 75 t, 30 t | Chosen; 8 uses 20 t for the ship's deorbit and landing |
| Lowest throttle, gimbal limit | 40 %, 15° | 10 and unconfirmed public figures |
| Broadside drag coefficient | 0.7 | Gives the 90 to 100 m/s of 8 and 10 |
| Ship axial drag | Half the booster's table | Chosen |
| Fin and flap authority | 60 m², 40 m² | Chosen |
| Centre of mass above the engines | 25 m, 20 m | Estimate for nearly empty tanks |
| Rails | 118 m high, 6 and 3 MN/m each | Chosen; the booster's base hangs at 58 m |
| Catch point on its rail | Friction 0.35; 1 MN/m sideways before it slides; swing damping 12 m·s | Chosen; the softness is a numerical choice |
| Arm swing | 25 m arms, 30° open, 9°/s | Length and place from 11, the rest chosen |
| Start of each scene | 4 km at 390 m/s; 1.7 km at 90 m/s | Chosen to match the burn times |
| Approach from the south, slope 1 in 10 | | Chosen |

## How well it matches

| | Real flights | LunCoSim | OpenModelica |
|---|---|---|---|
| Booster landing burn | 24 s (Flights 5 and 7) | 24.7 s | 24.4 s |
| Ship landing burn | 12 s (Flight 15) | 12.3 s | 12.3 s |
| Booster engines with one out | 5 seen on approach (Flight 16) | 12, 5, 2 | 12, 5, 2 |

The OpenModelica column flies the same models with a separate body and solver
(`tools/openmodelica`), so it checks the wiring and the integration, not the
assumptions. The burn times were targets while tuning; they are not predictions.

## Where it breaks

Found with `tools/openmodelica`:

- Booster: caught for dry masses from 275 to 319 t and in an 8 m/s crosswind.
- Ship: caught in a 6 m/s crosswind and at 145 t dry mass. It **misses** in a
  10 m/s crosswind and at 110 t. With a broadside drag coefficient of 0.85 it
  is caught but swings 9°, over the study's 6° limit.

These are limits of this guidance, not of the real vehicle.

## Left out

- Everything before the last kilometres: ascent, boostback, reentry, heating.
- Propellant slosh, bending of the hull, arms and tower.
- Engine exhaust hitting the ground, the mount or the tower; ground effect.
- Gusts and wind that changes with height; the wind is steady and starts calm.
- Contact between hull and tower. The hull touches only the arms and the ground.
- Separate engines: each ring's thrust acts on the centre line, so an engine out
  costs thrust but gives no sideways torque.
- Sensors and navigation errors: guidance knows the exact state.
