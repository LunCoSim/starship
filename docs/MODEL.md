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

In the mission each part starts in the state in which the one before ended:
`mission.rhai` gives it to the next scene with `OpenTwinScene`.

| From | To | What is handed over |
|---|---|---|
| Launch | Booster's landing | The booster's place, speed, attitude and propellant |
| Orbit | Coast | Time, propellant and the orbit, worked out from place and speed |
| Coast | Return | Time, place, speed and propellant |
| Return | Ship's landing | The ship's place, speed, attitude and propellant |

Two things are not handed over:

- **The ship's climb after the booster's landing.** The ship flies on while the
  booster lands, and the landing scene does not compute it. So the orbit part always
  starts from fixed numbers: T+6:29, where the launch part says the ship is by then.
- **How fast a hull turns as its landing begins.** The far flight's models do not
  give it, so a landing starts without a turn.

The clock on the panel of a landing starts at T+6:00 or T+22:31:46, within about
a second of the end of the flight before it.

A scene opened on its own starts from its own fixed numbers, close to where the
part before ends. The tests use those too, and hold the gap: the launch must end
near the booster scene's start and the return near the ship scene's start.

## What computes what

### Far flight

| Model | Computes |
|---|---|
| `LaunchFlight.mo` | Both stages to staging, then the booster: its turn, boostback, coast, fall, steering to the pad |
| `BoosterPilot.mo` | The booster's hull, which its engines, gas jets and grid fins turn |
| `ShipFlight.mo` | The ship: riding on the booster, burn to orbit, insertion, deorbit burn, reentry, belly-first fall |
| `OrbitCoast.mo` | The orbits: how the Earth's bulge turns them, the payload leaving |
| `HeatShieldTile` of LunCoSim's `LunCo.Effects` | Temperature through one tile and the steel behind it, at the hottest place |

The flights move a point mass in three dimensions over a round, turning Earth with
the pull of its bulge (J2) and the US Standard Atmosphere 1976. The path model says where
the nose shall point; both hulls are then turned there by torques (*Steering*, below).
`sim/scripts/mission.rhai` puts the vehicles where the models say; it computes
no flight. Quiet stretches run up to 40 times faster, and the orbits 1200 times,
by a longer step of the models.

