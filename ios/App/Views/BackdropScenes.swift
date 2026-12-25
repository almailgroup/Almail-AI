/// What each background looks like, for the graphics chip.
/// Built on the device, so building the app doesn't need Apple's separate Metal tools.
enum BackdropScenes {
    /// Everything needed to draw one background. Nil for the plain one.
    static func source(for backdrop: Backdrop) -> String? {
        let scene: String? = switch backdrop {
        case .aurora: aurora
        case .christmas: christmas
        case .stars: stars
        case .ocean: ocean
        case .desert: desert
        case .fireflies: fireflies
        case .rose: rose
        case .plain: nil
        }
        return scene.map { [start, tools, $0, finish.replacing("SCENE", with: backdrop.rawValue)].joined(separator: "\n\n") }
    }

    private static let start = """
        #include <metal_stdlib>
        using namespace metal;

        struct Inputs { float2 size; float time; float strength; float light; float scale; };

        vertex float4 corner(uint id [[vertex_id]]) {
            return float4(id == 1 ? 3.0 : -1.0, id == 2 ? 3.0 : -1.0, 0.0, 1.0);
        }
        """

    private static let finish = """
        fragment float4 paint(float4 position [[position]], constant Inputs &in [[buffer(0)]]) {
            // In points, counted from the bottom.
            float2 place = float2(position.x * in.scale, in.size.y - position.y * in.scale);
            float3 color = mix(float3(in.light), SCENE(place, in.size, in.time, in.light), in.strength);
            // A trace of grain, too fine to see, keeps slow gradients from banding.
            float grain = (hash(position.xy + fract(in.time)) - 0.5) / 200.0;
            return float4(color + grain, 1.0);
        }
        """

    private static let tools = """
        static float hash(float2 p) {
            p = fract(p * float2(123.34, 456.21));
            p += dot(p, p + 45.32);
            return fract(p.x * p.y);
        }

        static float noise(float2 p) {
            float2 i = floor(p), f = fract(p);
            f = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
            return mix(mix(hash(i), hash(i + float2(1.0, 0.0)), f.x), mix(hash(i + float2(0.0, 1.0)), hash(i + float2(1.0, 1.0)), f.x), f.y);
        }

        static float cloud(float2 p) {
            return noise(p) * 0.65 + noise(float2x2(1.6, 1.2, -1.2, 1.6) * p + 7.3) * 0.35;
        }

        // Bands of light, bent by slow clouds, with darkness between them.
        static float silk(float2 p, float t) {
            float2 bend = float2(cloud(p * 0.95 + float2(t * 0.6, -t * 0.4)), cloud(p * 0.95 + float2(-t * 0.5, t * 0.5) + 5.2)) - 0.5;
            float2 q = p + bend * 0.95;
            float band = cloud(q * float2(1.3, 0.55) + float2(t * 0.3, t * 0.12));
            float fold = smoothstep(0.0, 1.0, 1.0 - abs(2.0 * fract(band * 2.2 + t * 0.1) - 1.0));
            float area = smoothstep(0.34, 0.7, cloud(q * 0.85 + float2(3.7, -t * 0.45)));
            return area * (0.18 + 0.92 * pow(fold, 1.8)) + 0.04;
        }

        // The middle of the screen is zero, and the short side is about one.
        static float2 centered(float2 place, float2 size) {
            return (place - 0.5 * size) / clamp(min(size.x, size.y), 420.0, 900.0);
        }

        // Rounds off the brightest parts, so they never go flat.
        static float glow(float2 p, float t) {
            return (1.0 - exp(-1.7 * silk(p, t * 0.1))) * 1.12;
        }
        """

    private static let aurora = """
        static float3 aurora(float2 place, float2 size, float t, float light) {
            float amount = glow(centered(place, size), t);
            float3 pine = float3(0.004, 0.475, 0.435);
            return mix(pine * amount, mix(float3(1.0), pine, amount * 0.32), light);
        }
        """

