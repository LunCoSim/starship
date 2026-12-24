# The model

## Frame

Metres, origin on the ground under the Pad 2 launch mount (25.996766° N,
97.158042° W). X points east, Y up, Z south. The tower stands to the north and
its arms point south. Every body's +Y runs to its nose, with the origin at the
landing centre of mass. USD body velocities are in the body's own axes.

## The mission in six parts

| Part | Scene | Motion |
|---|---|---|
| Liftoff to the booster 4 km above the pad | `launch.usda` | Two point masses |
| Booster catch | `mission_booster_catch.usda` | Rigid body |
| Burn to orbit, insertion | `orbit.usda` | Point mass |
| 14 orbits | `coast.usda` | Orbit elements |
| Deorbit and reentry | `return.usda` | Point mass |
| Ship catch | `ship_catch.usda` | Rigid body |

`booster_catch.usda` is the same landing on its own, without going on to orbit.

Each part starts from fixed values close to where the one before ended. The
tests hold the gap: the launch must end near the booster scene's start and the
return near the ship scene's start. The ship flies on while the booster
lands, so the orbit part begins at T+6:29 where the launch part says the ship
is by then.

## What computes what

### Far flight

| Model | Computes |
|---|---|
| `LaunchFlight.mo` | Both stages to staging, then the booster: boostback, fall, steering to the pad |
| `ShipFlight.mo` | The ship: riding on the booster, burn to orbit, insertion, deorbit burn, reentry, belly-first fall |
| `OrbitCoast.mo` | The orbits: how the Earth's bulge turns them, the payload leaving |
| `HeatShield.mo` | Temperature through one tile and the steel behind it, at the hottest place |

The flights move a point mass in three dimensions over a round, turning Earth with
the pull of its bulge (J2) and the US Standard Atmosphere 1976. The nose angle is set by guidance, not by torques.
`sim/scripts/mission.rhai` puts the vehicles where the models say; it computes
no flight. Quiet stretches run up to 40 times faster, and the orbits 1200 times,
by a longer step of the models.

**Launch.** The stack climbs straight up for 10 s, then turns to the east-southeast
(100 degrees). Throttle drops after the largest air load, from 58 to 76 s. The engines
stop at 138 s and the ship leaves at 140 s. The booster turns over and burns 33, then 13
engines until its predicted fall ends at the pad.

**Orbit.** The ship steers into a plane tilted by 30.49 degrees and stops its engines
with the lowest point still inside the air; a second burn at the top rounds the orbit.
The plane is chosen so that the last orbit passes over the tower.

**Return.** One engine burns for 9.4 s over the southern Indian Ocean. The ship glides with its
belly at 51 degrees to the air stream. How far it goes is steered by how much of the lift points
up, against two glides flown beforehand (`tools/openmodelica/glides.py`); the side
it leans to steers left and right.

**Heat.** Heating follows Sutton and Graves for a 4.5 m sphere. It goes into a tile
of five layers, which radiates most of it away, and the rest warms the steel.

### Picture only

The shaders in `sim/shaders` draw what the models compute, and no model reads them.
Their colours, and the brightness at full thrust and at the largest heating, are set by eye.

| Shader | Draws | Follows |
|---|---|---|
| `entry_glow.wesl` | Glowing air on the tiled side, wake, hot tiles | `ShipFlight.heating_w_m2` and `HeatShield.surface_k` |
| `flame.wesl` | Engine flames: narrow with shock diamonds near the ground, a fan in space | Engines that burn, thrust and air pressure of the stage's flight model |
| `sky.wesl`, `haze.wesl`, `air.wesl` | Sky, stars, blue rim and veil over the ground | Camera height and sun |
| `hull_steel.wesl`, `heat_tiles.wesl` | Welded rings with a plain mirror picture of sky and ground, frost over the tanks, hexagonal tiles | Frost: propellant and air pressure of the stage's flight model |
| `smoke.wesl` | Dust and steam round the mount at liftoff and at a catch | `GroundDust.dust` and the stage's thrust |
| `mist.wesl` | Vapour off the frosted hulls on the way up | Propellant and air pressure of the booster's flight model |

