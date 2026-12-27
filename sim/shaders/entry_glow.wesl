//!@capability lunco.medium.v1
import bevy_pbr::render::mesh_view_bindings::globals;
import lunco::shaders::medium::MediumSample;
import lunco::shaders::volume::{VolumeLight, VolumeRay, no_light};
import lunco::shaders::volume_resolution::volume_march_start;

//! Hot air round Starship in reentry, drawn by marching each pixel's ray through a box: a Cube of size 1 that is
//! scaled to `SIZE` and stands with its centre at `MIDDLE`. All else counts in the ship's frame, in metres: +Y to
//! the nose, tiles on -Z.
//!
//! Three parts: a thin bright layer in front of the tiled side, a wake of hot gas that streams off
//! the edges, and the glow of the tiles themselves where a ray ends on them.
//!
//! The flight sets the brightness, through connections in the scene. The hot air shines in
//! proportion to the heating that ShipFlight.mo works out (Sutton and Graves), full at
//! `peak_heating_w_m2`. The tiles shine as a black body at the temperature that HeatShield.mo gives
//! their outer face: Wien's law at 610, 550 and 465 nm, with the colour it has at `peak_tile_k`.
//! That the air's light goes with the heating, its colours and the luminance at the peak are set by eye:
//! `luminance_cd_m2` is that of a value of 1 below.
//!
//! The path tracer takes the layer and the wake from `medium_at`: gas that emits and stops no light. The glow of the
//! tiles is not in it, because it belongs to a surface. No model gives a clock that runs with the picture (the
//! flight's own is up to 40 times faster): the gas streams with the scene's time in the rasterizer and stands still
//! in the path tracer.

//!@default heating_w_m2       181400.0
//!@default peak_heating_w_m2  181400.0
//!@default tile_k             1376.0
//!@default peak_tile_k        1376.0
//!@default attack_deg  51.0
//!@ui      luminance_cd_m2 0 200000 "Luminance of a value of 1"
//!@default luminance_cd_m2 36300.0
//!@default steps       30.0
struct Material {
    heating_w_m2: f32,
    peak_heating_w_m2: f32,
    tile_k: f32,
    peak_tile_k: f32,
    attack_deg: f32,
    luminance_cd_m2: f32,
    steps: f32,
}
@group(constants::MATERIAL_BIND_GROUP) @binding(0) var<uniform> mat: Material;
const MIDDLE = vec3<f32>(0.0, -16.0, 33.0);
const SIZE = vec3<f32>(32.0, 108.0, 90.0);
// The layer ends inside the box, or the box would show as straight edges.
const REACH = 6.8;
const WAKE_STEPS = 28.0;

/// The heating as a share of its peak.
fn heat(m: Material) -> f32 { return clamp(m.heating_w_m2/max(m.peak_heating_w_m2, 1.0), 0.0, 1.2); }
/// A black body at the tiles' temperature against one at the peak, in red, green and blue.
/// 23587, 26160 and 30942 K are hc/(k*wavelength); the colour is that of a black body at 1376 K.
fn tile_light() -> vec3<f32> {
    let t = max(mat.tile_k, 200.0);
    return vec3<f32>(1.0, 0.259, 0.0186)*exp(-vec3<f32>(23587.0, 26160.0, 30942.0)*(1.0/t - 1.0/max(mat.peak_tile_k, 200.0)));
}

fn hash(p: vec3<f32>) -> f32 {
    var q = fract(p*0.1031); q += dot(q, q.zyx + 31.32);
    return fract((q.x + q.y)*q.z);
}
/// Smooth noise from 0 to 1.
fn noise(p: vec3<f32>) -> f32 {
    let i = floor(p); let f = fract(p); let u = f*f*(3.0 - 2.0*f);
    return mix(mix(mix(hash(i), hash(i + vec3(1.0,0.0,0.0)), u.x), mix(hash(i + vec3(0.0,1.0,0.0)), hash(i + vec3(1.0,1.0,0.0)), u.x), u.y),
               mix(mix(hash(i + vec3(0.0,0.0,1.0)), hash(i + vec3(1.0,0.0,1.0)), u.x), mix(hash(i + vec3(0.0,1.0,1.0)), hash(i + vec3(1.0,1.0,1.0)), u.x), u.y), u.z);
}
/// Moves the first sample of each pixel, so few samples do not show as bands.
fn jitter(p: vec2<f32>) -> f32 { return fract(52.9829189*fract(dot(p, vec2(0.06711056, 0.00583715)))); }

