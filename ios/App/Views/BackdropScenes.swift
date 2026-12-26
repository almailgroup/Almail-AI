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
        case .kuwait: kuwait
        case .rain: rain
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

        // The skyline of faraway mountains, between about zero and one.
        static float ridge(float x, float seed) {
            float sum = 0.0, part = 0.55;
            for (int i = 0; i < 4; i++) {
                sum += part * (1.0 - abs(2.0 * noise(float2(x, seed + float(i) * 7.0)) - 1.0));
                x *= 2.13;
                part *= 0.46;
            }
            return sum;
        }

        static float hills(float x, float seed, float size) {
            return (noise(float2(x / size, seed)) - 0.5) * size * 0.22;
        }

        // A row of firs standing on the ground: how much of a point they cover, and how close it is to the top of a branch.
        static float2 firs(float2 place, float width, float ground, float height, float seed) {
            float2 found = float2(0.0);
            for (int k = -1; k <= 1; k++) {
                float id = floor(place.x / width) + float(k);
                float h = hash(float2(id, seed));
                float middle = (id + 0.5 + (h - 0.5) * 0.5) * width;
                float tall = height * (0.6 + 0.55 * hash(float2(id, seed + 2.0)));
                float up = (place.y - ground) / tall;
                float tier = fract(up * 6.0);
                float reach = width * 0.5 * (1.0 - up) * mix(1.0, 0.58, tier) + sin(place.y * 1.7 + place.x) * 0.5;
                float inside = (1.0 - smoothstep(reach - 1.0, reach + 1.0, abs(place.x - middle))) * step(up, 1.0) * step(-0.3, up);
                if (inside > found.x) found = float2(inside, (1.0 - tier) * step(0.0, up));
            }
            return found;
        }

        // A few lights that wander, each at its own pace.
        static float3 wander(float3 color, float3 warm, float2 place, float2 size, float t, float top) {
            for (int i = 0; i < 14; i++) {
                float n = float(i);
                float a = hash(float2(n, 1.0)), b = hash(float2(n, 2.0)), c = hash(float2(n, 3.0));
                float2 at = size * float2(a, 0.05 + top * b);
                at += float2(sin(t * (0.16 + 0.12 * c) + n * 2.4), cos(t * (0.13 + 0.1 * a) + n * 1.3)) * float2(58.0, 40.0);
                float2 rel = place - at;
                float d2 = dot(rel, rel);
                if (d2 > 5000.0) continue;
                float beat = smoothstep(-0.2, 0.9, sin(t * (0.45 + 0.4 * b) + n * 5.0));
                color = mix(color, warm, min(1.0, beat * (exp(-d2 / 3.4) + 0.32 * exp(-d2 / 70.0) + 0.10 * exp(-d2 / 900.0))));
            }
            return color;
        }
        """

    private static let aurora = """
        // Curtains of light hanging in a dark sky. Only pine green and black.
        static float3 aurora(float2 place, float2 size, float t, float light) {
            float up = place.y / size.y;
            float2 p = centered(place, size);
            float3 night = mix(float3(0.000, 0.052, 0.047), float3(0.001, 0.012, 0.011), smoothstep(0.0, 0.9, up));
            float3 day = mix(float3(0.80, 0.93, 0.91), float3(0.95, 0.99, 0.985), smoothstep(0.0, 0.9, up));
            float shine = 0.0, edge = 0.0;
            for (int i = 0; i < 3; i++) {
                float n = float(i);
                float drift = t * (0.020 + 0.007 * n);
                // The foot of the curtain winds across the sky.
                float foot = 0.60 - n * 0.27 + 0.34 * (noise(float2(p.x * 0.85 + drift + n * 7.0, n * 3.0 + t * 0.016)) - 0.5)
                    + 0.09 * sin(p.x * 3.1 + t * 0.07 + n * 2.0) + p.x * (0.20 - 0.17 * n);
                float over = p.y - (foot - 0.12);
                // Folds, seen as rays.
                float fold = p.x * 5.0 + 1.6 * noise(float2(p.x * 2.2 - drift * 2.0, t * 0.03 + n)) + n * 5.0;
                float rays = 0.45 + 0.55 * noise(float2(fold * 1.5 + t * 0.09, n + over * 0.5)) + 0.28 * (noise(float2(fold * 5.0 - t * 0.12, n * 2.0)) - 0.5);
                float tall = 0.24 + 0.34 * noise(float2(fold * 0.6 + t * 0.03, n + 9.0));
                float body = smoothstep(-0.045, 0.035, over) * exp(-max(over, 0.0) / tall);
                float level = (1.0 - n * 0.24) * (0.50 + 0.65 * noise(float2(p.x * 0.7 - t * 0.02, n * 4.0 + 1.0)));
                shine += body * rays * level;
                edge += exp(-pow(over * 17.0, 2.0)) * rays * level;
            }
            float3 color = night + float3(0.000, 0.50, 0.44) * shine * 0.95 + float3(0.10, 0.62, 0.54) * edge * 0.30;
            float2 cell = floor(place / 23.0);
            float h = hash(cell);
            float d = length((fract(place / 23.0) - 0.5 - 0.7 * (float2(hash(cell + 3.0), hash(cell + 6.0)) - 0.5)) * 23.0);
            color += float3(0.55, 0.85, 0.80) * step(0.70, h) * exp(-d * d * 1.5) * (0.5 + 0.4 * sin(t * (0.5 + h) + h * 40.0)) * smoothstep(0.1, 0.6, up);
            float3 pale = mix(day, float3(0.36, 0.72, 0.67), min(1.0, shine * 0.62 + edge * 0.18));
            return mix(color, pale, light);
        }
        """

    private static let rose = """
        // Petals drifting down. How much of a point they cover, and how light they are there.
        static float2 petals(float2 place, float t) {
            float2 found = float2(0.0);
            for (int i = 0; i < 4; i++) {
                float near = float(i) / 3.0;
                float cell = mix(78.0, 210.0, near);
                float2 q = place;
                q.x += t * mix(6.0, 15.0, near) + sin(t * 0.35 + place.y * 0.006 + float(i) * 2.1) * mix(10.0, 26.0, near);
                float column = floor(q.x / cell);
                q.y += t * mix(11.0, 30.0, near) + hash(float2(column, float(i) + 3.0)) * cell * 7.0;
                float2 id = float2(column, floor(q.y / cell));
                float h = hash(id + float(i) * 17.3);
                if (h < 0.38) continue;
                float2 off = 0.5 + 0.36 * (float2(hash(id + 4.1), hash(id + 9.7)) - 0.5);
                float2 f = (float2(fract(q.x / cell), fract(q.y / cell)) - off) * cell;
                if (dot(f, f) > 700.0) continue;
                float a = h * 6.3 + t * (0.25 + 0.5 * h) + sin(t * 0.6 + h * 20.0) * 0.8;
                f = float2(cos(a) * f.x - sin(a) * f.y, sin(a) * f.x + cos(a) * f.y);
                float big = mix(5.5, 17.0, near) * (0.75 + 0.5 * h);
                // It turns over as it falls, so it looks narrower at times.
                f.x /= 0.38 + 0.62 * abs(cos(t * (0.4 + 0.3 * h) + h * 9.0));
                float v = f.y / big;
                float wide = 0.72 * sqrt(max(1.0 - v * v, 0.0)) * (1.0 + 0.36 * v) - 0.20 * smoothstep(0.62, 1.0, v) * exp(-pow(f.x / big * 7.0, 2.0));
                float blur = near > 0.9 ? 0.34 : 0.10;
                float inside = smoothstep(-blur, blur, wide - abs(f.x) / big) * step(abs(v), 1.0) * mix(0.75, 0.95, near);
                if (inside > found.x) found = float2(inside, 0.5 + 0.42 * v - 0.25 * exp(-pow(f.x / big * 9.0, 2.0)));
            }
            return found;
        }

        // Rose petals in warm evening light.
        static float3 rose(float2 place, float2 size, float t, float light) {
            float up = place.y / size.y;
            float2 p = centered(place, size);
            float amount = glow(p * 0.8 + 3.0, t * 0.8);
            float3 night = mix(float3(0.330, 0.050, 0.150), float3(0.055, 0.012, 0.070), smoothstep(0.0, 0.85, up));
            float3 day = mix(float3(1.0, 0.86, 0.89), float3(1.0, 0.965, 0.96), smoothstep(0.0, 0.8, up));
            float3 color = mix(night + float3(0.62, 0.13, 0.30) * amount * 0.55, mix(day, float3(0.97, 0.72, 0.80), amount * 0.4), light);
            float away = length(place - size * float2(0.86, 0.90));
            color += mix(float3(0.95, 0.42, 0.34), float3(0.0, 0.05, 0.02), light) * exp(-away / 190.0) * 0.50;
            // Lights far away, out of focus.
            for (int i = 0; i < 6; i++) {
                float n = float(i);
                float2 at = size * float2(hash(float2(n, 21.0)), hash(float2(n, 22.0))) + float2(sin(t * 0.09 + n), cos(t * 0.07 + n * 2.0)) * 24.0;
                float r = 16.0 + 30.0 * hash(float2(n, 23.0));
                float d = length(place - at);
                float beat = 0.6 + 0.4 * sin(t * 0.3 + n * 2.6);
                color += mix(float3(0.95, 0.40, 0.46), float3(0.0, -0.10, -0.07), light) * (smoothstep(r + 3.0, r - 3.0, d) * (0.65 + 0.35 * smoothstep(r - 8.0, r, d))) * 0.10 * beat;
            }
            float2 leaf = petals(place, t);
            float3 tint = mix(mix(float3(0.62, 0.06, 0.20), float3(1.0, 0.56, 0.64), leaf.y), mix(float3(0.86, 0.32, 0.46), float3(1.0, 0.74, 0.80), leaf.y), light);
            return mix(color, tint, leaf.x);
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

        // A snowy night: a moon behind the clouds, firs with lights, and a cabin where someone is home.
        static float3 christmas(float2 place, float2 size, float t, float light) {
            float up = place.y / size.y;
            float2 p = centered(place, size);
            float amount = up > 0.2 ? glow(p * 0.8 + 11.0, t * 0.7) : 0.0;
            float3 night = mix(float3(0.030, 0.215, 0.205), float3(0.002, 0.030, 0.040), smoothstep(0.10, 0.85, up));
            float3 day = mix(float3(0.78, 0.91, 0.90), float3(0.94, 0.98, 0.98), smoothstep(0.0, 0.8, up));
            float3 color = mix(night + float3(0.004, 0.36, 0.32) * amount * 0.5 * smoothstep(0.25, 0.9, up), day, light);

            float away = length(place - size * float2(0.76, 0.80));
            float disc = 1.0 - smoothstep(23.0, 25.0, away);
            float face = 0.86 + 0.14 * cloud(place / 13.0);
            color = mix(color + float3(0.42, 0.62, 0.60) * (exp(-away / 42.0) * 0.42 + exp(-away / 150.0) * 0.20), color + 0.10 * exp(-away / 90.0), light);
            color = mix(color, mix(float3(0.93, 0.98, 0.95) * face, float3(1.0), light), disc);

            // Nothing of this reaches into the sky.
            if (up < 0.42) {
                float base = size.y * 0.105;
                float peaks = base + 40.0 + ridge(place.x / 230.0, 4.0) * size.y * 0.15;
                float slope = ridge((place.x + 7.0) / 230.0, 4.0) - ridge(place.x / 230.0, 4.0);
                float range = 1.0 - smoothstep(-1.0, 1.0, place.y - peaks);
                float3 rock = mix(float3(0.035, 0.175, 0.175), float3(0.70, 0.85, 0.85), light) + clamp(slope * 2.4, -0.06, 0.10) * exp((place.y - peaks) / 22.0);
                rock = mix(rock, mix(float3(0.24, 0.44, 0.45), float3(0.98), light), smoothstep(size.y * 0.045, 0.0, peaks - place.y) * 0.75);
                color = mix(color, mix(rock, mix(night, day, light), 0.45 * smoothstep(0.0, 120.0, peaks - place.y)), range);

                float3 frost = mix(float3(0.34, 0.55, 0.55), float3(0.97, 1.0, 1.0), light);
                float2 far = firs(place, 40.0, base + 30.0 + hills(place.x, 3.0, 260.0), size.y * 0.11, 1.0);
                color = mix(color, mix(mix(float3(0.010, 0.120, 0.112), float3(0.55, 0.75, 0.73), light), frost, smoothstep(0.55, 1.0, far.y) * 0.35), far.x);

                float2 close = firs(place + float2(size.x * 0.27 - 126.0, 0.0), 84.0, base + 2.0 + hills(place.x, 8.0, 320.0), size.y * 0.19, 5.0);
                color = mix(color, mix(mix(float3(0.004, 0.066, 0.058), float3(0.20, 0.49, 0.45), light), frost, smoothstep(0.62, 1.0, close.y) * 0.42), close.x);

                // Lights on the nearest trees, each breathing at its own pace.
                float2 spot = floor(place / 15.0);
                float pick = hash(spot + 40.0);
                float2 off = 0.5 + 0.4 * (float2(hash(spot + 1.0), hash(spot + 2.0)) - 0.5);
                float d = length((fract(place / 15.0) - off) * 15.0);
                float beat = 0.55 + 0.45 * sin(t * (0.7 + pick) + pick * 40.0);
                float3 lamp = mix(float3(1.0, 0.16, 0.14), float3(1.0, 0.72, 0.28), step(0.78, pick));
                color += lamp * close.x * step(0.56, pick) * beat * (exp(-d * d * 0.30) + 0.30 * exp(-d * d * 0.03)) * mix(1.0, 0.75, light);

                // The cabin, in front of them.
                float2 home = place - float2(size.x * 0.27, base + 20.0 + hills(size.x * 0.27, 3.0, 260.0) * 0.5);
                float walls = step(abs(home.x), 30.0) * step(-24.0, home.y) * step(home.y, 25.0);
                float roof = 25.0 + (40.0 - abs(home.x)) * 0.72;
                float gable = step(abs(home.x), 40.0) * step(home.y, roof) * step(20.0, home.y + step(30.0, abs(home.x)) * 4.0);
                float chimney = step(abs(home.x - 17.0), 4.5) * step(25.0, home.y) * step(home.y, 54.0);
                float smoke = exp(-pow((home.x - 17.0 - sin(home.y * 0.035 - t * 0.5) * (home.y - 54.0) * 0.16) / (3.0 + max(home.y - 54.0, 0.0) * 0.13), 2.0))
                    * smoothstep(54.0, 62.0, home.y) * smoothstep(210.0, 70.0, home.y) * (0.5 + 0.5 * noise(float2(home.x * 0.05, home.y * 0.05 - t * 0.45)));
                color = mix(color, mix(float3(0.42, 0.58, 0.58), float3(1.0), light), smoke * 0.35);
                float3 wood = mix(float3(0.120, 0.050, 0.040), float3(0.62, 0.36, 0.28), light) * (0.86 + 0.14 * step(1.2, fract(home.y / 6.0) * 6.0));
                color = mix(color, wood * 0.8, max(walls, chimney));
                color = mix(color, wood * 0.7, gable);
                color = mix(color, frost * mix(1.25, 1.0, light), gable * smoothstep(roof - 7.0, roof - 5.5, home.y) + chimney * step(50.0, home.y));
                float2 pane = float2(abs(abs(home.x) - 16.0), abs(home.y - 6.0));
                float window = step(pane.x, 7.0) * step(pane.y, 8.0);
                float bars = step(1.0, pane.x) * step(1.0, pane.y);
                float flicker = 0.93 + 0.07 * sin(t * 2.1) * sin(t * 1.3);
                color = mix(color, float3(1.0, 0.72, 0.30) * flicker, window * mix(0.35, 1.0, bars));
                float halo = exp(-dot(pane, pane) / 260.0);
                color += float3(0.95, 0.46, 0.12) * halo * (1.0 - window) * mix(0.40, 0.10, light) * flicker;

                // Drifts, lit by the moon and by the windows.
                for (int i = 0; i < 2; i++) {
                    float n = float(i);
                    float x = place.x + n * 210.0;
                    float top = base + 12.0 - n * 34.0 + hills(x, 14.0 + n, 420.0) * (0.75 + n * 0.3);
                    float lean = hills(x + 12.0, 14.0 + n, 420.0) - hills(x, 14.0 + n, 420.0);
                    float3 bank = mix(float3(0.19, 0.40, 0.42), float3(0.045, 0.145, 0.160), smoothstep(0.0, 95.0, top - place.y)) * (1.0 - n * 0.22);
                    bank = mix(bank + clamp(lean * 0.05, -0.06, 0.08), mix(float3(1.0), float3(0.86, 0.94, 0.95), smoothstep(0.0, 110.0, top - place.y)) - n * 0.02, light);
                    bank += float3(0.60, 0.28, 0.07) * exp(-pow(home.x / 62.0, 2.0) - pow((home.y + 34.0) / 26.0, 2.0)) * mix(0.55, 0.12, light) * (1.0 - n * 0.7);
                    bank += step(0.985, hash(floor(place / 2.0) + n)) * 0.10 * (1.0 - light);
                    color = mix(color, bank, 1.0 - smoothstep(-1.2, 1.2, place.y - top));
                }
            }
            return mix(color, mix(float3(0.93, 0.98, 1.0), float3(1.0), light), snow(place, t) * mix(0.8, 0.95, light));
        }
        """

    private static let stars = """
        // The Milky Way over the mountains, with stars that twinkle and now and then a falling one.
        static float3 stars(float2 place, float2 size, float t, float light) {
            float up = place.y / size.y;
            float2 p = centered(place, size);
            float3 night = mix(float3(0.115, 0.085, 0.300), float3(0.010, 0.014, 0.058), smoothstep(0.10, 0.75, up));
            float3 day = mix(float3(0.87, 0.86, 1.0), float3(0.96, 0.96, 1.0), up);
            float across = p.x * 0.78 - p.y * 0.42 + 0.10 + 0.10 * (cloud(p * 1.7 + 4.0) - 0.5);
            float dust = cloud(p * 3.1 + float2(t * 0.006, 2.0));
            float core = exp(-across * across * 26.0), band = exp(-across * across * 6.5);
            float rift = smoothstep(0.30, 0.85, cloud(float2(across * 5.0, (p.x + p.y) * 2.2) + 13.0) * 0.6 + cloud(p * 6.0 + 3.0) * 0.4) * exp(-pow((across - 0.02 + 0.06 * (dust - 0.5)) * 10.0, 2.0));
            float3 milk = float3(0.30, 0.22, 0.72) * band * (0.35 + 0.9 * dust) + float3(0.62, 0.40, 0.72) * core * (0.25 + 0.8 * dust);
            milk *= (1.0 - 0.80 * rift) * smoothstep(1.5, 0.35, up + 0.12);
            float3 color = mix(night + milk * 0.66, mix(day, float3(0.66, 0.64, 0.97), min(1.0, band * (0.3 + dust * 0.6))), light);
            float3 white = mix(float3(0.95, 0.96, 1.0), float3(0.33, 0.33, 0.78), light);
            for (int i = 0; i < 4; i++) {
                float n = float(i);
                float cell = i == 0 ? 9.0 : 14.0 + n * 26.0;
                float2 q = (place + float2(t * (0.25 + n * 0.35), 0.0)) / cell + n * 9.1;
                float2 id = floor(q);
                float h = hash(id + n);
                float2 off = 0.5 + 0.7 * (float2(hash(id + 3.3), hash(id + 6.6)) - 0.5);
                float2 rel = (fract(q) - off) * cell;
                float d2 = dot(rel, rel);
                float beat = 0.62 + 0.38 * sin(t * (0.5 + h * 1.6) + h * 50.0);
                float r = 0.42 + 0.30 * n;
                float shine = min(1.0, exp(-d2 / (r * r * 1.6)) + 0.12 * exp(-d2 / (r * r * 22.0)));
                // The brightest have rays.
                if (i == 3) shine = min(1.0, shine + 0.5 * step(0.8, h) * (exp(-abs(rel.x) * 2.6 - abs(rel.y) * 0.28) + exp(-abs(rel.y) * 2.6 - abs(rel.x) * 0.28)));
                float shown = i == 0 ? step(0.90 - band * 0.40, h) * 0.55 : step(0.52, h);
                color = mix(color, mix(white, mix(float3(1.0, 0.82, 0.70), float3(0.70, 0.84, 1.0), hash(id + 8.0)), 0.35 * (1.0 - light)), shown * beat * shine);
            }
            float turn = floor(t / 11.0);
            float go = fract(t / 11.0) * 11.0;
            float2 from = size * float2(0.35 + 0.6 * hash(float2(turn, 1.0)), 0.68 + 0.28 * hash(float2(turn, 2.0)));
            float2 way = normalize(float2(-1.0, -0.45));
            float2 rel = place - from - way * go * 330.0;
            float along = dot(rel, way);
            float aside = dot(rel, float2(-way.y, way.x));
            float trail = exp(-aside * aside * 0.9) * smoothstep(-140.0, 0.0, along) * step(along, 0.0) * smoothstep(1.3, 0.5, go);
            color = mix(color, white, trail * 0.9);
            // A last light behind the mountains.
            color += mix(float3(0.42, 0.20, 0.52), float3(0.06, -0.02, 0.0), light) * exp(-pow(max(up - 0.14, 0.0) * 6.0, 2.0)) * 0.34;
            // Nothing of this reaches into the sky.
            if (up < 0.36) {
                for (int i = 0; i < 3; i++) {
                    float n = float(i);
                    float wide = 250.0 - n * 45.0;
                    float top = size.y * (0.135 - n * 0.052) + ridge((place.x + t * n * 0.25) / wide, 3.0 + n * 5.0) * size.y * (0.125 - n * 0.022);
                    float lean = ridge((place.x + 6.0 + t * n * 0.25) / wide, 3.0 + n * 5.0) * size.y * (0.125 - n * 0.022) + size.y * (0.135 - n * 0.052) - top;
                    float3 rock = mix(mix(float3(0.155, 0.110, 0.330), float3(0.018, 0.016, 0.060), n / 2.0), mix(float3(0.74, 0.72, 0.95), float3(0.47, 0.45, 0.80), n / 2.0), light);
                    rock += clamp(lean * 0.016, -0.05, 0.07) * (1.0 - n * 0.35) * exp((place.y - top) / 16.0);
                    rock = mix(rock, mix(float3(0.23, 0.15, 0.42), float3(0.86, 0.85, 1.0), light), smoothstep(0.0, 110.0, top - place.y) * 0.42 * (1.0 - n * 0.45));
                    color = mix(color, rock, 1.0 - smoothstep(-1.0, 1.0, place.y - top));
                }
            }
            return color;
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
        // Dunes at dusk, drifting past under the first stars.
        static float3 desert(float2 place, float2 size, float t, float light) {
            float up = place.y / size.y;
            float2 p = centered(place, size);
            float3 dusk = mix(float3(0.86, 0.30, 0.09), float3(0.30, 0.075, 0.13), smoothstep(0.30, 0.56, up));
            dusk = mix(dusk, float3(0.040, 0.018, 0.075), smoothstep(0.46, 0.92, up));
            float3 day = mix(float3(1.0, 0.84, 0.68), float3(1.0, 0.965, 0.93), smoothstep(0.25, 0.8, up));
            float3 color = mix(dusk, day, light);
            float2 cell = floor(place / 21.0);
            float h = hash(cell);
            float d = length((fract(place / 21.0) - 0.5 - 0.7 * (float2(hash(cell + 3.0), hash(cell + 6.0)) - 0.5)) * 21.0);
            color += step(0.72, h) * exp(-d * d * 1.3) * smoothstep(0.55, 0.85, up) * (0.6 + 0.4 * sin(t * (0.6 + h) + h * 40.0)) * (1.0 - light) * 0.8;
            float2 sun = place - size * float2(0.66, 0.445);
            float away = length(sun);
            color += mix(float3(1.0, 0.46, 0.14), float3(0.20, 0.05, -0.08), light) * (exp(-away / 46.0) * 0.50 + exp(-away * away / 30000.0) * 0.22);
            color = mix(color, mix(mix(float3(1.0, 0.56, 0.24), float3(1.0, 0.84, 0.52), smoothstep(-34.0, 34.0, sun.y)), float3(1.0, 0.76, 0.48), light), 1.0 - smoothstep(37.0, 39.0, away));
            // Thin clouds, lit from below.
            float streak = smoothstep(0.50, 0.80, cloud(p * float2(1.3, 9.0) + float2(t * 0.015, 3.0))) * smoothstep(0.36, 0.46, up) * smoothstep(0.80, 0.52, up);
            color = mix(color, mix(float3(1.0, 0.42, 0.22), float3(1.0, 0.92, 0.86), light), streak * 0.38);
            for (int i = 0; i < 4; i++) {
                float n = float(i);
                float wide = 430.0 - n * 40.0;
                float x = place.x + t * (0.8 + n * 1.5) + n * 187.0;
                // A dune climbs slowly on one side and falls sharply on the other.
                float bend = 0.5 + 0.38 * sin(x / wide * 3.4 + n * 2.0) + 0.12 * sin(x / wide * 7.1 + n);
                float steep = 0.38 * 3.4 * cos(x / wide * 3.4 + n * 2.0) + 0.12 * 7.1 * cos(x / wide * 7.1 + n);
                float tall = size.y * (0.085 + n * 0.012);
                float top = size.y * (0.335 - n * 0.092) + bend * tall;
                float down = top - place.y;
                // The crest runs down the face of the dune, with light on one side and shade on the other.
                float crest = smoothstep(-1.5, 1.7, steep + 0.9 * sin(down * 0.016 + x * 0.006 + n) - down * 0.012);
                float3 shade = mix(float3(0.300, 0.085, 0.060), float3(0.050, 0.014, 0.030), n / 3.0);
                float3 lit = mix(float3(0.900, 0.370, 0.130), float3(0.420, 0.130, 0.055), n / 3.0);
                float3 sand = mix(shade, lit, crest * exp(-down / (105.0 + 20.0 * n)));
                float3 pale = mix(mix(float3(0.90, 0.66, 0.46), float3(0.80, 0.50, 0.30), n / 3.0), mix(float3(1.0, 0.87, 0.70), float3(0.97, 0.74, 0.52), n / 3.0), crest);
                sand = mix(sand, pale, light);
                float waves = sin(down * (0.50 - n * 0.06) + noise(float2(x * 0.02, n)) * 9.0 + x * 0.03) * noise(float2(x * 0.012, down * 0.03 + n));
                sand += waves * exp(-down / 90.0) * mix(0.022, 0.014, light) * (0.3 + crest);
                color = mix(color, sand, smoothstep(-1.0, 1.0, down));
            }
            return color;
        }
        """

    private static let fireflies = """
        // A misty forest under the moon, with fireflies.
        static float3 fireflies(float2 place, float2 size, float t, float light) {
            float up = place.y / size.y;
            float2 p = centered(place, size);
            float2 moon = place - size * float2(0.30, 0.80);
            float away = length(moon);
            float3 color = mix(mix(float3(0.085, 0.225, 0.135), float3(0.006, 0.040, 0.040), smoothstep(0.30, 0.95, up)),
                               mix(float3(0.84, 0.94, 0.80), float3(0.965, 0.99, 0.95), up), light);
            color += mix(float3(0.46, 0.68, 0.40), float3(0.06, 0.04, 0.02), light) * (exp(-away / 55.0) * 0.42 + exp(-away / 190.0) * 0.20);
            color = mix(color, mix(float3(0.96, 1.0, 0.86), float3(1.0), light) * (0.90 + 0.10 * cloud(place / 12.0)), 1.0 - smoothstep(25.0, 27.0, away));
            float mist = cloud(p * float2(1.0, 2.6) + float2(t * 0.022, 0.0));
            // From the nearest row to the farthest, stopping where nothing shows through any more.
            float3 trees = float3(0.0);
            float open = 1.0;
            for (int i = 4; i >= 0 && open > 0.01; i--) {
                float n = float(i);
                float near = n / 4.0;
                float width = 25.0 + n * n * 5.6;
                float ground = size.y * (0.50 - n * 0.125) + hills(place.x + n * 131.0, n * 3.0 + 2.0, 380.0);
                float tall = size.y * (0.075 + n * 0.030);
                if (place.y > ground + tall * 1.16) continue;
                float2 found = firs(place + float2(n * 37.0 + t * near * 0.7, 0.0), width, ground, tall, n * 11.0 + 3.0);
                float cover = max(found.x, 1.0 - smoothstep(-1.0, 1.0, place.y - ground));
                float3 tree = mix(mix(float3(0.078, 0.205, 0.125), float3(0.004, 0.026, 0.018), pow(near, 0.75)),
                                  mix(float3(0.76, 0.88, 0.72), float3(0.36, 0.56, 0.36), near), light);
                tree += smoothstep(0.7, 1.0, found.y) * found.x * mix(0.030, 0.02, near);
                // Mist gathers at the foot of each row.
                float3 haze = mix(mix(float3(0.150, 0.315, 0.205), float3(0.045, 0.125, 0.080), near), mix(float3(0.93, 0.98, 0.90), float3(0.80, 0.90, 0.76), near), light);
                tree = mix(tree, haze, smoothstep(size.y * 0.085, -20.0, place.y - ground) * (0.35 + 0.65 * mist) * (0.90 - 0.45 * near));
                trees += tree * cover * open;
                open *= 1.0 - cover;
            }
            color = trees + color * open;
            // Moonlight falling between the trees.
            float turn = atan2(moon.x, -moon.y);
            float shaft = smoothstep(0.35, 0.95, noise(float2(turn * 9.0 + 3.0, t * 0.05)) * 0.6 + noise(float2(turn * 21.0, 7.0 - t * 0.04)) * 0.4) * exp(-away / 300.0) * smoothstep(40.0, 240.0, away) * smoothstep(0.0, 140.0, -moon.y);
            color += float3(0.30, 0.46, 0.24) * shaft * 0.26 * (1.0 - light);
            return wander(color, mix(float3(0.90, 1.0, 0.42), float3(0.80, 0.70, 0.05), light), place, size, t, 0.52);
        }
        """

    private static let kuwait = """
        // One of the Kuwait Towers: a spire, with a ball or two on it.
        static void tower(float2 q, float tall, float2 ball, float2 small, float t, float light, thread float3 &color) {
            float up = q.y / tall;
            float half_ = 1.0 + 6.0 * pow(max(1.0 - up, 0.0), 2.2) + 1.6 * (1.0 - up);
            float3 stone = mix(float3(0.62, 0.70, 0.78), float3(0.72, 0.78, 0.84), light) * (0.62 + 0.38 * smoothstep(-half_, half_, q.x));
            color = mix(color, stone, (1.0 - smoothstep(half_ - 0.7, half_ + 0.7, abs(q.x))) * step(up, 1.0) * step(0.0, up));
            for (int i = 0; i < 2; i++) {
                float2 b = i == 0 ? ball : small;
                if (b.y <= 0.0) continue;
                float2 r = q - float2(0.0, b.x * tall);
                float d = length(r) / b.y;
                float inside = 1.0 - smoothstep(1.0 - 1.2 / b.y, 1.0 + 0.4 / b.y, d);
                // Covered in blue, green and grey sequins.
                float2 tile = floor(float2(asin(clamp(r.x / b.y / max(sqrt(1.0 - min(r.y * r.y / b.y / b.y, 0.99)), 0.1), -1.0, 1.0)) * 7.0, r.y / b.y * 7.0));
                float h = hash(tile + 5.0);
                float3 sequin = mix(mix(float3(0.05, 0.42, 0.62), float3(0.08, 0.62, 0.60), step(0.45, h)), float3(0.55, 0.72, 0.84), step(0.82, h));
                sequin *= 0.62 + 0.55 * smoothstep(-1.0, 0.8, (r.y - r.x * 0.6) / b.y) + 0.20 * sin(t * (0.6 + h) + h * 30.0);
                sequin = mix(sequin, float3(1.0, 0.86, 0.56), step(abs(r.y / b.y + 0.10), 0.075) * 0.9);
                color += float3(0.05, 0.42, 0.55) * exp(-max(d - 1.0, 0.0) * 2.6) * (1.0 - inside) * 0.34 * (1.0 - light);
                color = mix(color, mix(sequin, sequin * 0.8 + 0.25, light), inside);
            }
        }

        // Everything that stands on the shore. The height is counted from the water.
        static float3 shore(float2 place, float2 size, float t, float light, float3 color) {
            float far = size.y * 0.155;
            for (int i = 0; i < 2; i++) {
                float n = float(i);
                float wide = 19.0 + n * 11.0;
                float x = place.x + n * 7.0;
                float id = floor(x / wide);
                float h = hash(float2(id, n + 3.0));
                float across = size.x > 0.0 ? place.x / size.x : 0.0;
                // Tallest downtown, on the right.
                float town = 0.22 + 0.95 * exp(-pow((across - 0.80) * 3.4, 2.0)) + 0.25 * exp(-pow((across - 0.02) * 6.0, 2.0));
                float top = far * (0.20 + 0.95 * h * h) * town * (1.35 - n * 0.55);
                float inset = 1.0 + 2.0 * hash(float2(id, n + 9.0));
                float2 f = float2(fract(x / wide) * wide, place.y);
                // Some roofs slope.
                float roof = top + (hash(float2(id, n + 5.0)) > 0.62 ? (f.x / wide - 0.5) * 16.0 : 0.0);
                float cover = step(inset, f.x) * step(f.x, wide - inset) * (1.0 - smoothstep(-0.7, 0.7, place.y - roof));
                float3 wall = mix(mix(float3(0.055, 0.095, 0.185), float3(0.022, 0.040, 0.092), n), mix(float3(0.66, 0.76, 0.86), float3(0.50, 0.62, 0.76), n), light);
                float2 pane = floor(float2(f.x / 3.4, place.y / 5.0));
                float2 within = fract(float2(f.x / 3.4, place.y / 5.0));
                float w = hash(pane + id * 13.0 + n);
                float lamp = step(0.60, w) * step(0.25, within.x) * step(0.30, within.y) * step(3.0, place.y) * step(place.y, roof - 4.0);
                float beat = 0.75 + 0.25 * sin(t * 0.25 * (1.0 + w) + w * 60.0);
                wall = mix(wall, mix(mix(float3(1.0, 0.74, 0.40), float3(0.62, 0.86, 1.0), step(0.88, w)), float3(0.93, 0.97, 1.0), light), lamp * beat * mix(0.80, 0.55, light));
                color = mix(color, wall, cover);
            }
            float unit = size.y * 0.30;
            float middle = size.x * 0.36;
            tower(place - float2(middle + unit * 0.42, 0.0), unit * 0.60, float2(0.0), float2(0.0), t, light, color);
            tower(place - float2(middle - unit * 0.30, 0.0), unit * 0.78, float2(0.60, unit * 0.076), float2(0.0), t, light, color);
            tower(place - float2(middle, 0.0), unit, float2(0.44, unit * 0.100), float2(0.70, unit * 0.056), t, light, color);
            // The road along the sea.
            float lampAt = fract(place.x / 23.0) * 23.0 - 11.5;
            color += float3(1.0, 0.62, 0.26) * exp(-(lampAt * lampAt + (place.y - 4.0) * (place.y - 4.0)) / 7.0) * mix(0.9, 0.25, light);
            return color;
        }

        // Kuwait City across the bay, after sunset.
        static float3 kuwait(float2 place, float2 size, float t, float light) {
            float water = size.y * 0.225;
            float2 q = place;
            float below = step(place.y, water);
            if (below > 0.0) {
                float deep = water - place.y;
                q.x += sin(deep * 0.55 - t * 1.1 + noise(float2(place.x * 0.03, deep * 0.12 - t * 0.3)) * 5.0) * (0.6 + deep * 0.040);
                q.y = water + deep * 1.12 + sin(deep * 0.9 - t * 0.9) * 1.4;
            }
            float up = (q.y - water) / (size.y - water);
            float2 p = centered(q, size);
            float3 night = mix(float3(0.62, 0.27, 0.27), float3(0.150, 0.125, 0.330), smoothstep(0.0, 0.24, up));
            night = mix(night, float3(0.012, 0.028, 0.092), smoothstep(0.14, 0.78, up));
            float3 day = mix(float3(1.0, 0.89, 0.80), float3(0.80, 0.91, 0.99), smoothstep(0.0, 0.6, up));
            float3 color = mix(night, day, light);
            float haze = smoothstep(0.46, 0.80, cloud(p * float2(1.1, 6.0) + float2(t * 0.012, 1.0))) * smoothstep(0.02, 0.18, up) * smoothstep(0.75, 0.3, up);
            color = mix(color, mix(float3(0.62, 0.27, 0.36), float3(1.0), light), haze * mix(0.30, 0.6, light));
            float2 cell = floor(q / 24.0);
            float h = hash(cell);
            float d = length((fract(q / 24.0) - 0.5 - 0.7 * (float2(hash(cell + 3.0), hash(cell + 6.0)) - 0.5)) * 24.0);
            color += step(0.62, h) * exp(-d * d * 1.2) * smoothstep(0.35, 0.7, up) * (0.6 + 0.4 * sin(t * (0.6 + h) + h * 40.0)) * (1.0 - light) * 0.85;
            color = shore(float2(q.x, q.y - water), size, t, light, color);
            if (below > 0.0) {
                float deep = (water - place.y) / water;
                float3 sea = mix(float3(0.010, 0.030, 0.080), float3(0.56, 0.75, 0.86), light);
                color = mix(color * mix(0.72, 0.90, light), sea, 0.18 + 0.62 * deep);
                float glint = smoothstep(0.80, 0.97, noise(float2(place.x * 0.05 + t * 0.12, (water - place.y) * 0.42 - t * 0.35)));
                color += mix(float3(0.45, 0.42, 0.55), float3(0.25), light) * glint * 0.20 * (1.0 - deep * 0.6);
            }
            return color;
        }
        """

    private static let rain = """
        // City lights at night, out of focus.
        static float3 street(float2 place, float2 size, float t, float light) {
            float up = place.y / size.y;
            float3 color = mix(mix(float3(0.115, 0.120, 0.165), float3(0.022, 0.042, 0.078), smoothstep(0.0, 0.85, up)),
                               mix(float3(0.80, 0.86, 0.91), float3(0.92, 0.95, 0.97), up), light);
            for (int i = 0; i < 18; i++) {
                float n = float(i);
                float a = hash(float2(n, 31.0)), b = hash(float2(n, 32.0)), c = hash(float2(n, 33.0));
                float2 at = size * float2(a, 0.02 + 0.60 * b * b) + float2(sin(t * 0.05 + n * 2.0) * 16.0, 0.0);
                float r = 20.0 + 34.0 * c;
                float d = length(place - at);
                if (d > r * 5.5) continue;
                float disc = smoothstep(r * 1.16, r * 0.80, d) * (0.72 + 0.28 * smoothstep(r * 0.4, r * 0.9, d));
                float3 tint = c < 0.42 ? float3(1.0, 0.60, 0.26) : (a < 0.35 ? float3(0.95, 0.24, 0.24) : (b < 0.5 ? float3(0.26, 0.72, 0.86) : float3(0.98, 0.84, 0.62)));
                color = mix(color, mix(tint, tint * 0.6 + 0.42, light), disc * mix(0.36, 0.34, light) * (0.8 + 0.2 * sin(t * 0.4 + n * 3.0)));
                color += tint * (exp(-d / (r * 1.9)) - 0.055) * 0.079 * (1.0 - light);
            }
            return color;
        }

        // Drops on the glass. How far each point bends what is behind it, and how much of it is water.
        static float3 drops(float2 place, float t) {
            float3 found = float3(0.0);
            // Small ones that stay a while.
            for (int i = 0; i < 2; i++) {
                float cell = 21.0 + float(i) * 17.0;
                float2 q = place / cell + float(i) * 5.3;
                float2 id = floor(q);
                float h = hash(id + float(i) * 3.0);
                float2 off = 0.5 + 0.55 * (float2(hash(id + 1.0), hash(id + 2.0)) - 0.5);
                float life = fract(h * 9.0 + t * (0.020 + 0.03 * h));
                float r = cell * (0.07 + 0.14 * h) * smoothstep(0.0, 0.12, life) * smoothstep(1.0, 0.7, life);
                float2 rel = (fract(q) - off) * cell;
                float d = length(rel * float2(1.0, 0.88));
                float inside = step(0.45, h) * smoothstep(r, r * 0.62, d);
                if (inside > found.z) found = float3(rel / max(r, 0.5), inside);
            }
            // Heavy ones that run down, and leave a trail.
            for (int i = 0; i < 2; i++) {
                float wide = 58.0 + float(i) * 34.0;
                float id = floor(place.x / wide);
                float h = hash(float2(id, float(i) + 11.0));
                float tall = 520.0 + 260.0 * h;
                float run = t * (17.0 + 20.0 * h) + h * 900.0;
                // It waits, then slides.
                run += sin(run * 0.05) * 13.0 + sin(run * 0.021) * 22.0;
                float y = fract((place.y + run) / tall) * tall;
                float turn = floor((place.y + run) / tall);
                float x = fract(place.x / wide) * wide - wide * (0.5 + 0.42 * (hash(float2(id, turn + 20.0)) - 0.5)) - sin(place.y * 0.045 + h * 9.0) * 3.2;
                float r = 4.6 + 3.4 * hash(float2(id, turn + 3.0));
                float2 rel = float2(x, y - 40.0);
                float d = length(rel * float2(1.0, rel.y > 0.0 ? 0.66 : 1.0));
                float inside = smoothstep(r, r * 0.70, d);
                if (inside > found.z) found = float3(rel / r, inside);
                float along = rel.y / (tall * 0.42);
                float path = step(0.0, rel.y) * smoothstep(1.0, 0.0, along);
                float line = path * smoothstep(r * 0.62, r * 0.25, abs(x)) * 0.50;
                float bead = length(float2(x, (fract(rel.y / 13.0) - 0.5) * 13.0));
                float left = path * smoothstep(r * 0.42, r * 0.22, bead) * step(0.35, hash(float2(floor(rel.y / 13.0) + turn * 7.0, id)));
                if (max(line, left) > found.z) found = float3(x / r * 1.4, 0.2, max(line, left));
            }
            return found;
        }

        // Rain on a window, with the city behind it.
        static float3 rain(float2 place, float2 size, float t, float light) {
            float3 water = drops(place, t);
            float3 color = street(place, size, t, light);
            if (water.z > 0.0) {
                // A drop shows the street upside down, brighter, with a dark rim and a spark.
                float3 seen = street(place - water.xy * float2(74.0, 96.0), size, t, light);
                float2 r = water.xy;
                float rim = smoothstep(0.35, 1.05, length(r));
                seen = seen * mix(1.55, 1.04, light) + mix(float3(0.035, 0.050, 0.070), float3(0.03), light);
                seen *= 1.0 - rim * mix(0.50, 0.22, light);
                seen += exp(-dot(r - float2(-0.32, 0.38), r - float2(-0.32, 0.38)) * 16.0) * 0.55;
                color = mix(color, seen, water.z);
            }
            // Rain still falling outside.
            float2 q = float2(place.x + place.y * 0.10, place.y * 0.050 + t * 21.0);
            float2 id = floor(float2(q.x / 5.0, q.y / 5.0 + hash(float2(floor(q.x / 5.0), 2.0)) * 40.0));
            float streak = step(0.955, hash(id)) * smoothstep(0.5, 0.0, abs(fract(q.x / 5.0) - 0.5) * 2.6);
            return color + mix(float3(0.42, 0.52, 0.62), float3(-0.25), light) * streak * 0.12;
        }
        """
}
