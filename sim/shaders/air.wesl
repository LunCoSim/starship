import bevy_pbr::render::mesh_view_bindings::lights;

//! Sunlight scattered once by the Earth's air, for sky.wesl and haze.wesl. Metres, the centre of the
//! Earth at the origin. The sun is the scene's brightest directional light.
//! Rayleigh and Mie coefficients at sea level and scale heights: Nishita et al. 1993 and later
//! single-scattering models. Slant path of sunlight: Kasten and Young 1989.
const RADIUS = 6373900.0;
const TOP = 80000.0;
const MOLECULES = vec3<f32>(5.8e-6, 13.5e-6, 33.1e-6);
const HAZE = 4.0e-6;

/// Moves the first sample of each pixel, so few samples do not show as bands.
fn jitter(p: vec2<f32>) -> f32 { return fract(52.9829189*fract(dot(p, vec2(0.06711056, 0.00583715)))); }


/// Air overhead towards the sun, in units of the air straight up (Kasten and Young 1989).
fn slant(up: f32) -> f32 {
    let deg = degrees(acos(clamp(up, -0.03, 1.0)));
    return 1.0/(max(up, 0.0) + 0.50572*pow(max(96.07995 - deg, 0.5), -1.6364));
}
fn sunward() -> vec3<f32> {
    // A light without power still says where the sun is (`best` starts below zero): the fallback, straight up, is for a scene with no sun at all.
    var best = -1.0; var found = vec3<f32>(0.0, 1.0, 0.0);
    for (var i = 0u; i < lights.n_directional_lights; i += 1u) {
        let c = lights.directional_lights[i].color.rgb; let power = c.r + c.g + c.b;
        if power > best { best = power; found = lights.directional_lights[i].direction_to_light; }
    }
    return normalize(found);
}
struct Air { light: vec3<f32>, through: vec3<f32> }
/// Light scattered into a ray up to `solid`, and the share of light that comes through from behind.
/// `turn` turns from rendering axes to local ones; `shift` moves the samples, 0 to 1.
fn scatter(eye: vec3<f32>, ray: vec3<f32>, solid: f32, turn: mat4x4<f32>, shift: f32, steps: f32) -> Air {
    let r = length(eye); let b = dot(eye, ray); let miss2 = max(r*r - b*b, 0.0);
    let reach = RADIUS + TOP; let far2 = reach*reach - miss2;
    var light = vec3<f32>(0.0); var through = vec3<f32>(1.0);
    if far2 > 0.0 && -b + sqrt(far2) > 0.0 {
        let from_m = max(0.0, -b - sqrt(far2)); var to_m = min(solid, -b + sqrt(far2));
        // The ground, also where no terrain has loaded.
        let ground2 = RADIUS*RADIUS - miss2;
        if ground2 > 0.0 && b < 0.0 && r > RADIUS { to_m = min(to_m, max(-b - sqrt(ground2), from_m + 1.0)); }
        let sun = normalize((turn*vec4<f32>(sunward(), 0.0)).xyz);
        let c = dot(ray, sun); let g = 0.76;
        let phase_m = 0.0596831*(1.0 + c*c);
        let phase_h = 0.1193662*(1.0 - g*g)*(1.0 + c*c)/((2.0 + g*g)*pow(1.0 + g*g - 2.0*g*c, 1.5));
        // Samples crowd where the air is densest: the lowest point of the ray.
        let low = clamp(-b, from_m, to_m); let n = steps;
        let before = low - from_m; let after = to_m - low; let share = before/max(before + after, 1.0);
        var last = from_m;
        for (var i = 0.0; i < n; i += 1.0) {
            let k = (i + 1.0)/n;
            var next = to_m;
            if k <= share && share > 0.0 { let w = 1.0 - k/share; next = low - before*w*w; }
            else if share < 1.0 { let w = (k - share)/(1.0 - share); next = low + after*w*w; }
            let ds = max(next - last, 0.0); let p = eye + ray*(last + ds*shift); last = next;
            let h = max(length(p) - RADIUS, 0.0); let up = dot(p, sun)/length(p);
            let air = exp(-h/8000.0); let haze = exp(-h/1200.0);
            // Below the horizon of this point the Earth is in the way; higher air stays lit longer.
            let dip = -sqrt(2.0*h/RADIUS); let day = smoothstep(dip - 0.03, dip + 0.03, up);
            let sunlit = exp(-(MOLECULES*air*8000.0 + HAZE*haze*1200.0)*slant(up - dip*0.5))*day;
            let loss = MOLECULES*air + vec3<f32>(HAZE*haze); let kept = exp(-loss*ds);
            light += through*sunlit*(MOLECULES*air*phase_m + vec3<f32>(HAZE*haze*phase_h))/max(loss, vec3<f32>(1.0e-12))*(1.0 - kept);
            through *= kept;
        }
    }
    return Air(light, through);
}
