# Starship Flight 16 twin

On 21 and 22 December 2026, Starship Flight 16 became the first flight whose two
stages were both caught by the launch tower. This twin flies the mission on your
own computer, from liftoff at Starbase to both catches. The two landings are
almost a day apart: the booster is back after seven minutes, the ship after
22 hours in orbit.

![Hot staging: Ship 43 flies on, Booster 23 turns back](media/staging.jpg)

| Mission time | What happens | Flight 15, for comparison |
|---|---|---|
| T+0:00 | Liftoff on 33 engines | |
| T+1:12 | Largest air load | 0:58 |
| T+2:21 | The ship lights its engines and leaves the booster | 2:21 |
| T+2:26 to 2:58 | The booster burns back towards the tower | 2:26 to 3:02 |
| T+6:49 | **Booster 23 is caught.** The ship is 137 km up, 840 km away and still burning | 6:35 |
| T+8:10 | The ship's engines stop | 8:09 |
| T+26 min | A short burn at the top makes the orbit round: 277 x 272 km | 26 min, 278 x 276 km |
| T+21 h 36 min | Deorbit burn | 21 h 36 min |
| T+22 h 04 min | Reentry begins at 120 km | 22 h 11 min |
| T+22 h 25 min | **Ship 43 is caught** | 22 h 32 min |

Flight 15 is the comparison because its times are published in detail. Many of
them were targets while tuning, so they show consistency, not prediction.

| | |
|---|---|
| ![Booster 23 in the arms of Pad 2](media/booster.jpg) | ![Ship 43 in the arms of Pad 2](media/ship.jpg) |
| ![The ship over the Gulf, seen from space](media/globe.jpg) | ![Ship 43 in reentry](media/reentry.jpg) |

Clips: [launch and staging](media/launch.mp4), [booster catch](media/booster_catch.mp4),
[ship catch](media/ship_catch.mp4).

## Open it

1. Install the newest nightly build of LunCoSim from the
   [downloads page](https://github.com/LunCoSim/lunco-sim-updates#readme).
   The twin was tested with 0.6.0-nightly.184.1.
2. Download this repository (**Code > Download ZIP**, then unpack it) or run
   `git clone https://github.com/LunCoSim/starship.git`.
3. In LunCoSim choose **File > Open Folder/Twin...** and pick the folder with
   `twin.toml` in it.

The flight starts on the pad and goes on by itself through five parts: launch,
booster catch, orbit, reentry, ship catch. Quiet stretches run faster, and the
22 hours in orbit are skipped; the whole mission takes about ten minutes. The
panel's buttons jump to any part, switch between the two stages while both are
flying, change the camera and set a 10 m/s crosswind for the landings.

The picture of Earth is downloaded the first time you open the twin.

## What is real and what is assumed

Sizes, engine data, drag, burn times and the site come from published sources,
all listed in [docs/REFERENCES.md](docs/REFERENCES.md). SpaceX has not published
the masses, the arm stiffness, the guidance or Flight 16's trajectory.
Those are the study's own values, listed in
[docs/MODEL.md](docs/MODEL.md#assumptions) with what the model leaves out and
where it breaks.

| | Real flights | This twin |
|---|---|---|
| Booster landing burn | 24 s (Flights 5 and 7) | 24.7 s |
| Ship landing burn | 12 s (Flight 15) | 12.4 s |

The burn times were targets while tuning, so they show consistency, not
prediction.

## Test it

```sh
LUNCOSIM=/path/to/luncosim tools/test.sh
```

flies ten cases and judges them against 17 requirements in
[requirements/starship.sysml](requirements/starship.sysml): the launch, the climb
to orbit, the return, both catches, the booster with all engines, both in crosswind, a light ship, and a ship whose engines do not
light, which must be reported as a miss.

`tools/openmodelica/run.sh Booster` (or `Ship`, `Launch`, `Orbit`, `Return`) flies the same models in
OpenModelica as an independent check.

## Licence

Apache-2.0. Map data © OpenStreetMap contributors (ODbL), aerial imagery from
USGS/USDA and Earth picture from NASA (public domain); see [NOTICE](NOTICE). An independent study, not
affiliated with SpaceX.