    private static let rose = """
        static float3 rose(float2 place, float2 size, float t, float light) {
            float2 p = centered(place, size);
            float amount = glow(p * 0.9 + 3.0, t);
            float3 tint = mix(float3(0.72, 0.13, 0.36), float3(0.42, 0.16, 0.62), cloud(p * 0.8 + t * 0.02));
            return mix(tint * amount, mix(float3(1.0), tint, amount * 0.3), light);
        }
        """

    private static let christmas = """
        // Snowflakes in layers: the near ones are bigger, softer and faster.
        static float snow(float2 place, float t) {
            float sum = 0.0;
            for (int i = 0; i < 6; i++) {
                float near = float(i) / 5.0;
                float cell = mix(34.0, 130.0, near * near);
                float2 q = place;
                q.x += sin(t * (0.25 + near * 0.2) + float(i) * 1.7 + place.y * 0.006) * mix(5.0, 20.0, near) + t * mix(2.0, 7.0, near);
                float column = floor(q.x / cell);
                q.y += t * mix(13.0, 46.0, near) + hash(float2(column, float(i) + 3.0)) * cell * 7.0;
                float2 id = float2(column, floor(q.y / cell));
                float2 f = float2(fract(q.x / cell), fract(q.y / cell));
                float h = hash(id + float(i) * 17.3);
                float2 middle = 0.5 + 0.5 * (float2(hash(id + 4.1), hash(id + 9.7)) - 0.5);
                float radius = mix(1.1, 4.6, near) * (0.7 + 0.6 * h);
                float edge = mix(0.8, 3.6, near);
                float d = length((f - middle) * cell);
                sum += step(0.48, h) * (1.0 - smoothstep(radius - edge * 0.5, radius + edge, d)) * mix(0.55, 0.8, near);
            }
            return min(sum, 1.0);
        }

        // How much of a point is covered by a row of firs standing on the ground.
        static float firs(float2 place, float width, float ground, float height, float seed) {
            float cover = 0.0;
            for (int k = -1; k <= 1; k++) {
                float id = floor(place.x / width) + float(k);
                float h = hash(float2(id, seed));
                float middle = (id + 0.5 + (h - 0.5) * 0.5) * width;
                float tall = height * (0.6 + 0.55 * hash(float2(id, seed + 2.0)));
                float up = (place.y - ground) / tall;
                float tier = fract(up * 5.0);
                float reach = width * 0.52 * (1.0 - up) * mix(1.0, 0.62, tier);
                float inside = (1.0 - smoothstep(reach - 1.0, reach + 1.0, abs(place.x - middle))) * step(up, 1.0) * step(-0.2, up);
                cover = max(cover, inside);
            }
            return cover;
        }

        static float hills(float x, float seed, float size) {
            return (noise(float2(x / size, seed)) - 0.5) * size * 0.22;
        }

        // A snowy night, with firs and a few warm lights.
        static float3 christmas(float2 place, float2 size, float t, float light) {
            float up = place.y / size.y;
            float2 p = centered(place, size);
            float amount = glow(p * 0.8 + 11.0, t * 0.7);
            float3 night = mix(float3(0.010, 0.165, 0.145), float3(0.0, 0.022, 0.026), smoothstep(0.05, 0.95, up));
            float3 day = mix(float3(0.80, 0.92, 0.90), float3(0.93, 0.975, 0.97), smoothstep(0.0, 0.8, up));
            float3 color = mix(night + float3(0.004, 0.36, 0.32) * amount * 0.55 * smoothstep(0.25, 0.9, up), day, light);
            // Red light low in the sky.
            float ember = exp(-pow((up - 0.36) * 5.0, 2.0)) * (0.55 + 0.45 * cloud(float2(p.x * 1.4 + t * 0.03, 2.0)));
            color = mix(color + float3(0.34, 0.0, 0.03) * ember * 0.42, mix(color, float3(1.0, 0.90, 0.87), ember * 0.5), light);

            float base = size.y * 0.095;
            float far = firs(place, 46.0, base + 38.0 + hills(place.x, 3.0, 260.0), size.y * 0.13, 1.0);
            color = mix(color, mix(float3(0.006, 0.105, 0.092), float3(0.60, 0.78, 0.75), light), far);
            float close = firs(place + float2(31.0, 0.0), 84.0, base + 6.0 + hills(place.x, 8.0, 320.0), size.y * 0.20, 5.0);
            color = mix(color, mix(float3(0.002, 0.050, 0.044), float3(0.25, 0.53, 0.49), light), close);

            // Lights on the nearest trees, each breathing at its own pace.
            float2 spot = floor(place / 17.0);
            float pick = hash(spot + 40.0);
            float2 off = 0.5 + 0.4 * (float2(hash(spot + 1.0), hash(spot + 2.0)) - 0.5);
            float d = length((fract(place / 17.0) - off) * 17.0);
            float beat = 0.55 + 0.45 * sin(t * (0.7 + pick) + pick * 40.0);
            float3 lamp = mix(float3(1.0, 0.16, 0.14), float3(1.0, 0.72, 0.28), step(0.8, pick));
            color += lamp * close * step(0.6, pick) * beat * (exp(-d * d * 0.28) + 0.28 * exp(-d * d * 0.03)) * mix(1.0, 0.75, light);

            float ground = 1.0 - smoothstep(-1.5, 1.5, place.y - base - 9.0 - hills(place.x + 90.0, 14.0, 420.0));
            color = mix(color, mix(float3(0.20, 0.36, 0.36), float3(1.0), light), ground);
            return mix(color, mix(float3(0.93, 0.98, 1.0), float3(1.0), light), snow(place, t) * mix(0.85, 0.95, light));
        }
        """

