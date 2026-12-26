/// How each background is drawn, for the graphics chip.
///
/// Most are pictures, rendered from scenes built in 3D (see `Art` beside the app), brought to life here:
/// water that ripples, lights that flicker, snow that falls.
/// Built on the device, so building the app doesn't need Apple's separate Metal tools.
enum BackdropScenes {
    /// Everything needed to draw one background. Nil for the plain one.
    static func source(for backdrop: Backdrop) -> String? {
        let scene: String? = switch backdrop {
        case .aurora: aurora
        case .lights: lights
        case .kuwait: kuwait
        case .christmas: christmas
        case .stars: stars
        case .rain: rain
        case .ocean: ocean
        case .desert: desert
        case .fireflies: fireflies
        case .rose: rose
        case .plain: nil
        }
        guard let scene else { return nil }
        let more = backdrop.isPicture ? ", photo" : backdrop == .aurora ? ", in.tint.rgb" : ""
        let end = finish
            .replacing("PHOTO", with: backdrop.isPicture ? ", texture2d<float> photo [[texture(0)]]" : "")
            .replacing("SCENE", with: "\(backdrop.rawValue)(place, in.size, in.time, in.light\(more))")
        return [start, tools, backdrop.isPicture ? pictures : "", scene, end].joined(separator: "\n\n")
    }

    private static let start = """
        #include <metal_stdlib>
        using namespace metal;

        struct Inputs { float2 size; float time; float strength; float light; float scale; float4 tint; };

        vertex float4 corner(uint id [[vertex_id]]) {
            return float4(id == 1 ? 3.0 : -1.0, id == 2 ? 3.0 : -1.0, 0.0, 1.0);
        }
        """

    private static let finish = """
        fragment float4 paint(float4 position [[position]], constant Inputs &in [[buffer(0)]]PHOTO) {
            // In points, counted from the bottom.
            float2 place = float2(position.x * in.scale, in.size.y - position.y * in.scale);
            float3 color = mix(float3(in.light), SCENE, in.strength);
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

    private static let pictures = """
        // Pictures are three wide and four tall. They fill the screen, and drift a little.
        // What doesn't fit is cut off on both sides, or more on one side if the scene aims elsewhere.
        static float2 framed(float2 place, float2 size, float t, float aim) {
            float wide = max(size.x, size.y * 0.75) * 1.05;
            float2 q = (place - 0.5 * size) / float2(wide, wide / 0.75);
            q += float2(sin(t * 0.031), cos(t * 0.023)) * float2(0.020, 0.012);
            q.x += aim * (1.0 - size.x / wide);
            return float2(0.5 + q.x, 0.5 - q.y);
        }

        static float3 look(texture2d<float> photo, float2 uv) {
            constexpr sampler smooth(filter::linear, mip_filter::linear, address::mirrored_repeat);
            return photo.sample(smooth, uv).rgb;
        }

        // Moves part of a picture along without it ever running out: two copies take turns.
        static float3 flow(texture2d<float> photo, float2 uv, float2 way, float t) {
            float a = fract(t), b = fract(t + 0.5);
            return mix(look(photo, uv - way * (a - 0.5)), look(photo, uv - way * (b - 0.5)), abs(a - 0.5) * 2.0);
        }

        static float bright(float3 color) {
            return dot(color, float3(0.30, 0.59, 0.11));
        }