Each stage has one flame and the ship one glow. A connection in the scene carries the
model's value to the shader at every step, so the picture changes as smoothly as the
model does. No script sets them. LunCoSim takes such a connection on the mesh that the
material is bound to, for a value that the material declares.

- **Flame.** Its radius goes with the square root of the engines that burn (the exit
  area adds up), its brightness with the thrust of each. The shape goes from the column
  to the fan with the logarithm of the air pressure. In the landing scenes
  `LandingEngines.mo` starts and stops the thrust itself. A far flight takes thrust at
  once; there `flame_engines` and `flame_thrust_n` follow with the same time constant,
  0.25 s, counted on screen in time-lapse.
- **Engine jets.** Near the nozzles each burning engine has its own jet, where the
  stage's shape has that engine (rings of 3, 10 and 20; the ship 3 and 3). They light
  from the middle outwards and merge into the one flame further down.
- **Flame light.** The lamp in the flame gives `flame_light_lm`: 0.02 % of the jet power
  as light, 200 lm for each watt of it, the values of LunCoSim's
  `LunCo.Propulsion.PlumePhotometry`.
- **Glow.** The air shines in proportion to the heating, full at 181.4 kW/m². The tiles
  shine as a black body at their outer face's temperature (Wien's law at 610, 550 and
  465 nm), with the colour of 1376 K at the peak. Both peaks are this flight's, from
  `tools/openmodelica/run.sh Return`; after a change to the return, read them again and
  set `PEAK_HEATING` and `PEAK_TILE` in `tools/build_scenes.py`.