    private static let stars = """
        // Stars that twinkle, a band of faraway light, and now and then a falling one.
        static float3 stars(float2 place, float2 size, float t, float light) {
            float up = place.y / size.y;
            float2 p = centered(place, size);
            float3 night = mix(float3(0.055, 0.045, 0.17), float3(0.008, 0.012, 0.045), smoothstep(0.0, 0.8, up));
            float3 day = mix(float3(0.88, 0.88, 1.0), float3(0.96, 0.96, 1.0), up);
            float across = p.x * 0.62 - p.y * 0.55;
            float band = exp(-across * across * 7.0) * cloud(p * 2.2 + float2(t * 0.008, 0.0));
            float3 color = mix(night + float3(0.26, 0.22, 0.62) * band * 0.85, mix(day, float3(0.70, 0.70, 0.98), band * 0.6), light);
            float3 white = mix(float3(0.93, 0.95, 1.0), float3(0.33, 0.33, 0.78), light);
            for (int i = 0; i < 3; i++) {
                float cell = 24.0 + float(i) * 25.0;
                float2 q = (place + float2(t * (0.35 + float(i) * 0.5), 0.0)) / cell + float(i) * 9.1;
                float2 id = floor(q);
                float h = hash(id + float(i));
                float2 off = 0.5 + 0.7 * (float2(hash(id + 3.3), hash(id + 6.6)) - 0.5);
                float d = length((fract(q) - off) * cell);
                float beat = 0.6 + 0.4 * sin(t * (0.5 + h * 1.6) + h * 50.0);
                float r = 0.5 + 0.35 * float(i);
                color = mix(color, white, step(0.45, h) * beat * min(1.0, exp(-d * d / (r * r * 1.6)) + 0.12 * exp(-d * d / (r * r * 22.0))));
            }
            float turn = floor(t / 11.0);
            float go = fract(t / 11.0) * 11.0;
            float2 from = size * float2(0.25 + 0.7 * hash(float2(turn, 1.0)), 0.62 + 0.32 * hash(float2(turn, 2.0)));
            float2 way = normalize(float2(-1.0, -0.45));
            float2 rel = place - from - way * go * 330.0;
            float along = dot(rel, way);
            float aside = dot(rel, float2(-way.y, way.x));
            float trail = exp(-aside * aside * 0.9) * smoothstep(-120.0, 0.0, along) * step(along, 0.0) * smoothstep(1.3, 0.5, go);
            return mix(color, white, trail * 0.9);
        }
        """

