#!/usr/bin/env python3
"""Fly two reference glides at fixed bank and print the tables `far_flat` and `far_steep` of sim/models/ShipFlight.mo.

    tools/openmodelica/glides.py

Run it after a change of the ship's mass, drag area or tilt in the reentry, and
put its lines into the model. Needs OpenModelica (omc).
"""
import csv, math, os, subprocess, tempfile
from pathlib import Path

HERE = Path(__file__).resolve().parent
SPEEDS = [1700, 2200, 2800, 3500, 4300, 5000, 5600, 6200, 6600, 7000, 7300]     # m/s
LEFT = 110000           # distance left at the lowest speed, where direct steering takes over (m)
R = 6373900

def glide(name, bank, aim_m, out):
    """Distance still to fly at each speed, with the tower moved to `aim_m` east so that it is not reached."""
    text = subprocess.run([HERE / "run.sh", "Return", "270", f"ship.bank_fixed_deg={bank},ship.handover_east_m={aim_m}"], env=os.environ | {"OUT": out}, capture_output=True, text=True, check=True).stdout
    tower = (math.sin(aim_m / R), math.cos(aim_m / R), -90 / R); path = []
    for l in csv.DictReader(open(text.strip().split("\n")[-1])):
        if float(l["ship.phase_out"]) < 5.5 or float(l["ship.height_m"]) > 119e3: continue
        u = [float(l["ship.place_x_m"]), float(l["ship.place_y_m"]) + R, float(l["ship.place_z_m"])]; n = math.sqrt(sum(c*c for c in u))
        path.append((float(l["ship.speed_mps"]), R * math.acos(min(1, sum(a*b for a, b in zip(u, tower)) / n))))
    path = path[max(range(len(path)), key=lambda i: path[i][0]):]
    def at(v):
        i = next(i for i, p in enumerate(path) if p[0] <= v); (v1, d1), (v2, d2) = path[max(i-1, 0)], path[i]
        return d2 if v1 == v2 else d2 + (d1 - d2) * (v - v2) / (v1 - v2)
    end = at(SPEEDS[0]); d = [at(v) - end + LEFT for v in SPEEDS]
    print(f"  {name} = {LEFT}" + "".join(f"\n    + {(d[i+1]-d[i])/(b-a):.2f}*max(0, min({b-a}, vs - {a}))" for i, (a, b) in enumerate(zip(SPEEDS, SPEEDS[1:]))) + ";")

with tempfile.TemporaryDirectory() as out:
    glide("far_flat", 15, 2.5e6, out)
    glide("far_steep", 45, -1.0e6, out)
