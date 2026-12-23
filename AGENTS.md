# Agent guide for the Starship Catch twin

A LunCoSim twin of Starship Flight 16, from liftoff to both catches. Read `README.md`
and `docs/MODEL.md` before a change. The simulator is a separate repository,
<https://github.com/LunCoSim/lunco-sim>.

| Part | Owner |
|---|---|
| Physics, guidance, engine sequence | `sim/models/*.mo` |
| Shapes, wiring, start state, parameters | `tools/build_scenes.py`, which writes every `.usda` |
| Landing scenes on screen: arms, gimbal, flaps, camera, panel | `sim/scripts/display.rhai`, `ui/` |
| Far flight on screen: both stages, cameras, going on to the next part | `sim/scripts/mission.rhai` |
| Requirements and limits | `requirements/starship.sysml`; tests read them from there |
| Tests | `sim/scripts/tests/`, scenes in `sim/scenes/tests/`, helpers in `tools/catch_checks.rhai` and `tools/mission_checks.rhai` |
| Sources and assumptions | `docs/REFERENCES.md`, `docs/MODEL.md` |

- Do not edit `.usda` files as text. Change `tools/build_scenes.py` and run
  `LUNCOSIM=/path/to/luncosim tools/build.sh`; it saves through LunCoSim's
  document API.
- Run `tools/test.sh` before every commit (about a minute; `JOBS=6` is faster).
- After a change in `sim/models`, also run `tools/openmodelica/run.sh` with
  `Booster`, `Ship`, `Launch`, `Orbit` and `Return`.
- After a change to the launch, compare its end with `CLIMB` in
  `tools/build_scenes.py`: the orbit part starts from those values.
- Give every new number a source or list it as an assumption.
- If LunCoSim lacks something, file it there instead of working around it here.