/// Radius of the hull at a height above the centre of mass.
fn hull(y: f32) -> f32 {
    let k = clamp((y - 17.5)/13.6, 0.0, 1.0);
    return 4.5*sqrt(max(0.0004, 1.0 - pow(k, 2.2)));
}
fn slab(p: vec3<f32>, middle: vec3<f32>, half: vec3<f32>) -> f32 {
    let q = abs(p - middle) - half;
    return length(max(q, vec3<f32>(0.0))) + min(max(q.x, max(q.y, q.z)), 0.0);
}
/// Which way the hull faces here.
fn outward(p: vec3<f32>) -> vec3<f32> { return normalize(vec3<f32>(p.x, clamp(p.y - 12.0, 0.0, 30.0)*0.12, p.z)); }
/// Distance to the ship, near enough for a glow.
fn ship(p: vec3<f32>) -> f32 {
    let y = clamp(p.y, -21.0, 31.1);
    let body = length(vec2<f32>(max(0.0, length(p.xz) - hull(y)), p.y - y));
    let m = vec3<f32>(abs(p.x), p.y, p.z);
    return min(body, min(slab(m, vec3<f32>(6.3, -14.0, 0.0), vec3<f32>(1.9, 5.2, 0.25)), slab(m, vec3<f32>(4.6, 24.6, 0.9), vec3<f32>(1.3, 2.6, 0.25))));
}
/// Which way the air streams past the ship.
fn stream(m: Material) -> vec3<f32> { let tilt = radians(m.attack_deg); return vec3<f32>(0.0, -cos(tilt), sin(tilt)); }
/// Light for each metre in the layer round the hull, `t` seconds into the scene.
fn layer(p: vec3<f32>, d: f32, wind: vec3<f32>, t: f32) -> vec3<f32> {
    // How much of the wind this side faces.
    let facing = smoothstep(-0.25, 0.75, -dot(outward(p), wind));
    if d > REACH || facing < 0.01 { return vec3<f32>(0.0); }
    let thick = 0.7 + 0.5*noise(vec3<f32>(p.x*0.5, p.y*0.5, p.z*0.5 - t*9.0));
    return (vec3<f32>(1.0, 0.62, 0.36)*exp(-d/(0.4*thick))*0.75 + vec3<f32>(1.0, 0.27, 0.13)*exp(-d/(1.3*thick))*0.30
        + vec3<f32>(0.85, 0.15, 0.26)*exp(-d/(3.0*thick))*0.055)*facing*(1.0 - smoothstep(0.4*REACH, REACH, d));
}
/// A point, or a direction, as (x, height where its air left the hull, metres down the wind since).
fn downwind(p: vec3<f32>, wind: vec3<f32>) -> vec3<f32> { return vec3<f32>(p.x, p.y - wind.y*p.z/wind.z, p.z/wind.z); }
/// Light for each metre in the wake at a place that `downwind` gives. Detail finer than `step` fades out: sampled too
/// thinly it shows as ripples.
fn wake(q: vec3<f32>, step: f32, share: f32, t: f32) -> vec3<f32> {
    let y = q.y; let s = q.z; let side = abs(q.x);
    let edge = hull(clamp(y, -21.0, 31.1)) + 3.0*smoothstep(-21.0, -18.0, y)*(1.0 - smoothstep(-10.0, -7.0, y)) + 0.05*s;
    let w = 0.8 + 0.055*s;
    if side > edge + 2.2*w { return vec3<f32>(0.0); }
    let fine = mix(0.5, noise(vec3<f32>(q.x*1.1, y*1.3, s*0.16 - t*9.0)), 1.0 - smoothstep(0.35, 1.0, step));
    let coarse = mix(0.5, noise(vec3<f32>(q.x*0.45, y*0.6, s*0.07 - t*5.0)), 1.0 - smoothstep(0.9, 2.5, step));
    let streak = coarse*0.65 + fine*0.35;
    let sheet = exp(-pow((side - edge)/w, 2.0)); let fill = 1.0 - smoothstep(0.2, 1.1, side/edge);
    let ends = smoothstep(-26.0, -20.0, y)*(1.0 - smoothstep(29.0, 34.0, y));
    let run = exp(-s/(6.0 + 13.0*share))*(1.0 - smoothstep(45.0, 70.0, s))*smoothstep(1.0, 7.0, s)*ends*smoothstep(0.2, 0.85, streak);
    return (mix(vec3<f32>(1.0, 0.36, 0.17), vec3<f32>(0.72, 0.2, 0.46), clamp(s/45.0, 0.0, 1.0))*sheet*0.26 + vec3<f32>(0.8, 0.26, 0.36)*fill*0.03)*run;
}