        // Still water: what it mirrors sways, more so the nearer it is. The shore is at zero, the near edge at one.
        static float2 ripple(float2 uv, float near, float t) {
            float rows = 1.0 / (0.02 + near * 0.30);
            float a = noise(float2(uv.x * 14.0 + t * 0.10, near * rows * 34.0 - t * 0.55)) - 0.5;
            float b = noise(float2(uv.x * 30.0 - t * 0.14, near * rows * 60.0 - t * 0.80)) - 0.5;
            return float2(a * 0.7 + b * 0.3, (a - b) * 0.5) * float2(0.012, 0.009) * smoothstep(0.0, 0.06, near) * (0.35 + near);
        }
        """

    private static let aurora = """
        // Bands of silk in the color that was chosen.
        static float3 aurora(float2 place, float2 size, float t, float light, float3 tint) {
            float amount = glow(centered(place, size), t);
            return mix(tint * amount, mix(float3(1.0), tint, amount * 0.32), light);
        }
        """

    private static let lights = """
        // Curtains of light hanging in a dark sky. Only pine green and black.
        static float3 lights(float2 place, float2 size, float t, float light) {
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

    private static let kuwait = """
        // Kuwait City across the bay. The water moves, the clouds pass, and the windows flicker.
        static float3 kuwait(float2 place, float2 size, float t, float light, texture2d<float> photo) {
            float2 uv = framed(place, size, t, -0.17);
            float shore = 0.632;
            if (uv.y > shore) {
                float near = (uv.y - shore) / (1.0 - shore);
                float2 sway = ripple(uv, near, t);
                // Never reaches over the shore.
                sway.y = max(sway.y, shore + 0.002 - uv.y);
                return look(photo, uv + sway);
            }
            float sky = smoothstep(0.44, 0.24, uv.y);
            float3 color = mix(look(photo, uv), flow(photo, uv, float2(0.022, 0.0), t * 0.016), sky);
            float lamp = smoothstep(0.55, 0.85, bright(color)) * smoothstep(0.47, 0.52, uv.y) * (1.0 - light);
            float beat = noise(float2(hash(floor(uv * 420.0)) * 90.0, t * 0.7));
            return color * (1.0 - lamp * 0.45 * smoothstep(0.55, 0.9, beat));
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

        // A cabin in the woods. Snow falls, the lights on the trees twinkle, and the fire flickers.
        static float3 christmas(float2 place, float2 size, float t, float light, texture2d<float> photo) {
            float2 uv = framed(place, size, t, 0.0);
            float3 color = look(photo, uv);
            float warm = smoothstep(0.10, 0.45, color.r - color.b) * smoothstep(0.35, 0.80, max(color.r, color.g));
            float beat = noise(float2(hash(floor(uv * 150.0)) * 70.0, t * 1.1));
            float fire = noise(float2(t * 1.7, 4.0)) * 0.5 + noise(float2(t * 4.1, 9.0)) * 0.5;
            color *= 1.0 + warm * ((beat - 0.5) * 0.55 + (fire - 0.5) * 0.16) * mix(1.0, 0.5, light);
            return mix(color, mix(float3(0.90, 0.96, 1.0), float3(1.0), light), snow(place, t) * mix(0.75, 0.95, light));
        }
        """

    private static let stars = """
        // The Milky Way over a lake. The stars twinkle, and now and then one falls.
        static float3 stars(float2 place, float2 size, float t, float light, texture2d<float> photo) {
            float2 uv = framed(place, size, t, 0.0);
            float shore = 0.655;
            if (uv.y > shore) {
                float near = (uv.y - shore) / (1.0 - shore);
                return look(photo, uv + ripple(uv, near, t * 0.8) * 0.8);
            }
            float3 color = look(photo, uv);
            if (light > 0.5) return color;
            float sky = smoothstep(0.46, 0.34, uv.y);
            float around = bright(look(photo, uv + float2(0.0035, 0.0))) + bright(look(photo, uv - float2(0.0035, 0.0)));
            float point = smoothstep(0.05, 0.25, bright(color) - around * 0.5) * sky;
            float beat = noise(float2(hash(floor(uv * float2(150.0, 200.0))) * 80.0, t * 1.3));
            color *= 1.0 + point * (beat - 0.45) * 1.5;
            float turn = floor(t / 13.0);
            float go = fract(t / 13.0) * 13.0;
            float2 from = size * float2(0.40 + 0.6 * hash(float2(turn, 1.0)), 0.74 + 0.24 * hash(float2(turn, 2.0)));
            float2 way = normalize(float2(-1.0, -0.42));
            float2 rel = place - from - way * go * 360.0;
            float along = dot(rel, way), aside = dot(rel, float2(-way.y, way.x));
            float trail = exp(-aside * aside * 1.6) * smoothstep(-130.0, 0.0, along) * step(along, 0.0) * smoothstep(1.2, 0.4, go);
            return mix(color, float3(0.95, 0.97, 1.0), trail * 0.85 * sky);
        }
        """

    private static let rain = """
        // Drops that wait on the glass, then run down it and leave a trail. How each point bends what is behind it, and how much of it is water.
        static float3 drops(float2 place, float t) {
            float3 found = float3(0.0);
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

        // Rain on a window, with the lights of the city behind it.
        static float3 rain(float2 place, float2 size, float t, float light, texture2d<float> photo) {
            float2 uv = framed(place, size, t, 0.0);
            float3 color = look(photo, uv);
            float3 water = drops(place, t);
            if (water.z > 0.0) {
                // A drop shows the street upside down, with a dark rim and a spark.
                float2 r = water.xy;
                float3 seen = look(photo, float2(uv.x - r.x * 0.11, uv.y + r.y * 0.09 + 0.05));
                float rim = smoothstep(0.35, 1.05, length(r));
                seen = seen * mix(1.35, 1.03, light) * (1.0 - rim * mix(0.50, 0.24, light)) + mix(0.02, 0.0, light);
                float2 s = r - float2(-0.32, 0.38);
                seen += exp(-dot(s, s) * 16.0) * mix(0.35, 0.45, light);
                color = mix(color, seen, water.z);
            }
            return color;
        }
        """

    private static let ocean = """
        // The open sea in the last light. The swell rolls towards you and the clouds pass over.
        static float3 ocean(float2 place, float2 size, float t, float light, texture2d<float> photo) {
            float2 uv = framed(place, size, t, 0.0);
            float edge = 0.489;
            if (uv.y < edge) return flow(photo, uv, float2(0.024, 0.0), t * 0.018);
            float near = (uv.y - edge) / (1.0 - edge);
            float deep = smoothstep(0.0, 0.08, near);
            float2 heave = float2(noise(float2(uv.x * 5.0 / (0.15 + near), t * 0.30)) - 0.5, noise(float2(uv.x * 4.0 / (0.15 + near) + 9.0, near * 9.0 / (0.12 + near) - t * 0.42)) - 0.5);
            float2 q = uv + heave * float2(0.010, 0.020) * deep * (0.15 + near);
            q.y = max(q.y, edge + 0.002);
            return flow(photo, q, float2(0.004, 0.030) * deep * (0.05 + near), t * 0.11);
        }
        """

    private static let desert = """
        // Dunes at dusk. Sand blows low over them, and the air shimmers around the sun.
        static float3 desert(float2 place, float2 size, float t, float light, texture2d<float> photo) {
            float2 uv = framed(place, size, t, 0.0);
            float edge = 0.455;
            float heat = exp(-pow((uv.y - edge) * 24.0, 2.0));
            float2 q = uv + float2(noise(float2(uv.x * 40.0, uv.y * 120.0 + t * 1.2)) - 0.5, 0.0) * heat * 0.0035;
            float3 color = look(photo, q);
            float near = clamp((uv.y - edge) / (1.0 - edge), 0.0, 1.0);
            float2 wind = float2(uv.x * 3.0 / (0.25 + near) - t * 0.16, near * 16.0 / (0.25 + near) + uv.x * 1.2);
            float sand = smoothstep(0.52, 0.86, cloud(wind) * 0.7 + noise(wind * float2(3.0, 5.0)) * 0.3) * smoothstep(0.0, 0.05, near) * smoothstep(1.0, 0.25, near);
            color += mix(float3(0.62, 0.27, 0.10), float3(0.55, 0.42, 0.28), light) * sand * mix(0.24, 0.20, light);
            float2 sun = (uv - float2(0.664, 0.435)) * float2(0.75, 1.0);
            return color * (1.0 + 0.10 * sin(t * 0.35) * exp(-dot(sun, sun) * 26.0));
        }
        """

    private static let fireflies = """
        // A few lights that wander, each at its own pace.
        static float3 wander(float3 color, float3 warm, float2 place, float2 size, float t, float top) {
            if (place.y > size.y * (0.05 + top) + 112.0) return color;
            for (int i = 0; i < 10; i++) {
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

        // A path through a misty forest, with fireflies.
        static float3 fireflies(float2 place, float2 size, float t, float light, texture2d<float> photo) {
            float2 uv = framed(place, size, t, 0.0);
            float3 color = look(photo, uv);
            // Mist passes between the trees, where the light already is.
            float2 q = uv * float2(2.6, 5.5) - float2(t * 0.030, t * 0.006);
            float low = smoothstep(0.30, 0.55, uv.y) * smoothstep(0.98, 0.62, uv.y);
            float mist = cloud(q);
            if (low > 0.0) mist = mix(mist, cloud(q * 2.1 + float2(t * 0.02, 3.0)), 0.35 * low);
            float3 haze = mix(float3(0.26, 0.38, 0.32), float3(0.93, 0.95, 0.88), light);
            color = mix(color, haze, smoothstep(0.42, 0.82, mist) * low * mix(0.42, 0.45, light));
            color *= 1.0 + (mist - 0.5) * 0.22 * smoothstep(0.55, 0.30, uv.y);
            return light > 0.5 ? color : wander(color, float3(0.95, 1.0, 0.50), place, size, t, 0.46);
        }
        """

    private static let rose = """
        // Roses in the dark. They stir in a light breeze, and dust glints around them.
        static float3 rose(float2 place, float2 size, float t, float light, texture2d<float> photo) {
            float2 uv = framed(place, size, t, 0.0);
            float stir = smoothstep(1.05, 0.45, uv.y) * smoothstep(0.30, 0.55, uv.y);
            float2 q = uv + float2(sin(t * 0.42 + uv.y * 5.0 + uv.x * 2.0), 0.5 * sin(t * 0.33 + uv.x * 6.0)) * 0.0042 * stir;
            float3 color = look(photo, q);
            // Light passes slowly across the petals.
            float sweep = noise(float2(uv.x * 1.6 + uv.y * 1.1 - t * 0.10, t * 0.05));
            color *= 1.0 + (sweep - 0.45) * mix(0.55, 0.14, light);
            for (int i = 0; i < 9; i++) {
                float n = float(i);
                float a = hash(float2(n, 1.0)), b = hash(float2(n, 2.0)), c = hash(float2(n, 3.0));
                float2 at = size * float2(a, fract(b + t * (0.004 + 0.006 * c))) + float2(sin(t * (0.12 + 0.1 * c) + n * 2.0) * 34.0, 0.0);
                float r = 1.2 + 7.0 * c * c * c;
                float d = length(place - at);
                if (d > r + 4.0) continue;
                float beat = 0.35 + 0.65 * smoothstep(-0.3, 0.9, sin(t * (0.3 + 0.4 * a) + n * 4.0));
                color += mix(float3(1.0, 0.62, 0.55), float3(0.35, 0.30, 0.30), light) * smoothstep(r + 1.0, r * 0.4, d) * beat * mix(0.55, 0.10, smoothstep(1.0, 6.0, r));
            }
            return color;
        }
        """
}
