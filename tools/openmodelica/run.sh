#!/bin/sh
# Fly one vehicle in OpenModelica: run.sh Booster|Ship [stop time] [-override=name=value,...]
# Needs OpenModelica (omc). Results: $OUT (default: a temporary folder)/<model>_res.csv
set -e
here=$(cd "$(dirname "$0")" && pwd); model=${1:-Booster}; stop=${2:-45}; override=${3:-}
out=${OUT:-$(mktemp -d)}; mkdir -p "$out"; cd "$out"
if [ ! -x "./$model" ]; then
cat > build_$model.mos <<M
loadFile("$here/../../sim/models/LandingEngines.mo"); loadFile("$here/../../sim/models/StageAero.mo");
loadFile("$here/../../sim/models/CatchArms.mo"); loadFile("$here/../../sim/models/CatchGuidance.mo");
loadFile("$here/Flight.mo"); getErrorString();
buildModel($model, stopTime=$stop, numberOfIntervals=1800, method="euler", outputFormat="csv"); getErrorString();
M
omc build_$model.mos
fi
./$model -s=euler -override=stopTime=$stop,stepSize=0.0166666666667${override:+,$override}
echo "$out/${model}_res.csv"