    private static let ocean = """
        // The net of light that waves cast through water.
        static float ripples(float2 p, float t) {
            float2 q = p;
            float sum = 1.0;
            for (int n = 1; n <= 4; n++) {
                float s = t * (1.0 - 3.5 / float(n));
                q = p + float2(cos(s - q.x) + sin(s + q.y), sin(s - q.y) + cos(s + q.x));
                sum += 1.0 / length(float2(p.x / (sin(q.x + s) / 0.005), p.y / (cos(q.y + s) / 0.005)));
            }
            sum = 1.17 - pow(sum / 4.0, 1.4);
            return min(pow(abs(sum), 8.0), 1.0);
        }

        // Below the surface: slow light from above, and bubbles on their way up.
        static float3 ocean(float2 place, float2 size, float t, float light) {
            float up = place.y / size.y;
            float2 p = centered(place, size);
            float3 deep = mix(float3(0.0, 0.020, 0.060), float3(0.010, 0.235, 0.42), pow(up, 1.6));
            float3 day = mix(float3(0.74, 0.88, 0.97), float3(0.93, 0.98, 1.0), up);
            float lean = p.x + (0.62 - p.y) * 0.32;
            float rays = noise(float2(lean * 5.0 + t * 0.07, t * 0.09)) * noise(float2(lean * 11.0 - t * 0.05, 4.0 + t * 0.07));
            float shine = rays * pow(up, 1.3) * 1.35 + ripples(p * 5.5, t * 0.32) * 0.45 * pow(up, 2.6);
            float3 color = mix(deep + float3(0.12, 0.55, 0.72) * shine, mix(day, float3(1.0), min(shine * 0.9, 1.0)), light);
            for (int i = 0; i < 3; i++) {
                float cell = 62.0 + float(i) * 48.0;
                float2 q = place;
                q.x += sin(t * 0.5 + place.y * 0.02 + float(i)) * 6.0;
                float column = floor(q.x / cell);
                q.y -= t * (12.0 + float(i) * 8.0) + hash(float2(column, float(i))) * cell * 5.0;
                float2 id = float2(column, floor(q.y / cell));
                float h = hash(id + float(i) * 5.0);
                float r = (1.6 + float(i) * 1.5) * (0.7 + 0.6 * h);
                float d = length((float2(fract(q.x / cell), fract(q.y / cell)) - 0.5 - 0.4 * (float2(h, hash(id + 2.0)) - 0.5)) * cell);
                float ring = (1.0 - smoothstep(0.5, 1.4, abs(d - r))) * 0.55 + (1.0 - smoothstep(r - 1.0, r, d)) * 0.13;
                color = mix(color, mix(float3(0.62, 0.90, 1.0), float3(0.16, 0.50, 0.75), light), step(0.5, h) * ring * 0.8);
            }
            return color;
        }
        """