**Launch.** The stack climbs straight up for 10 s, then turns to the east-southeast
(107.5 degrees, the direction of the sea area closed for the launch, 36, and the direct way into the orbit's plane). Throttle drops after the largest air load, at 58 s. All but five engines
stop at 138 s. The ship lights its three outer engines at 138.9 s and the inner three at 139.4 s, while it still stands on
the booster, and leaves at 140 s; its exhaust slows the booster. The booster's five engines, now swivelled, swing its nose up and over
backwards. Its middle ring lights at 145 s and all 33 burn at 146 s, halfway through the turn; then 13 burn until the predicted fall ends
at the pad. Coasting up, gas jets turn the booster on round until its tail points into the air that comes.

**Orbit.** The ship steers into a plane tilted by 30.49 degrees and stops its engines
with the lowest point still inside the air; a second burn at the top rounds the orbit.
The plane is chosen so that the last orbit passes over the tower.

**Return.** One engine burns for 9.4 s over the southern Indian Ocean. The ship glides with its
belly at 51 degrees to the air stream. How far it goes is steered by how much of the lift points
up, against two glides flown beforehand (`tools/openmodelica/glides.py`); the side
it leans to steers left and right.

**Steering, booster.** `BoosterPilot.mo` turns a hull with inertia, as follows. The 13 inner engines swivel by up to 15 degrees. Four gas
vents near the top push it sideways and small ones roll it, in pulses of 0.1 to 0.35 s, two a second; how long follows the error. The three grid fins catch the air. A hull that stands askew
in the air is pushed round by it, and the fins hold it there: that lift steers the booster to the pad. The same behaviour
tree says which of the three may work: gas until the air pushes with 700 Pa, then fins.

**Steering, ship.** LunCoSim's `AttitudePilot` turns the ship's hull, which has inertia, towards the attitude that the path
asks for, and gusts push it off. While engines burn they swivel and hold it. In space, pulses of cold gas turn it, longer ones the further it is off. In the
fall the four flaps do. `sim/scripts/sequence.rhai` is a behaviour tree over the phases of the flight that decides which of
them steers: flaps take over from the gas jets when the air pushes with 100 Pa. The path is still that of a point: the few
degrees that the hull is off do not change it. In time-lapse the gas jets are drawn only at true speed.

**Heat.** Heating follows Sutton and Graves for a 4.5 m sphere. It goes into a tile
of five layers, which radiates most of it away, and the rest warms the steel.

### Sound and shaking

LunCoSim's `LunCo.Acoustics` follows the thrust, engines, air and mass of every flight. Nothing in the flight reads it back.

| Model | Computes |
|---|---|
| `UnsteadyCluster` (`LunCo.Propulsion`) | What the engines really blow out: they light and stop in three groups, and burn unevenly. The flame, the sound and the shaking all take it from here, so they flicker together |
| `RocketNoise` | What the ground cameras and a camera beside a stage hear: later, weaker, and nothing in space. Also the slow pressure of the engines' gas and the stage's body, `wave_pa`. The bang of engines that light and the boom of the booster on its way in come out of it by themselves: the boom reaches the camera `Beach` 12 s into the landing scene, and the engines are heard after it. The ship is slower than sound in its landing scene and brings none |
| `HullVibration` | How engines and passing air shake each hull and the camera fixed to it. Until staging both stages are one hull |
| `GroundShake`, `TripodShake` | How the pressure under the engines, waves in the ground, gas and sound shake a camera on the ground |

The scripts turn the cameras by these values. An onboard camera shows its shift, some millimetres, as the turn that moves
the picture of a hull 15 m away as far. The cameras that fly beside a stage do not shake.

### Picture only

The shaders in `sim/shaders` and the effects of LunCoSim's library (`components/environment`) draw what the
models compute, and no flight model reads them. Their colours and the brightness at full thrust are set by eye.

| Shader or effect | Draws | Follows |
|---|---|---|
| Library's `entry_glow.usda` | Glowing air on the tiled side, wake, hot tiles; its `Shield` is the tile of the heat check. The hull is a round body with a pointed nose, without flaps | `ReentryAir.mo`: air density and the ship's velocity in its own axes, from `ShipFlight.mo` |
| `flame.wesl` | Engine flames: narrow with shock diamonds near the ground; in space gas that flies straight on, thins with the square of the distance and has no edge; the flame ends where it meets the ground | Engines that burn, their thrust and its unevenness, now and a moment ago, from the library's `UnsteadyCluster`: starts, stops and lumps fly out through the plume at the gas's speed; its shape, density and light from `ClusterPlume`. On the stack the ship's flame ends at the booster's dome and leaves through the open ring; as the gap grows it flows round the booster (`ShipFlight.room_m`) |
| `hull_steel.wesl`, `heat_tiles.wesl` | Welded rings with a plain mirror picture of sky and ground, frost over the tanks, hexagonal tiles | Frost: propellant and air pressure of the stage's flight model |
| Library's `ground_cloud.usda` | Dust and steam round the mount at liftoff and at a catch, and the flame that spreads over the ground under them | The stage's thrust and height, and `ClusterPlume.splash_m` and `radius_m` |
| Library's `vent_plume.usda` | Cold gas out of tanks and engine bays in damp air: on the pad until liftoff, and through both landings | `TankVents.mo`: flow from the engines that burn, and the air that passes the hull |
| Library's `cold_gas_jet.usda` | The gas jets that turn both stages in space: each pulse flies off as a puff. Length of the pulses, size and speed of the frozen flakes and the vents' exit Mach number of 3 are assumed | Valves of `BoosterPilot.mo` and `AttitudePilot` |
| Library's `tank_fog.usda` | Fog off the frosted hulls on the way up | `FogAir.mo` of each stage, and the air pressure and speed of the booster's flight |

Each stage has one flame and the ship one glow. A connection in the scene carries the
model's value to the shader at every step, so the picture changes as smoothly as the
model does. No script sets them. LunCoSim takes such a connection on the shape that the
material is bound to, for a value that the material declares.

The sky, the stars and the haze are LunCoSim's own air of the Earth, which the scenes name.

The gases are volumes: a material on `outputs:volume` that fills a plain cylinder or, for the
entry glow, a sphere. Their shaders give physical light. The flames were judged by
eye with the scenes' camera (f/11, 1/250 s, ISO 100), where a value of 1 is 36300 cd/m²: that
is `luminance_cd_m2`. Cloud, vapour and fog are lit by the scene's sun: in full light they
are as bright as a white surface that faces it. `EntryShockLayer` of the library turns the heating into
the luminance of the hot air.

For the path tracer each gas is a function of the place (`medium_at`). It leaves out the
glow of the hot tiles and the white discs in the engines' mouths, which are surfaces and no
gas. The models of the library's effects also move their patterns, in both renderers. The tongues of the
flames in air move with the scene's time in the rasterizer, and stand still in the path tracer.

Two models work out what two of these shaders draw. Like the shaders they put no force on
anything, and no other model reads them.

**Shape of the flames.** `ClusterPlume` of LunCoSim's `LunCo.Propulsion` takes the engines that burn, their thrust, the
air's pressure, the pressure of the stream that passes the stage and the height above the ground. The chamber holds 350 bar at full thrust,
and less in proportion. A nozzle whose exit has 34.34 times the area of its throat lets gas
with a ratio of specific heats of 1.2 out at Mach 4.13 and at 1/395 of the chamber's
pressure: 0.89 bar at full thrust. Where the air's pressure is higher, the air squeezes the
jet; where it is lower, the jet spreads. From there on these are textbook relations:

| Value | From |
|---|---|
| Mach number of the gas once it has the air's pressure, and the area of its stream | Expansion without loss from the chamber |
| Radius of the merged jet | That area, for all burning engines together |
| Turn of the jet's edge at the nozzle's lip | Prandtl-Meyer angle between the two Mach numbers |
| Spacing of the shock diamonds | Prandtl and Pack: 1.306 √(M² − 1) jet diameters (reference 28) |
| Length of the supersonic core | Lau, Morris and Fisher: 4.2 + 1.1 M² diameters of the merged jet (reference 27) |
| Gas at the nozzles | Expansion without loss from 350 bar and 3600 K: at full thrust 0.89 bar, 1330 K, 3170 m/s |
| Density of the gas in space | Falls with the square of the distance and, beside the axis, with the 4.1th power of the cosine of the angle (reference 43) |
| Where the air ends the free expansion | 0.67 throat diameters times the root of chamber pressure over the air's; the barrel's radius is 0.4 of that (references 44, 45) |
| Light of the gas near the nozzles | Square of the chamber's pressure against full throttle: light from molecules that meet |
| Grains far out | 1 % of the exhaust freezes; the light they stop follows from the flow by the library's `grainVeil`, the same law as for the gas jets. All 33 engines give some 580 times as much gas as one of the booster's vents |
| Flame that shows | 1.3 cores, by eye from films |
| Flame on the ground | Half of the flame's length that is left where it meets the ground, by eye |

For the booster's climb (`tools/openmodelica/run.sh Launch`, columns `plume.*`):

| | Liftoff | 30 s, 2.6 km | 60 s, 12 km | 90 s, 28 km | Staging, 63 km |
|---|---|---|---|---|---|
| Exit pressure against the air's, with the stream's | 0.72 | 0.87 | 1.6 | 11 | 380 |
| Jet's radius against the exit's | 0.88 | 0.95 | 1.2 | 2.6 | 11 |
| Diamonds of one engine's jet (m) | 5.7 | 6.3 | 8.8 | 24 | 147 |
| Supersonic core (m) | 131 | 158 | 231 | 728 | 6010 |
| Shock that ends the free expansion (m) | 13 | 16 | 22 | 56 | 330 |

At liftoff the flame that shows is 171 m long and spreads 76 m over the ground; 8 s after
liftoff, with the nozzles 180 m up, it no longer reaches the ground. Three landing engines
at 73 % give a core of 39 m and a flame of 51 m. In air `flame.wesl` draws no flame longer than
190 m for the booster. In space the gas fills a room 1500 m long and 1400 m wide and fades out towards its walls; the
real plume goes on far beyond.

**Fog off the tanks.** The library's `ColdWallFog` works out the fog that damp air makes on a frosted tank
wall, as breath does on a cold day. Air that touches the frost (110 K) is cooled right
down and leaves its water there. Mixed with the air round it, it gives air that is colder
but still carries most of its water, and what that air cannot hold as vapour condenses
(saturation by the Magnus formula, reference 26; the heat that condensing gives off is
allowed for). The mix with the most fog has about a third of fully cooled air. Kunkel's
fit (reference 25) gives the light that fog of so much water stops. The cooled air is
heavier and falls down the wall as a turbulent layer (Eckert and Jackson, reference 24);
in flight the air stream sweeps the layer along instead (turbulent layer on a flat plate,
0.37 x Re^(-1/5)). Past the wall the layer takes in dry air, and the fog is gone when
the mix has become too thin to hold any. Higher up the air holds less water, and air
stopped against the hull is warmed by its own speed. For the booster (columns `fog.*`):

| | On the mount | 10 s, 0.3 km | 20 s, 1.1 km | 30 s, 2.6 km | 40 s, 4.8 km | 50 s, 7.9 km |
|---|---|---|---|---|---|---|
| Water in the thickest fog (g/m³) | 10 | 9 | 6.4 | 3.3 | 1.0 | 0 |
| Light lost in a metre of it | 1.1 | 1.0 | 0.74 | 0.41 | 0.15 | 0 |
| Layer at the wall's lower end (m) | 1.1 | 0.56 | 0.43 | 0.36 | 0.31 | |
| Speed along the hull (m/s) | 7 | 37 | 79 | 129 | 188 | |
| Lasts past the wall (m) | 31 | 13 | 6 | 3 | 1.6 | |

A natural fog holds 0.05 to 0.5 g/m³, so this one is far thicker, as the white streams
off a fuelled rocket are. The library's `mist.wesl` draws the layer and a breeze that
carries the fog off one side.

- **Flame.** Its radius goes with the square root of the engines that burn (the exit
  area adds up), its brightness with the thrust of each. The shape goes from the column
  to the fan with the logarithm of the air pressure. In the landing scenes
  `LandingEngines.mo` starts and stops the thrust itself. A far flight takes thrust at
  once; there `flame_engines` and `flame_thrust_n` follow with the same time constant,
  0.25 s, counted on screen in time-lapse.
- **Engine jets.** Near the nozzles each burning engine has its own jet, where the
  stage's shape has that engine (rings of 3, 10 and 20; the ship 3 and 3). They light
  from the middle outwards and merge into the one flame further down.
- **Engines that swivel.** In the landing scenes each landing engine (the booster's 13,
  the ship's 3) turns on its own pivot above its throat: all the same way by the gimbal
  angles of `LandingEngines.mo`, and each up to 3° round the stage's axis by the roll
  demand, which is how that model makes its roll torque. The flame turns with them.
- **Flame light.** The path tracer lights the surroundings with the flame itself. For the
  rasterizer the lamp in the flame gives `flame_light_lm`: 0.02 % of the jet power
  as light, 200 lm for each watt of it, the values of LunCoSim's
  `LunCo.Propulsion.PlumePhotometry`.
- **Glow.** The air shines in proportion to the heating. The tiles shine as a black body at
  their outer face's temperature, less where the stream meets them at an angle.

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
| `LandingEngines.mo` | Raptor's and the booster's numbers in LunCoSim's `GimballedCluster`: thrust with start-up lag, throttle and gimbal limits, engines that do not light, propellant, mass, inertia |
| `StageAero.mo` | The stage's numbers in LunCoSim's `standardAtmosphere1976`, `SlenderBodyDrag` and `ControlSurfaces`: axial drag over Mach number, cross-flow drag, control surfaces, rate damping, wind |
| `CatchArms.mo` | Arm swing, sprung rails under both catch points, side bumpers, friction, caught or missed |
| `WrenchSum` of LunCoSim's `LunCo.Actuation` | Adds all loads in world axes |

**Booster guidance.** The burn starts when the speed meets a braking curve:
42 m/s² down to 60 m/s, 8 m/s² to 15 m/s, 1.3 m/s² to the rails. Engines go
13, 5, 3; with one centre engine out 12, 5, 2.

**Ship guidance.** The ship falls belly first at about 88 m/s, starts three
engines 620 m above the catch, flips on them and on its flaps, and goes from 3 to 2 to 1 engine: 13 m/s²
down to 32.6 m/s, 4.3 m/s² to 2.5 m/s, 1.7 m/s² to the rails. Where two engines at
lowest throttle push more than the second part asks (a ship of 110 t dry mass), it
burns one engine there instead.

**Speed profile.** Both stages follow a planned speed for each height, with the planned
deceleration fed in ahead. A vehicle slower than planned gets less of that deceleration,
by the square of its speed against the planned one; fed in full, it held a slow, light
ship hovering 0.4 m above the rails until its propellant was gone.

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
| Fin and flap drives | Lag of 0.12 s, full travel in 0.5 s | Chosen |
| Centre of mass above the engines | 25 m, 20 m | Estimate for nearly empty tanks |
| Rails | 118 m high, 6 and 3 MN/m each | Chosen; the booster's base hangs at 58 m |
| Catch point on its rail | Friction 0.35; 1 MN/m sideways before it slides; swing damping 12 m·s | Chosen; the softness is a numerical choice |
| Arm swing | 25 m arms, 30° open, 9°/s | Length and place from 11, the rest chosen |
| Start of each scene | 4 km at 390 m/s; 1.7 km at 90 m/s | Chosen to match the burn times |
| Approach from the south, slope 1 in 10 | | Chosen |
| Engines' start and end | Three groups, 0.2 s apart; an engine is there after 0.04 s and gone after 0.12 s. The lamp that stands for the flame's light follows in 0.25 s | Groups by eye from films; times assumed |
| Uneven burning | 3 % of an engine's thrust, 0.7 of its square slower than 0.06 s; what shows in space varies 12 times as much | Assumed |
| Frozen exhaust | 1 % of it, grains of 1 µm | Assumed, as for the gas jets |
| Flame that shows | 1.3 lengths of the supersonic core. Where it meets the ground, half of the length that is left spreads over the ground, which is taken as flat | By eye from films. The core's length is `ClusterPlume`'s. The real pad's trench steers the flame along itself |
| Stream on the plume | Half of the passing air's dynamic pressure adds to the air's own | Assumed: a mean over the plume's front and side |
| Gas in space: bright root, wide glow, rays, faint shell | Glow with the density and its square; brightness of each by eye | By eye from NASA's photographs of a Falcon 9 climbing (reference 46) |
| Gas jets of both stages | Room 180 m long, 110 m radius; rays along the jet; grains 0.15 µm across, which look blue | By eye from photographs of the Shuttle's thrusters (reference 46) |
| Push of the falling booster on the air | 3.2 times its drag over its speed | Fitted to the 340 Pa measured 9.7 km from the first catch (reference 48); the strength of the engines' bang follows from their gas, and no measurement of it is published |
| Flame is a full fan | Where the jet has widened to 9 times its exit radius (some 60 km) | By eye; the widening is `ClusterPlume`'s |
| Engine's chamber, nozzle and gas (`ClusterPlume`) | 350 bar at full thrust; exit area 34.34 throats, exit radius 0.65 m; ratio of specific heats 1.2 | Assumed: no figure for Raptor 3's chamber or nozzle is published. 34.34 is the ratio of the first Raptor (9); 350 bar was claimed for a test in 2023; the radius is by eye from pictures. The ratio of specific heats is a usual value for the exhaust of methane and oxygen. Every engine is taken as a sea-level one, the ship's vacuum engines too |
| One engine's jet: widening, and where the jets have merged | 3.5 % of the way in air, 75 % in space; 22 to 55 nozzle radii; a clear edge for up to 3 engines in air, none from 20 | By eye |
| Flame's edge and end in air | The edge waves by a quarter of the flame's width in long tongues (7 to 10 flame radii long); over its last half the flame draws in to a fifth of its width and fades out. In thin air the plume is smooth, with fine streaks | By eye from films |
| Lumps of the dust cloud | Four layers of noise, each turned its own way and bent by a slower noise, so that the noise's square cells do not show from above | By eye |
| Shade inside the dust cloud | The cloud between a point and the sun, summed over three steps that end 8 m, 24 m and 56 m away | By eye: one look 30 m away gave shade with straight edges |
| Steel's mirror picture | Blue sky, pale horizon, dark ground; 17000 cd/m² | By eye; the surroundings are not drawn again for it |
| Launch site's concrete, mount, flame trench, blast walls, pipe racks, tank saddles and walkways | 142 m by 176 m of concrete with joints every 12 m. The mount is a block of concrete, closed to the north, east and west; the flame leaves to the south down a ramp between walls that slope from 11 m to the ground over 47 m. Black walls up to 8.5 m high along the west side, with a gap for the road. Black pipe racks and a dark shed by the tanks; upright tanks 24 m high | By eye from two pictures of Pad 2 with the ship in the arms (38); the tanks' places and sizes are the mapped ones. Which way the real trench leaves the mount was read from one picture only |
| Dust and steam at liftoff and at a catch (library's `GroundCloud`, `smoke.wesl`) | Liftoff: full cloud at the thrust of 33 engines, builds in 4 s, spreads to 300 m and 140 m high, mostly sand-coloured. Booster catch: full cloud at 2.6e7 N, mostly white steam. Ship catch: full cloud at 2.4e8 N, so only wisps (its engines are some 100 m up). Exhaust reaches the ground from 320 m; the cloud thins in 16 s. Seen from the side the flame inside the cloud is hidden; seen from above, down the jet, it shows, and the jet keeps a shaft of 3 jet radii clear. While the flame reaches the ground the cloud glows from inside as far as the flame spreads | By eye from films of Flight 10's liftoff and Flight 16's catches (references 22, 23). Picture only: it puts no force on anything |
| Steel's mirror picture | Bright line at the horizon, blue above, dark land below, smooth, with only a trace of the rings of sheet | By eye from photographs of the stages |
| Tower's sections, decks, lift, hoist frame, lightning rod and the lattice of the fuelling arm | Eight sections of 17.25 m with both diagonals, rod to 163 m | By eye from photographs; height and footprint are the mapped ones |
| Colours of the tower, arms and mount | Mid-grey lattice, dark grey arms and carriage (the arms open trusses, as films from below show them: reference 39), galvanised decks and stairs, pale sheets in two tones round the lowest 57.5 m and the top 16 m, three bright pipes up the west side; mount of pale concrete with a ring of steel | By eye from pictures of Pad 2 (38); the arms and the fuelling arm also from 30 |
| Flying camera `Sweep` of the landing scenes | From 118 m beside and 95 m above the stage, round it and down to 40 m above | Chosen for the picture |
| Flame's colour | A large cluster: clear blue-violet at the nozzles, orange where the gas burns with air, dense from 20 engines. One to three engines: separate lilac jets with cone-shaped blue-white shock diamonds, a white disc in each burning engine's mouth, almost no orange. A ball of orange fire under an engine while it starts or stops, and for some 3 s after the last has stopped the gas left in the engines burns under them (`burn_off_s`) | By eye from a photograph of a landing booster (reference 31) and films of the catches (reference 39) |
| Ship's engine bay and the gas let out of its tanks in the landing burn | Dome, 24 stiffeners, pipes, dark sooty bells; vapour from two vents on the skirt and one on the oxygen tank | By eye from films (reference 39). Picture only |
| Cold gas that each vent lets out (`TankVents.mo`) | Ship and booster landing: 15 kg/s before the burn, 100 kg/s times the throttle in it, 60 kg/s after it, fading in 9 s. On the pad: 30 kg/s until liftoff | By eye from films (reference 39): no flow is published. That vents sit at the ship's base, on its oxygen tank and under the booster's common dome is (9) |
| Look-up camera `Below` of the landing scenes | 74 m from the mount on the ground | Chosen for the picture |
| Sun over the site | From the date: liftoff at JD 2461396.384688 (21:13:57 UTC, 34) plus each scene's mission time, with NOAA's solar position equations in `tools/build_scenes.py` | The far scenes also carry the date, and LunCoSim's ephemeris aims their light. The landing scenes are flat and carry no date, so the builder writes the same direction into them. The values agree with the earlier hand-set ones to about a degree |
| Steel's picture of the land, and the sun's line along the hull | Patches of green and brown below the horizon; a bright line where the hull faces halfway between sun and eye | By eye. The patches are noise, not the real ground |
| Plume in thin air | Pale core, violet body, cyan edge, streaks | By eye from films |
| Catch fittings | Ship: a wedge on each side of the nose, flat below, 1.5 m wide at the hull and 0.55 m at its end, 0.5 m off the hull, 39.5 m above the base. Booster: no pins of its own; a pad under the root of each side fin | After the estimates of reference 33 (ship: 0.44 m off the hull at about 39.5 m; a V3 booster is carried under its two catch fins). The places are those of `CatchArms.mo` |
| Frost on the tanks (`hull_steel.wesl`) | White over the tanks' length (booster -23.5 to 38 m, ship -17 to 9 m along the hull) while a stage holds more than 30 % of its propellant, gone below 2 %; a quarter of it is left in thin air (below 200 Pa); a thin frost at any time | By eye from the same films: the stack is white at liftoff and bare steel at the catches. The share of propellant is the flight model's |
| Air at the pad for the fog (`FogAir.mo`) | 22 °C, 65 % relative humidity at every height, 6.5 K colder for each km; a breeze of 3.6 m/s across the hull | Assumed: a usual December afternoon there (reference 29). The flight model itself flies in the standard atmosphere, without wind |
| Frost's surface; mix with the most fog; widening of the fog past the wall | 110 K; 35 % of fully cooled air; 0.1 m for each metre, 0.25 where the breeze carries it off | Assumed: a little above the boiling points of oxygen (90 K) and methane (112 K); the peak of the mixing curve for air this damp; usual for a jet along a wall and for one in a cross wind |
| Fog in the layer (library's `ColdWallFog`, `mist.wesl`) | Rides at 0.3 of Eckert and Jackson's reference speed; most at the wall and none beyond the share `edge` of the layer, with power 1.3; the layer thickens with power 0.7 of the distance down the wall | Fitted to that layer's profiles of speed and temperature (seventh root). The billows and wisps are noise, sized by eye |
| Light lost in the fog | Kunkel's fit used up to 10 g/m³ | It was measured in natural fogs, up to about 0.5 g/m³ |
| Flame's motion | Eddies at 300 m/s, streaks at 1400 and 2100 m/s, flicker of a tenth | By eye |
| Docking gear on the ship's back: four funnels and two couplings for propellant, at the places where the Starship Refueling twin's depot has its probes | | An assumption: no drawing is published |
| Ship's fairings, cable runs and payload door; booster's cable runs and engine shield | | Sizes by eye |
| Flaps while engines or gas jets steer | 45 degrees; in the flip of the landing the front ones spread and the rear ones fold | Chosen |
| Steel's dark side and sun glint | Mirror picture down to 16 % away from the sun; the sun as a narrow bright line | By eye: the mirror picture is not lit by anything, so the shading is added by hand |
| Heat shield | Black glass with a soft shine (roughness 0.3); single tiles show from five pixels a tile, with four pale ones in a thousand; from far, rows every 1.8 m and faint patches | By eye |
| Flaps' shape | Rounded bodies, 0.48 m thick at the hinge and 0.2 m at the tip; the forward pair follows the nose | By eye |
| Hot-staging ring | Two round rims and 24 pairs of struts 0.13 m wide | By eye |
| Grid fins | 6 m square lattices of 8 by 10 cells, 0.3 m deep | By eye |
| Camera that leaves the ship (`Pull`) | From 90 m to 9000 km in 4.4 s, slow at both ends, starting 15.1 s into the scene, then drifting on by a fortieth each second; 14 mm lens; north is up | Chosen for the film; further out LunCoSim's Earth loses its land |
| Grid fins' turn on screen | 20 degrees at full travel of their drives | Chosen; the force is in `StageAero.mo` and does not use the angle |
| Ground pictures from high up | 40 km and 500 km squares, on a sphere 10 % flatter than the Earth | Reference 12b; flatter so that it stays above LunCoSim's globe |
| Age of the booster's values at the riding ship | 0.53 steps of 1/60 s | Measured: the ship stood that share of a step's way behind its place |
| Ship's size in the view from space | 12000 times | Chosen, so that it can be seen |
| Fuelling arm on the tower, four lamp masts | The arm at 74.5 m, just under a ship that hangs in the arms | Placed by eye (38); not in the map data |
| Ground pictures | Contrast 1.25, colour 1.35, brightness 0.86 of the sources | By eye: the sources are pale |
| Ground within 300 m of the mount | The aerial picture (1 m a pixel) enlarged to 0.15 m a pixel, with grain 0.3 m, 1.1 m, 4.5 m and 17 m across that makes it up to a third lighter or darker | Noise, by eye (`tools/ground_bake.py`): it adds no knowledge of the place, only keeps the ground from being a smear under a camera near it |
| Ground pictures' direction | North at the top row of each picture, with texture coordinates as USD has them (`t = 0` at the bottom row) | USD. LunCoSim builds without the fix of its task 2bbc8405 read `t` from the top and draw the ground mirrored north to south |
| Light from a flame | 0.02 % of the jet power, 200 lm/W | LunCoSim's `PlumePhotometry` defaults |
| Light of the hot air | 0.27 % of the heating, at 100 lm/W; none below 2 km/s, in full above 4 km/s | Defaults of the library's `EntryShockLayer`, by eye; the true light rises faster with speed |

### Far flight

| Quantity | Value | Basis |
|---|---|---|
| Booster propellant | 2915 t | Fitted to the planned times, together with the throttle. Below the 3650 t the tanks hold (9); see the known differences |
| Ship propellant at staging | 1036 t of the 1600 t the tanks hold (9) | Fitted, to arrive in orbit with what the return needs; see the known differences |
| Payload | 40.9 t | 37.5 t for the 22 satellites and stand-ins of Flight 12 (7), scaled to the 24 satellites of Flight 16 (35). An assumption: no mass is published for Flight 16 |
| Engine thrust | Sea-level engine 2452 kN at sea level and 2601 kN in vacuum; vacuum engine 2697 kN | Raptor 3: 250 t and 275 t (9). No vacuum figure is published for the sea-level engine: here its sea-level thrust times 350/330, the two specific impulses (9). 380 s for the vacuum engine is assumed |
| Throttle on the way up | 80 % to 58 s, then 67 to 68 %; ship 65 % | Fitted to the times of 16 |
| Direction of the climb | 107.5° from north | The closed sea area runs through the Yucatán Channel (36); an orbit tilted by 30.5° from this latitude needs 106.5° |
| Staging | Booster: 5 engines at 40 % from 138 s, 13 from 145 s, 33 from 145.7 s. Ship: 3 engines at 138.9 s, 6 at 139.4 s | Order after 9; 2:18, 2:20 and 2:25 from 16; the rest chosen. The ship's propellant counts from 140 s |
| Ship's exhaust on the booster | Half of the ship's thrust, for 1.2 s | Chosen |
| Boostback | 33 engines until 168 s, then 13, at 45 % | Times of 16; the rest fitted |
| Booster's hull | Turns at up to 20 degrees a second on its engines; engines act 25 m below the centre of mass, gas 40 m above it | Chosen, after its size and films |
| Gas jets of the booster | Four vents of 43 kN in pulses, 30 kN on average at the longest; four small ones of 4 kN for roll, 90 s | Four vents at right angles in the ring (9); thrust and the small ones are chosen |
| Booster in the fall | Leans 10 degrees against the air stream at most, to steer; a grid fin at full travel lifts like 10 m² | Lean chosen. Fin: 11 walls of 6 m by 0.3 m, thin plates at Mach 3 |
| Drag of the falling booster | 1.89 times the engines-first value of 8 | Fitted: it flies at an angle with grid fins out |
| Ship drag area in reentry | 870 m² above Mach 3 with the belly square, 440 m² below 0.8 | Fitted to the times of 16 |
| Belly to the air stream | 51° | Chosen: a lift to drag ratio of 0.81, against 0.70 in 16 |
| Deorbit burn | 9.4 s, one engine at 41 % | 10 s (16); one engine (1) |
| Tile | 40 mm of LI-900 (17) on 3.97 mm of steel (18) | Thickness chosen; SpaceX's own tile data are not published |
| Gas jets of the ship | Eight nozzles of 10 kN, 90 s, 16 m ahead of and 17 m behind the middle | Chosen: SpaceX publishes neither their number nor their thrust |
| Turning in space | 1 % of what is left every second: at first about 2 degrees a second | Chosen, for the gas jets |
| Gusts | 1.5 m/s in the landings, 3 m/s in the return | Chosen |
| Ground at Starbase | Waves at 200 m/s, 1900 kg/m³, damping factor 20 | Typical of wet coastal soil; not measured there |
| Noise that reaches the hull | 0.3 of what leaves sideways | Set by hand; see the library's `PublishedLimits` |
| Camera bracket | 11 Hz, 0.4 m, damping 0.08 | Chosen |
| Heating at the hottest tile | That of a 4.5 m sphere, head-on | Chosen; nose tip and flap edges are hotter |

## How well it matches

### Far flight

| | Flight 16, planned (16) | LunCoSim |
|---|---|---|
| Largest air load | 0:58 | 0:57.4, 36 kPa |
| Most engines stop | 2:18 | 2:18 |
| Staging | 2:20 | 2:20 |
| Boostback starts | 2:25 | 2:25 |
| Boostback ends | 3:02 | 3:02 |
| Booster's landing burn starts | 6:04 | 6:05 |
| Booster caught | 6:29 | 6:30 |
| Ship engines stop | 8:08 | 8:08.04 |
| Insertion burn | 25:56 to 26:16 | 25:50 to 26:08.5 |
| Orbit | Tracked: 264 x 275 km, 30.5° (35). 89.59 min in the model of 16 | 264 x 270.5 km, 89.56 min, 30.52° |
| Orbits | 14 | 14.17 from insertion to deorbit burn |
| Height at "entry", 22:10:01 | not given | 81.0 km |
| Slowing through the speed of sound | 22:29:07 | 22:29:36 |
| Landing burn starts | 22:31:51 | 22:31:57 |
| Ship's burn goes from 3 to 2 engines | 22:32:01 | 22:32:05 |
| From 2 engines to 1 | 22:32:08 | 22:32:12 |
| Ship caught | 22:32:09. Reported as flown: 22:32:21, from a catch at 19:46:18 UTC that 35 gives without a source | 22:32:13 |

OpenModelica with a Runge-Kutta method flies the same models to the same place: the
handover to the ship's landing is at 81106 s in both. Its Euler method is wrong
by up to 600 km, because one step then covers up to 0.7 s of flight.

The hottest tile reaches 1105 °C and the steel behind it 164 °C. Without a tile the steel
reaches 1104 °C, far above what it can bear, and the test must report it. NASA reused LI-900
up to 1317 °C (17); the steel is said to stand 820 to 870 °C (19).

With 4 t more or less mass, or 30 m² more or less drag area, the ship still reaches the start of its landing.

The planned times are what SpaceX published on 16 December (16, 35). Times as flown, heights and speeds
have not been published, so the twin is fitted to the plan.

Known differences from the real flight:

- **How full the tanks were is not published.** The twin lifts off with 4419 t at 80 % throttle, so its thrust
  is 1.5 times its weight; the real stack weighs some 5300 t with full tanks (9), which at full thrust is 1.55
  times. Propellant and throttle were fitted together to the planned times, so a fuller, harder-pushed stack that
  flies the same way cannot be told apart here. The booster starts with 2915 t of the 3650 t its tanks hold,
  the ship with 1036 t of 1600 t.
- **One of the booster's three centre engines did not light for its landing.** Here the booster then burns 12, 5 and 2
  engines, the two left doing the work of three (1: the others made up for it). Another report has a further engine
  take its place (35), which would be 12, 5 and 3.
- **The ship turns subsonic half a minute late** and its landing burn starts a few seconds late.
- **The ship's landing burn is 2 s shorter than planned.** The timeline has three engines for 10 s,
  two for 7 s and one for the last second. Here three engines burn for 7.5 s: at 156 t and with
  40 % as the lowest throttle they slow the ship by at least 9 m/s² once it is upright, so they
  cannot burn longer without stopping it too high. The real ship is heavier at its landing or
  throttles deeper than assumed here.
- **The approach.** The reentry comes from the west over Mexico; the landing scene brings the
  ship in from the south over its last 1.7 km.

### Landing

| | Real flights | LunCoSim | OpenModelica |
|---|---|---|---|
| Booster landing burn | 24 s (Flights 5 and 7) | 24.7 s | 24.4 s |
| Ship landing burn | 18 s: 3 engines for 10 s, 2 for 7 s, 1 for 1 s (16) | 15.9 s: 7.5 s, 7.7 s, 0.8 s | 15.9 s |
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

- Attitude control of the ship during the 14 orbits, and propellant settling. The
  far flight's engines give their thrust at
  once; only the flame starts and ends gradually.
- Heat flowing sideways between tiles, gaps, melting, and heating of flaps and nose tip.
- Air drag in orbit, and the pull of the Moon and the Sun.
- Propellant slosh, and bending of arms and tower. The hull bends only for its camera, not for the flight.
- Engine exhaust hitting the ground, the mount or the tower; ground effect. Only the picture
  has the flame spread over the ground.
- Frost that grows, melts or falls off. The frost is there while the tanks hold propellant.
- The mass and the push of what the tanks' vents let out: they are a picture.
- Wind that changes with height: apart from gusts it is steady and starts calm.
- The booms of the climb and of the ship's way in, and sound thrown back by the ground and the tower.
- Contact between hull and tower. The hull touches only the arms and the ground.
- Separate engines: each ring's thrust acts on the centre line, so an engine out
  costs thrust but gives no sideways torque.
- Sensors and navigation errors: guidance knows the exact state.

## Changing the flight

A scene opened on its own, and every test, starts from numbers in
`tools/build_scenes.py`; so does the ship's climb (`CLIMB`) in the whole mission.
After a change in `LaunchFlight.mo` or `ShipFlight.mo`:

1. Run `tools/test.sh launch`. Its log prints where the ship is at the booster's catch; put that into `CLIMB`.
2. Rebuild (`tools/build.sh`), run `tools/test.sh orbit`, and put its end into `COAST`.
3. The same with `coast` and `ENTRY`, then run `return`.
4. If the drag, mass or lift of the ship changed, run `tools/openmodelica/glides.py` for new reference glides.
