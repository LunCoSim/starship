# Starship Catch twin

On 21 and 22 December 2026, Starship Flight 16 became the first flight whose two
stages were both caught by the launch tower. This twin lets you fly those last
kilometres on your own computer: Booster 23 with one centre engine out, and
Ship 43 with its flip, into the arms of Pad 2 at Starbase.

![Booster 23 in the arms of Pad 2, with the flight panel](media/booster.jpg)

![Ship 43 in the arms of Pad 2](media/ship.jpg)

Clips: [booster](media/booster_catch.mp4), [ship](media/ship_catch.mp4).

## Open it

1. Install the newest nightly build of LunCoSim from the
   [downloads page](https://github.com/LunCoSim/lunco-sim-updates#readme).
   The twin was tested with 0.6.0-nightly.184.1.
2. Download this repository (**Code > Download ZIP**, then unpack it) or run
   `git clone https://github.com/LunCoSim/starship.git`.
3. In LunCoSim choose **File > Open Folder/Twin...** and pick the folder with
   `twin.toml` in it.

The booster scene starts at 4 km. The panel on the right shows height, speed,
engines, propellant and the load on the rails. Its buttons switch between
booster and ship, restart the flight, set a 10 m/s crosswind and change the
camera. The **Time** menu runs it up to 64 times faster.

## What is real and what is assumed

Sizes, engine data, drag, burn times and the site come from published sources,
all listed in [docs/REFERENCES.md](docs/REFERENCES.md). SpaceX has not published
the landing masses, the arm stiffness, the guidance or Flight 16's trajectory.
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

flies seven cases and judges them against ten requirements in
[requirements/starship.sysml](requirements/starship.sysml): both catches, the
booster with all engines, both in crosswind, a light ship, and a ship whose engines do not
light, which must be reported as a miss.

`tools/openmodelica/run.sh Booster` (or `Ship`) flies the same models in
OpenModelica as an independent check.

## Licence

Apache-2.0. Map data © OpenStreetMap contributors (ODbL), aerial imagery from
USGS/USDA (public domain); see [NOTICE](NOTICE). An independent study, not
affiliated with SpaceX.