    private static let desert = """
        // Dunes at dusk, drifting past.
        static float3 desert(float2 place, float2 size, float t, float light) {
            float up = place.y / size.y;
            float2 p = centered(place, size);
            float3 dusk = mix(float3(0.50, 0.17, 0.05), float3(0.035, 0.018, 0.055), smoothstep(0.16, 0.85, up));
            float3 day = mix(float3(1.0, 0.86, 0.72), float3(1.0, 0.965, 0.93), smoothstep(0.15, 0.75, up));
            float3 color = mix(dusk, day, light);
            float2 sun = place - size * float2(0.68, 0.42);
            float away = length(sun);
            color += mix(float3(0.95, 0.42, 0.12), float3(0.25, 0.06, -0.10), light) * exp(-away * away / 14000.0) * 0.32;
            color = mix(color, mix(float3(0.99, 0.66, 0.34), float3(1.0, 0.78, 0.52), light), (1.0 - smoothstep(30.0, 32.0, away)) * 0.92);
            color += float3(0.30, 0.10, 0.05) * cloud(p * float2(1.2, 5.0) + float2(t * 0.02, 0.0)) * smoothstep(0.25, 0.6, up) * 0.16 * (1.0 - light);
            for (int i = 0; i < 4; i++) {
                float n = float(i);
                float wide = 420.0 - n * 45.0;
                float x = place.x + t * (1.2 + n * 1.6) + n * 170.0;
                float bend = noise(float2(x / wide, n * 3.0));
                float top = size.y * (0.36 - n * 0.085) + (bend - 0.5) * 150.0;
                float slope = noise(float2((x + 9.0) / wide, n * 3.0)) - bend;
                float cover = 1.0 - smoothstep(-1.0, 1.0, place.y - top);
                float3 sand = mix(mix(float3(0.42, 0.15, 0.06), float3(0.045, 0.018, 0.022), n / 3.2), mix(float3(0.98, 0.78, 0.58), float3(0.90, 0.62, 0.40), n / 3.0), light);
                float lit = clamp(0.5 + slope * 26.0, 0.0, 1.0) * exp((place.y - top) / 95.0);
                float waves = sin((place.y - top) * 0.55 + sin(x * 0.035) * 3.0 + x * 0.05) * exp((place.y - top) / 40.0);
                sand += mix(float3(0.34, 0.15, 0.06), float3(0.07, 0.07, 0.06), light) * lit * (1.0 - n * 0.2) + 0.012 * waves;
                color = mix(color, sand, cover);
            }
            return color;
        }
        """

    private static let fireflies = """
        // A dark wood after rain, with fireflies.
        static float3 fireflies(float2 place, float2 size, float t, float light) {
            float up = place.y / size.y;
            float2 p = centered(place, size);
            float mist = cloud(p * float2(1.1, 2.2) + float2(t * 0.025, 0.0));
            float3 color = mix(mix(float3(0.035, 0.105, 0.035), float3(0.006, 0.022, 0.016), up) + float3(0.05, 0.12, 0.05) * mist * 0.65,
                               mix(float3(0.86, 0.94, 0.80), float3(0.97, 0.99, 0.94), up) - 0.05 * mist, light);
            for (int i = 0; i < 3; i++) {
                float n = float(i);
                float wide = 72.0 + n * 40.0;
                float x = place.x + n * 53.0;
                float id = floor(x / wide);
                float h = hash(float2(id, n + 7.0));
                float middle = (id + 0.3 + 0.4 * h) * wide + sin(place.y * 0.006 + h * 6.0) * 1.6;
                float thick = (4.0 + n * 5.0) * (0.7 + 0.6 * h) * (1.0 + 0.5 * exp(-place.y / 60.0));
                float trunk = (1.0 - smoothstep(thick - 1.5, thick + 1.5, abs(x - middle))) * step(0.35, h);
                color = mix(color, mix(float3(0.022, 0.066, 0.034) * (1.0 - n * 0.3), float3(0.62, 0.75, 0.56) - n * 0.05, light), trunk * (0.85 - 0.5 * up));
            }
            for (int i = 0; i < 16; i++) {
                float n = float(i);
                float a = hash(float2(n, 1.0)), b = hash(float2(n, 2.0)), c = hash(float2(n, 3.0));
                float2 at = size * float2(a, 0.08 + 0.8 * b);
                at += float2(sin(t * (0.16 + 0.12 * c) + n * 2.4), cos(t * (0.13 + 0.1 * a) + n * 1.3)) * float2(58.0, 44.0);
                float2 rel = place - at;
                float d2 = dot(rel, rel);
                float beat = smoothstep(-0.2, 0.9, sin(t * (0.45 + 0.4 * b) + n * 5.0));
                float3 warm = mix(float3(0.86, 1.0, 0.36), float3(0.62, 0.66, 0.05), light);
                color = mix(color, warm, min(1.0, beat * (exp(-d2 / 3.2) + 0.30 * exp(-d2 / 90.0) + 0.08 * exp(-d2 / 900.0))));
            }
            return color;
        }
        """
}
