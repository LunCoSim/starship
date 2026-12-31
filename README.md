# Starship Flight 16 twin

On 21 and 22 December 2026, Starship Flight 16 became the first flight whose two
stages were both caught by the launch tower. This twin flies the mission on your
own computer, from liftoff at Starbase to both catches. The two landings are
almost a day apart: the booster is back after seven minutes, the ship after
22 hours in orbit.

![Hot staging: Ship 43 flies on, Booster 23 turns back](https://raw.githubusercontent.com/LunCoSim/starship/95c064d08bff909ee1dd68cc02d653ef614350d2/media/staging.jpg)

| Event | Flight 16, as planned | This twin |
|---|---|---|
| Liftoff on 33 engines | T+0:00 | T+0:00 |
| Largest air load | 0:58 | 0:57 |
| The ship lights its engines and leaves the booster | 2:20 | 2:20 |
| The booster's burn back towards the tower ends | 3:02 | 3:02 |
| **Booster 23 is caught**; the ship is still burning | 6:29 | 6:30 |
| The ship's engines stop | 8:08 | 8:08 |
| A burn at the top makes the orbit round | 25:56 to 26:16 | 25:50 to 26:09 |
| 14 times round the Earth | 89.6 min each | 89.6 min each |
| Deorbit burn | 21:35:27 | 21:35:27 |
| Slowing through the speed of sound | 22:29:07 | 22:29:36 |
| **Ship 43 is caught** | 22:32:09 | 22:32:13 |

The Flight 16 times are the plan that SpaceX published five days before the flight.
The times as flown have not been published; the ship is reported caught at 19:46 UTC on
22 December, 22 hours 32 minutes after the liftoff at 21:13:57 UTC. Many of the planned
times were targets while tuning, so they show that the model is consistent, not that it
predicts.

| | |
|---|---|
| ![Booster 23 in the arms of Pad 2](https://raw.githubusercontent.com/LunCoSim/starship/95c064d08bff909ee1dd68cc02d653ef614350d2/media/booster.jpg) | ![Ship 43 in the arms of Pad 2](https://raw.githubusercontent.com/LunCoSim/starship/95c064d08bff909ee1dd68cc02d653ef614350d2/media/ship.jpg) |
| ![Ship 43 in orbit](https://raw.githubusercontent.com/LunCoSim/starship/95c064d08bff909ee1dd68cc02d653ef614350d2/media/orbit.jpg) | ![Ship 43 in reentry](https://raw.githubusercontent.com/LunCoSim/starship/95c064d08bff909ee1dd68cc02d653ef614350d2/media/reentry.jpg) |

Clips: [launch and staging](https://raw.githubusercontent.com/LunCoSim/starship/95c064d08bff909ee1dd68cc02d653ef614350d2/media/launch.mp4), [reentry](https://raw.githubusercontent.com/LunCoSim/starship/95c064d08bff909ee1dd68cc02d653ef614350d2/media/reentry.mp4), [booster catch](https://raw.githubusercontent.com/LunCoSim/starship/95c064d08bff909ee1dd68cc02d653ef614350d2/media/booster_catch.mp4),
[ship catch](https://raw.githubusercontent.com/LunCoSim/starship/95c064d08bff909ee1dd68cc02d653ef614350d2/media/ship_catch.mp4).

## Open it

1. Install the newest nightly build of LunCoSim from the
   [downloads page](https://github.com/LunCoSim/lunco-sim-updates#readme).
   It needs LunCoSim's part library 2.6.0 or later: a nightly build published after 30 December 2026.
2. Download this repository (**Code > Download ZIP**, then unpack it) or run
   `git clone https://github.com/LunCoSim/starship.git`.
3. In LunCoSim choose **File > Open Folder/Twin...** and pick the folder with
   `twin.toml` in it.

The flight starts on the pad and goes on by itself through six parts: launch,
booster catch, climb to orbit, 14 orbits, reentry, ship catch. Quiet stretches
run faster; the 14 orbits take about a minute. The
panel's buttons jump to any part, switch between the two stages while both are
flying, change the camera and set a 10 m/s crosswind for the landings.

Two cameras can be turned with the mouse:

- **Follow** flies along and keeps its directions on the Earth: the horizon stays
  level and north stays north, wherever the ship is.
- **Ride** turns with the vehicle.

At high time-lapse the ground jitters; the cause is
[known](docs/MODEL.md#picture-only). **Real time** makes it much rarer.

The picture of Earth is downloaded the first time you open the twin.

## What is real and what is assumed

Sizes, engine data, drag, burn times and the site come from published sources,
all listed in [docs/REFERENCES.md](docs/REFERENCES.md). SpaceX has not published
the masses, the arm stiffness, the guidance or the heights and speeds of Flight 16.
Those are the study's own values, listed in
[docs/MODEL.md](docs/MODEL.md#assumptions) with what the model leaves out and
where it breaks.

| | Real flights | This twin |
|---|---|---|
| Booster landing burn | 25 s (Flight 16's plan); 24 s on Flights 5 and 7 | 24.7 s |
| Ship landing burn | 18 s (Flight 16's plan); 12 s on Flight 15 | 15.8 s |

The burn times were targets while tuning, so they show consistency, not
prediction.

## Test it

```sh
LUNCOSIM=/path/to/luncosim tools/test.sh
```

flies thirteen cases and judges them against 23 requirements in
[requirements/starship.sysml](requirements/starship.sysml): the launch, the climb
to orbit, the 14 orbits, the return, the turn on gas jets, both catches, the booster with all engines, both in crosswind and a
light ship. Two cases must be reported as failures: a ship whose engines do not
light, and a missing heat shield tile.

`tools/openmodelica/run.sh Booster` (or `Ship`, `Launch`, `Orbit`, `Coast`, `Return`) flies the same models in
OpenModelica as an independent check. Set `LUNCO` to the folder `assets/models/LunCo` of a LunCoSim checkout first.

## Licence

Apache-2.0. Map data © OpenStreetMap contributors (ODbL), aerial imagery from
USGS/USDA and Earth picture from NASA (public domain); see [NOTICE](NOTICE). An independent study, not
affiliated with SpaceX.
