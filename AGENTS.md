# Agent guide for the Starship Catch twin

A LunCoSim twin of Starship Flight 16, from liftoff to both catches. Read `README.md`
and `docs/MODEL.md` before a change. The simulator is a separate repository,
<https://github.com/LunCoSim/lunco-sim>.

| Part | Owner |
|---|---|
| Physics, guidance, engine sequence; the air that the library's effects need (picture only) | `sim/models/*.mo` |
| Shapes, wiring, start state, parameters | `tools/build_scenes.py`, which writes every `.usda`; the ground picture near the pad is made by `tools/ground_bake.py` |
| Landing scenes on screen: arms, gimbal, flaps, camera, panel | `sim/scripts/display.rhai`, `ui/` |
| Far flight on screen: both stages, cameras, going on to the next part | `sim/scripts/mission.rhai` |
| Who steers the ship when: engines, gas jets or flaps | `sim/scripts/sequence.rhai` (behaviour tree) |
| Autopilot, gas jets, sound and shaking, shape of the flames, sum of the loads | LunCoSim's library: `AttitudePilot`, `cold_gas_jet.usda`, `LunCo.Acoustics`, `ClusterPlume`, `WrenchSum`; wiring in `tools/build_scenes.py` |
| Flames, frosted steel and tiles (picture only) | `sim/shaders/*.wesl` |
| Dust and steam, vented gas, fog off the tanks, reentry glow and the heat shield's tile | LunCoSim's library: `components/environment` and `LunCo.Effects`; change them there |
| Requirements and limits | `requirements/starship.sysml`; tests read them from there |
| Tests | `sim/scripts/tests/`, scenes in `sim/scenes/tests/`, helpers in `tools/catch_checks.rhai` and `tools/mission_checks.rhai` |
| Sources and assumptions | `docs/REFERENCES.md`, `docs/MODEL.md` |

- Do not edit `.usda` files as text. Change `tools/build_scenes.py` and run
  `LUNCOSIM=/path/to/luncosim tools/build.sh`; it saves through LunCoSim's
  document API.
- Run `tools/test.sh` before every commit (about a minute; `JOBS=6` is faster).
- After a change in `sim/models`, also run `LUNCO=/path/to/lunco-sim/assets/models/LunCo tools/openmodelica/run.sh` with
  `Booster`, `Ship`, `Launch`, `Orbit`, `Coast` and `Return`.
- After a change to a far flight, follow "Changing the flight" in `docs/MODEL.md`:
  scenes opened on their own start from the numbers where the part before ended.
- A shader with an error is not reported: its object is just missing. Reserved words
  such as `patch` and `pass` are the usual cause. Look at a picture after every change.
- Give every new number a source or list it as an assumption.
- No films, takes, pictures or sound in this repository; ground pictures are named in `Assets.toml`. Films are made in
  [LunCoSim/lunco-video](https://github.com/LunCoSim/lunco-video); a picture in the docs is a link.
- If LunCoSim lacks something, file it there instead of working around it here.
