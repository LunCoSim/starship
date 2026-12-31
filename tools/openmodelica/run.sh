#!/bin/sh
# Fly one part in OpenModelica: run.sh Booster|Ship|Launch|Orbit|Coast|Return [stop time] [-override=name=value,...]
# Needs OpenModelica (omc), and LunCoSim's Modelica library: LUNCO=/path/to/lunco-sim/assets/models/LunCo. Results: $OUT (default: a temporary folder)/<model>_res.csv
set -e
here=$(cd "$(dirname "$0")" && pwd); model=${1:-Booster}; case $model in Booster|Ship) end=45; method=euler;; Coast) end=80; method=rungekutta;; *) end=270; method=rungekutta;; esac   # one step covers up to 0.7 s of far flight: Euler drifts
stop=${2:-$end}; override=${3:-}
[ -f "${LUNCO:?set LUNCO to assets/models/LunCo of a LunCoSim checkout}/package.mo" ] || { echo "no package.mo in $LUNCO"; exit 1; }
out=${OUT:-$(mktemp -d)}; mkdir -p "$out"; cd "$out"
if [ ! -x "./$model" ]; then
cat > build_$model.mos <<M
loadFile("$here/../../sim/models/LandingEngines.mo"); loadFile("$here/../../sim/models/StageAero.mo");
loadFile("$here/../../sim/models/CatchArms.mo"); loadFile("$here/../../sim/models/CatchGuidance.mo");
loadFile("$here/Flight.mo");
loadFile("$here/../../sim/models/LaunchFlight.mo"); loadFile("$here/../../sim/models/ShipFlight.mo"); loadFile("$here/../../sim/models/OrbitCoast.mo");
loadFile("$LUNCO/package.mo");
loadFile("$here/../../sim/models/BoosterPilot.mo"); loadFile("$here/../../sim/models/FogAir.mo"); loadFile("$here/../../sim/models/ReentryAir.mo"); loadFile("$here/../../sim/models/EnginePlume.mo"); loadFile("$here/Mission.mo"); getErrorString();
buildModel($model, stopTime=$stop, numberOfIntervals=$((stop * 40)), method="euler", outputFormat="csv"); getErrorString();
M
omc build_$model.mos
fi
./$model -s=$method -override=stopTime=$stop,stepSize=0.0166666666667${override:+,$override}
echo "$out/${model}_res.csv"
