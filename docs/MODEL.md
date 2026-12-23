# The model

## Frame

Metres, origin on the ground under the Pad 2 launch mount (25.996766° N,
97.158042° W). X points east, Y up, Z south. The tower stands to the north and
its arms point south. Every body's +Y runs to its nose, with the origin at the
landing centre of mass. USD body velocities are in the body's own axes.

## The mission in five parts

| Part | Scene | Motion |
|---|---|---|
| Liftoff to the booster 4 km above the pad | `launch.usda` | Two point masses |
| Booster catch | `mission_booster_catch.usda` | Rigid body |
| Burn to orbit, insertion | `orbit.usda` | Point mass |
| Deorbit and reentry | `return.usda` | Point mass |
| Ship catch | `ship_catch.usda` | Rigid body |

`booster_catch.usda` is the same landing on its own, without going on to orbit.

Each part starts from fixed values close to where the one before ended. The
tests hold the gap: the launch must end near the booster scene's start and the
return near the ship scene's start. The ship flies on while the booster
lands, so the orbit part begins at T+6:49 where the launch part says the ship
is by then.

## What computes what

### Far flight

| Model | Computes |
|---|---|
| `LaunchFlight.mo` | Both stages to staging, then the booster: boostback, fall, steering to the pad |
| `ShipFlight.mo` | The ship: riding on the booster, burn to orbit, insertion, deorbit burn, reentry, belly-first fall |

Both move a point mass in one plane over a round, turning Earth with the US
Standard Atmosphere 1976. The nose angle is set by guidance, not by torques.
`sim/scripts/mission.rhai` puts the vehicles where the models say; it computes
no flight. Quiet stretches run up to 30 times faster by a longer step of
the models.

**Launch.** The nose turns at 0.55 degrees a second after 10 s. All engines
but five stop at 139 s, the ship lights its six and leaves at 141 s. The booster turns
over and burns 33 engines at lowest throttle until its predicted fall ends at the pad.

**Return.** One engine burns for 9 s. The ship enters with its belly turned
25 degrees from the air stream and holds its range by how much of the lift points up.

### Landing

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
The tilt is worked out from the thrust the engines really give, which at lowest
throttle is more than a light ship asks for, and it allows for the wind's push.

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

### Far flight

| Quantity | Value | Basis |
|---|---|---|
| Booster and ship propellant | 3650 t, 1500 t | 9 |
| Payload | 41 t, gone before the return | Chosen; not published |
| Throttle on the way up | 92 %, 75 % from 50 to 68 s; ship 82 % | Tuned to the times of 7 |
| Boostback | 33 engines at 40 % | 32 of 33 burned on Flight 15 (7); throttle chosen |
| Drag of the falling booster | 1.88 times the engines-first value of 8 | Tuned: it flies at an angle with grid fins out |
| Ship drag area in reentry | 670 m² above Mach 3, 380 m² below 0.8 | Tuned to the entry time of 7 and the fall speed of 8 |
| Belly turned from the air stream | 25° | Chosen |
| Propellant at the deorbit burn | 33 t | Chosen, to leave the landing scene its 30 t |
| Deorbit burn | 9 s, one engine at 40 % | 10 s on Flight 15 (7); one engine on Flight 16 (1) |

## How well it matches

### Far flight

| | Flight 15 | LunCoSim | OpenModelica |
|---|---|---|---|
| Largest air load | 0:58 | 1:12, 29.5 kPa | 1:12 |
| Boostback ends | 3:02 | 2:58 | 2:58 |
| Ship engines stop | 8:09 | 8:10 | 8:10 |
| Orbit | 278 x 276 km | 277 x 272 km | 277 x 272 km |
| 120 km down to the landing scene | 21.5 min | 21.1 min | 21.4 min |

Known differences from the real flight:

- **The largest air load comes 14 s late.**
- **Deorbit burn to reentry takes 27.5 min** instead of 35.
- **Too much propellant is left in orbit.** The ship arrives with 127 t and the
  return starts with 33 t. The ship's real dry mass is not
  published and is probably higher than the 126 t used here.
- **The path is flat and runs due east.** The real orbit is tilted by 30.5°, so
  the ground below differs, and the ship reaches the landing scene from the
  west while that scene brings it in from the south.

### Landing

| | Real flights | LunCoSim | OpenModelica |
|---|---|---|---|
| Booster landing burn | 24 s (Flights 5 and 7) | 24.7 s | 24.4 s |
| Ship landing burn | 12 s (Flight 15) | 12.4 s | 12.3 s |
| Booster engines with one out | 5 seen on approach (Flight 16) | 12, 5, 2 | 12, 5, 2 |

The OpenModelica column flies the same models with a separate body and solver
(`tools/openmodelica`), so it checks the wiring and the integration, not the
assumptions. The burn times were targets while tuning; they are not predictions.

## Where it breaks

Found with `tools/openmodelica`:

- Booster: caught for dry masses from 250 to 340 t and in crosswinds up to
  25 m/s, the strongest tried.
- Ship: caught in a 14 m/s crosswind, at 100 to 155 t dry mass and with a
  broadside drag coefficient from 0.5 to 1.0. In a 16 m/s crosswind it hits the
  rails at 9 m/s, and at 18 m/s it **misses**: nothing corrects its drift before
  the engines start. At 165 t it lands too hard (3.8 m/s).

These are limits of this guidance, not of the real vehicle.

## Left out

- The 14 orbits between insertion and deorbit burn: the clock jumps over them.
- Attitude control, engine start-up and propellant settling in the far flight.
- Heat shield and glow in reentry. Heating is computed (215 kW/m² at most, on a
  4.5 m sphere) but changes nothing.
- Propellant slosh, bending of the hull, arms and tower.
- Engine exhaust hitting the ground, the mount or the tower; ground effect.
- Gusts and wind that changes with height; the wind is steady and starts calm.
- Contact between hull and tower. The hull touches only the arms and the ground.
- Separate engines: each ring's thrust acts on the centre line, so an engine out
  costs thrust but gives no sideways torque.
- Sensors and navigation errors: guidance knows the exact state.

## Stand-ins for LunCoSim faults

In a window, LunCoSim 0.6.0-nightly.184.1 refuses to change shader values
([task](https://hyperdrive.lunco.space/r/0c5b8c67-42b9-4e20-95a2-2cf883659384),
team access). Until that is fixed `tools/build_scenes.py` adds a black sphere for the sky in
space (`Space`) and plain flames (`Glow`). They are picture only. Recordings
made offscreen show the better flames.