fn medium_at(position: vec3<f32>, m: Material) -> MediumSample {
    let p = position*SIZE + MIDDLE; let wind = stream(m); let share = heat(m);
    var light = vec3<f32>(0.0);
    if share > 0.002 { light = (layer(p, ship(p), wind, 0.0) + wake(downwind(p, wind), 0.0, share, 0.0))*share*m.luminance_cd_m2; }
    return MediumSample(0.0, 0.0, vec3<f32>(0.0), light);
}

fn medium_majorant(m: Material) -> f32 { return 0.0; }

fn light_along(ray: VolumeRay) -> VolumeLight {
    // The scale of the box taken out, a unit of length is a metre.
    let eye = ray.start*SIZE + MIDDLE; let toward = ray.direction*SIZE; let solid = ray.solid_m;
    let safe = select(vec3<f32>(-1.0), vec3<f32>(1.0), toward >= vec3<f32>(0.0))*max(abs(toward), vec3<f32>(1.0e-6));
    let a = (MIDDLE - 0.5*SIZE - eye)/safe; let b = (MIDDLE + 0.5*SIZE - eye)/safe; let near = min(a, b); let far = max(a, b);
    let from_m = max(0.0, max(near.x, max(near.y, near.z))); let to_m = min(solid, min(far.x, min(far.y, far.z)));
    let share = heat(mat); let hot = tile_light();
    // Nothing to see: the air gives no light and the tiles are below a dull red.
    if to_m <= from_m || (share <= 0.002 && hot.x < 0.002) { return no_light(); }
    let wind = stream(mat); let t = globals.time;
    let start = volume_march_start(ray.pixel, jitter(ray.pixel), t); var light = vec3<f32>(0.0);
    // The layer: long steps far from the ship, short ones close to it.
    let n = clamp(mat.steps, 12.0, 96.0); let even = (to_m - from_m)/n;
    var at = from_m + start*min(even, 1.0);
    for (var i = 0.0; i < n; i += 1.0) {
        if at >= to_m { break; }
        let p = eye + toward*at; let d = ship(p); let step = min(max(d - REACH, clamp(d*0.4, 0.3, 2.0)), to_m - at);
        light += layer(p, d, wind, t)*step; at += step;
    }
    // The wake: even steps through the slanted box that holds it. The steps must not follow the hull's
    // distance, or its contours show in the gas.
    let e = downwind(eye, wind); let r = downwind(toward, wind);
    let slant = select(vec3<f32>(-1.0), vec3<f32>(1.0), r >= vec3<f32>(0.0))*max(abs(r), vec3<f32>(1.0e-6));
    let c = (vec3<f32>(-16.0, -26.0, 1.0) - e)/slant; let d = (vec3<f32>(16.0, 34.0, 70.0) - e)/slant; let first = min(c, d); let last = max(c, d);
    let in_m = max(from_m, max(first.x, max(first.y, first.z))); let out_m = min(to_m, min(last.x, min(last.y, last.z)));
    if out_m > in_m {
        let count = clamp(ceil((out_m - in_m)/0.8), 4.0, WAKE_STEPS); let step = (out_m - in_m)/count;
        for (var i = 0.0; i < count; i += 1.0) { light += wake(e + r*(in_m + (i + start)*step), step, share, t)*step; }
    }
    light *= share;
    if solid <= to_m {
        let p = eye + toward*solid;
        if ship(p) < 0.4 { light += hot*smoothstep(0.0, 0.9, -dot(outward(p), wind))*(0.25 + 0.3*noise(p*0.35)); }
    }
    return VolumeLight(light*mat.luminance_cd_m2, 0.0, from_m);
}