**Known fault: the ground jitters at high speed.** LunCoSim smooths a scripted object
between two steps, but not in a step that takes it into another cell of its 2 km grid
([task](https://hyperdrive.lunco.space/r/1eb375ee-b3de-4f92-befb-145df50b4a4c), team
access). In reentry at 20x every step does. **Real time** in the panel makes it much rarer.
Both stages, their flames and cameras hang on one carrier (`Stack`), so they stay together;
in the launch the carrier has a plain parent (`Rig`) and no cell.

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
| Flame's start and end | 0.25 s | Chosen, as the landing engines' start |
| Flame length with n of N engines | (n/N)^(1/3) | Chosen, between separate jets (no change) and one merged jet (square root) |
| Flame is a full fan below | 403 Pa (38 km) | By eye |
| One engine's jet: widening, and where the jets have merged | 3.5 % of the way in air, 75 % in space; 30 to 55 nozzle radii | By eye |
| Steel's mirror picture | Blue sky, pale horizon, dark ground; 11000 cd/m² | By eye; the surroundings are not drawn again for it |
| Launch site's concrete, flame trench, tank saddles, walkways and pipes | 168 m by 176 m of concrete with joints every 12 m, a 15 m wide trench, three saddles a tank | By eye from aerial photographs; the tanks' places and sizes are the mapped ones |
| Dust and steam at liftoff and at a catch (`GroundDust.mo`, `smoke.wesl`) | Liftoff: full cloud at the thrust of 33 engines, builds in 4 s, spreads to 300 m and 140 m high, mostly sand-coloured. Booster catch: full cloud at 2.6e7 N, mostly white steam. Ship catch: full cloud at 2.4e8 N, so only wisps (its engines are some 100 m up). Exhaust reaches the ground from 320 m; the cloud thins in 16 s. Inside the cloud the flame itself is hidden and the cloud glows with the thrust | By eye from films of Flight 10's liftoff and Flight 16's catches (references 22, 23). Picture only: it puts no force on anything |
| Steel's mirror picture | Bright line at the horizon, blue above, dark land below, smooth, with only a trace of the rings of sheet | By eye from photographs of the stages |
| Tower's sections, decks, lift, hoist frame, lightning rod and the lattice of the fuelling arm | Eight sections of 17.25 m with both diagonals, rod to 163 m | By eye from photographs; height and footprint are the mapped ones |
| Flying camera `Sweep` of the landing scenes | From 118 m beside and 95 m above the stage, round it and down to 40 m above | Chosen for the picture |
| Flame's colour with the number of engines | Blue-violet and thin up to 3 engines, orange and dense from 20 | By eye from films of the catches |
| Ship's engine bay and the gas let out of its tanks in the landing burn | Dome, 24 stiffeners, pipes; a white puff 9 m wide from the leeward side, with the throttle | By eye from films. Picture only |
| Look-up camera `Below` of the landing scenes | 74 m from the mount on the ground | Chosen for the picture |
| Sun over the site | From the date: liftoff at JD 2461396.384028 plus each scene's mission time, with NOAA's solar position equations in `tools/build_scenes.py` | The far scenes also carry the date, and LunCoSim's ephemeris aims their light. The landing scenes have no sky of their own, so the builder writes the same direction into them. The values agree with the earlier hand-set ones to about a degree |
| Steel's picture of the land, and the sun's line along the hull | Patches of green and brown below the horizon; a bright line where the hull faces halfway between sun and eye | By eye. The patches are noise, not the real ground |
| Plume in thin air | Pale core, violet body, cyan edge, streaks | By eye from films |
| Catch pins' brackets and fairings | | Sizes by eye. The pins' places are those of `CatchArms.mo` |
| Frost on the tanks (`hull_steel.wesl`) | White over the tanks' length (booster -23.5 to 38 m, ship -17 to 9 m along the hull) while a stage holds more than 30 % of its propellant, gone below 2 %; a quarter of it is left in thin air (below 200 Pa); a thin frost at any time | By eye from the same films: the stack is white at liftoff and bare steel at the catches. The share of propellant is the flight model's |
| Vapour off the frosted hulls on the way up (`mist.wesl`) | On both stages of the launch, as much as the booster's tanks are full and the air is thick (pressure to the power 0.7); runs down the hull at 9 m/s, up to 5 m wide | By eye from the same films. Picture only |
| Flame's motion | Eddies at 300 m/s, streaks at 1400 and 2100 m/s, flicker of a tenth | By eye |
| Fins and flaps in the far flight | 20 degrees at a nose turn of 0.06 rad/s | Chosen: they show the steering the point-mass model does; it has no surfaces of its own |
| Ship's fairings, cable runs and payload door; booster's cable runs and engine shield | | Sizes by eye |
| Flaps under power and in orbit | 29 and 9 degrees from straight out | Chosen |
| Steel's dark side and sun glint | Mirror picture down to 16 % away from the sun; the sun as a narrow bright line | By eye: the mirror picture is not lit by anything, so the shading is added by hand |
| Heat shield from far | Rows every 1.8 m, patches of lighter and darker tiles, eight pale tiles in a thousand | By eye |
| Flaps' shape | Rounded bodies, 0.48 m thick at the hinge and 0.2 m at the tip; the forward pair follows the nose | By eye |
| Hot-staging ring | Two round rims and 24 pairs of struts 0.13 m wide | By eye |
| Grid fins | 6 m square lattices of 8 by 10 cells, 0.3 m deep | By eye |
| Camera that leaves the ship (`Pull`) | From 170 m to 8000 km, e times as far every half second, starting 15 s into the scene | Chosen for the film; further out LunCoSim's Earth loses its land |
| Grid fins' turn on screen | 20 degrees at the guidance's full demand | Chosen; the force is in `CatchAero.mo` and does not use the angle |
| Ground pictures from high up | 40 km and 500 km squares, on a sphere 10 % flatter than the Earth | Reference 12b; flatter so that it stays above LunCoSim's globe |
| Age of the booster's values at the riding ship | 0.53 steps of 1/60 s | Measured: the ship stood that share of a step's way behind its place |
| Ship's size in the view from space | 12000 times | Chosen, so that it can be seen |
| Fuelling arm on the tower, four lamp masts | | Placed by eye; not in the map data |
| Ground pictures | Contrast 1.25, colour 1.35, brightness 0.86 of the sources | By eye: the sources are pale |
| Light from a flame | 0.02 % of the jet power, 200 lm/W | LunCoSim's `PlumePhotometry` defaults |
| Light of the hot air | In proportion to the heating | Chosen; the true light rises faster with speed |

### Far flight

| Quantity | Value | Basis |
|---|---|---|
| Booster propellant | 2883 t | Fitted to the published times. Below the 3650 t the tanks hold (9): with full tanks and published thrust the booster cannot reach staging so early |
| Ship propellant at staging | 1042 t of 1500 t | Fitted, to arrive in orbit with what the return needs |
| Payload | 40.9 t | 37.5 t for 22 satellites on Flight 15 (7), scaled to the 24 of Flight 16 (16) |
| Throttle on the way up | 80 %, 58 % from 58 to 76 s, 65 %; ship 60 % | Fitted to the times of 16 |
| Boostback | 33, then 13 engines at 42 % | Times of 16; the rest chosen |
| Drag of the falling booster | 1.89 times the engines-first value of 8 | Fitted: it flies at an angle with grid fins out |
| Ship drag area in reentry | 870 m² above Mach 3 with the belly square, 440 m² below 0.8 | Fitted to the times of 16 |
| Belly to the air stream | 51° | Chosen: a lift to drag ratio of 0.81, against 0.70 in 16 |
| Deorbit burn | 9.4 s, one engine at 40 % | 10 s (16); one engine (1) |
| Tile | 40 mm of LI-900 (17) on 3.97 mm of steel (18) | Thickness chosen; SpaceX's own tile data are not published |
| Heating at the hottest tile | That of a 4.5 m sphere, head-on | Chosen; nose tip and flap edges are hotter |

## How well it matches

### Far flight

| | Flight 16 (16) | LunCoSim |
|---|---|---|
| Largest air load | 0:58 | 0:56.9, 38 kPa |
| Boostback ends | 3:02 | 3:02 |
| Booster's landing burn starts | 6:04 | 6:06 |
| Ship engines stop | 8:08 | 8:08.05 |
| Insertion burn | 25:56 to 26:16 | 25:58 to 26:16 |
| Orbit | 275 km, 89.59 min, 30.49° | 271 x 263 km, 89.55 min, 30.53° |
| Orbits | 14 | 14.17 from insertion to deorbit burn |
| Height at "entry", 22:10:01 | not given | 81.2 km |
| Slowing through the speed of sound | 22:29:07 | 22:29:36 |
| Landing burn starts | 22:31:51 | 22:31:58 |

OpenModelica with a Runge-Kutta method flies the same models to the same place: the
handover to the ship's landing is at 81107 s in both. Its Euler method is wrong
by up to 600 km, because one step then covers up to 0.7 s of flight.

The hottest tile reaches 1100 °C and the steel behind it 165 °C. Without a tile the steel
reaches 1104 °C, far above what it can bear, and the test must report it. NASA reused LI-900
up to 1317 °C (17); the steel is said to stand 820 to 870 °C (19).

With 4 t more or less mass, or 30 m² more or less drag area, the ship still reaches the start of its landing.

Known differences from the real flight:

- **The booster starts with 770 t less propellant than its tanks hold.** Either it
  was not full, or it is heavier or throttled differently than assumed here.
- **The ship turns subsonic half a minute late** and its landing burn starts a few seconds late.
- **The approach.** The reentry comes from the west over Mexico; the landing scene brings the
  ship in from the south over its last 1.7 km.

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

- Attitude control and propellant settling in the far flight. Its engines give their thrust at
  once; only the flame starts and ends gradually.
- Heat flowing sideways between tiles, gaps, melting, and heating of flaps and nose tip.
- Air drag in orbit, and the pull of the Moon and the Sun.
- Propellant slosh, bending of the hull, arms and tower.
- Engine exhaust hitting the ground, the mount or the tower; ground effect.
- Gusts and wind that changes with height; the wind is steady and starts calm.
- Contact between hull and tower. The hull touches only the arms and the ground.
- Separate engines: each ring's thrust acts on the centre line, so an engine out
  costs thrust but gives no sideways torque.
- Sensors and navigation errors: guidance knows the exact state.

## Changing the flight

Each part starts from numbers in `tools/build_scenes.py`, because LunCoSim cannot yet
hand values to the next scene
([task](https://hyperdrive.lunco.space/r/5e3cf031-dbea-4f47-ad5d-df176d30c2ac), team access).
After a change in `LaunchFlight.mo` or `ShipFlight.mo`:

1. Run `tools/test.sh launch`. Its log prints where the ship is at the booster's catch; put that into `CLIMB`.
2. Rebuild (`tools/build.sh`), run `tools/test.sh orbit`, and put its end into `COAST`.
3. The same with `coast` and `ENTRY`, then run `return`.
4. If the drag, mass or lift of the ship changed, run `tools/openmodelica/glides.py` for new reference glides.
