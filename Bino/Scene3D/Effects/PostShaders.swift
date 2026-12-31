enum PostShaders {
    static let source = """
    #include <metal_stdlib>
    using namespace metal;

    struct Settings { float4x4 cameraToWorld; float4 lens; float4 sun; float4 sky; float4 ground; float4 glow; float4 look; float4 roads; float4 haze; float4 sunHaze; float4 look2; float4 sunPlace; float4 weather; float4 pane; };
    struct Corner { float4 position [[position]]; float2 uv; };

    vertex Corner cover(uint id [[vertex_id]]) {
        float2 uv = float2((id << 1) & 2, id & 2);
        return { float4(uv.x * 2 - 1, 1 - uv.y * 2, 0, 1), uv };
    }

    constexpr sampler smooth(filter::linear, address::clamp_to_edge);
    constant float skyDistance = 4500;

    static float3 encoded(float3 c, float linear) {
        return linear > 0.5 ? sign(c) * select(1.055 * pow(abs(c), 1 / 2.4) - 0.055, abs(c) * 12.92, abs(c) <= 0.0031308) : c;
    }

    static float3 decoded(float3 c, float linear) {
        return linear > 0.5 ? sign(c) * select(pow((abs(c) + 0.055) / 1.055, 2.4), abs(c) / 12.92, abs(c) <= 0.04045) : c;
    }

    // Metres in front of the camera.
    static float metres(float depth, constant Settings &s) {
        float below = depth + s.lens.z;
        return below > 1e-7 ? min(s.lens.w / below, 5000.0) : 5000.0;
    }

    static float3 viewPoint(float2 uv, float distance, constant Settings &s) {
        return float3((uv.x * 2 - 1) * s.lens.x, (1 - uv.y * 2) * s.lens.y, -1) * distance;
    }

    static float2 screenPoint(float3 p, constant Settings &s) {
        return float2(p.x / (s.lens.x * -p.z) * 0.5 + 0.5, 0.5 - p.y / (s.lens.y * -p.z) * 0.5);
    }

    static float dither(float2 p) { return fract(52.9829189 * fract(dot(p, float2(0.06711056, 0.00583715)))); }

    static float hash(float2 p) {
        float3 q = fract(float3(p.xyx) * 0.1031);
        q += dot(q, q.yzx + 33.33);
        return fract((q.x + q.y) * q.z);
    }

    static float noise(float2 p) {
        float2 i = floor(p), f = fract(p);
        f = f * f * (3 - 2 * f);
        return mix(mix(hash(i), hash(i + float2(1, 0)), f.x), mix(hash(i + float2(0, 1)), hash(i + float2(1, 1)), f.x), f.y);
    }

    fragment float distance(Corner in [[stage_in]], depth2d<float> depth [[texture(0)]], constant Settings &s [[buffer(0)]]) {
        return metres(depth.read(min(uint2(in.position.xy) * 2, uint2(depth.get_width() - 1, depth.get_height() - 1))), s);
    }

    static float at(texture2d<float> map, int2 p) {
        return map.read(uint2(clamp(p, int2(0), int2(map.get_width(), map.get_height()) - 1))).r;
    }

    // Normal in camera space from the closer neighbour on each side, so edges stay clean.
    static float3 normalAt(texture2d<float> map, int2 p, float2 texel, float centre, float3 point, constant Settings &s) {
        float2 uv = (float2(p) + 0.5) * texel;
        float l = at(map, p - int2(1, 0)), r = at(map, p + int2(1, 0)), t = at(map, p - int2(0, 1)), b = at(map, p + int2(0, 1));
        float3 dx = abs(l - centre) < abs(r - centre) ? point - viewPoint(uv - float2(texel.x, 0), l, s) : viewPoint(uv + float2(texel.x, 0), r, s) - point;
        float3 dy = abs(t - centre) < abs(b - centre) ? point - viewPoint(uv - float2(0, texel.y), t, s) : viewPoint(uv + float2(0, texel.y), b, s) - point;
        return normalize(cross(dy, dx));
    }

    // Red keeps ambient light that reaches the point, green keeps the sun after small contact shadows.
    fragment float2 shade(Corner in [[stage_in]], texture2d<float> map [[texture(0)]], constant Settings &s [[buffer(0)]]) {
        int2 pixel = int2(in.position.xy);
        float centre = at(map, pixel);
        if (centre > 700) return 1;
        float2 texel = 1 / float2(map.get_width(), map.get_height());
        float3 point = viewPoint(in.uv, centre, s), normal = normalAt(map, pixel, texel, centre, point, s);
        float turn = dither(in.position.xy) * 2 * M_PI_F;

        float reach = clamp(centre * 0.03, 0.35, 3.0), hidden = 0;
        float2 spread = reach / centre * float2(0.5 / s.lens.x, 0.5 / s.lens.y);
        const int count = 10;
        for (int i = 0; i < count; i++) {
            float share = (i + 0.5) / count, angle = turn + i * 2.399963;
            float2 uv = in.uv + float2(cos(angle), sin(angle)) * sqrt(share) * spread;
            float there = at(map, int2(uv / texel));
            float3 way = viewPoint(uv, there, s) - point;
            float length2 = dot(way, way);
            hidden += max(dot(way, normal) - centre * 0.0025, 0.0) / (length2 + 0.02 * reach * reach) * max(1 - length2 / (reach * reach * 4), 0.0);
        }
        float open = clamp(1 - hidden * reach * 1.9 / count, 0.0, 1.0);

        float sunlit = 1;
        if (s.ground.w > 0 && centre < 220) {
            float3 sun = normalize((transpose(s.cameraToWorld) * float4(s.sun.xyz, 0)).xyz);
            if (dot(sun, normal) > 0.05) {
                float length = clamp(centre * 0.018, 0.15, 1.6);
                for (int i = 1; i <= 8; i++) {
                    float3 p = point + normal * centre * 0.0015 + sun * length * (i - 0.7 * dither(in.position.yx)) / 8;
                    float2 uv = screenPoint(p, s);
                    if (any(uv < 0) || any(uv > 1)) break;
                    float gap = -p.z - at(map, int2(uv / texel));
                    if (gap > centre * 0.0012 && gap < length * 0.7) { sunlit = 0.45 + 0.4 * float(i) / 8; break; }
                }
            }
        }
        return float2(mix(open, 1.0, smoothstep(400.0, 700.0, centre)), sunlit);
    }

    fragment float2 softShade(
        Corner in [[stage_in]], texture2d<float> map [[texture(0)]], texture2d<float> shade [[texture(1)]], constant Settings &s [[buffer(0)]]
    ) {
        int2 pixel = int2(in.position.xy);
        float centre = at(map, pixel), weight = 0;
        float2 sum = 0;
        for (int y = -2; y < 2; y++) {
            for (int x = -2; x < 2; x++) {
                int2 p = clamp(pixel + int2(x, y), int2(0), int2(map.get_width(), map.get_height()) - 1);
                float w = max(1 - abs(map.read(uint2(p)).r - centre) / (centre * 0.03), 0.0) + 1e-4;
                sum += shade.read(uint2(p)).rg * w;
                weight += w;
            }
        }
        return sum / weight;
    }

    // Reflections on wet ground. Alpha tells how much of the ground itself stays visible.
    fragment float4 mirror(
        Corner in [[stage_in]], texture2d<float> map [[texture(0)]], texture2d<float> scene [[texture(1)]], constant Settings &s [[buffer(0)]]
    ) {
        int2 pixel = int2(in.position.xy);
        float centre = at(map, pixel);
        if (centre > 420) return float4(0, 0, 0, 1);
        float2 texel = 1 / float2(map.get_width(), map.get_height());
        float3 point = viewPoint(in.uv, centre, s);
        float3 world = (s.cameraToWorld * float4(point, 1)).xyz;
        if (world.y < -0.5 || world.y > 0.5) return float4(0, 0, 0, 1);
        float3 normal = (s.cameraToWorld * float4(normalAt(map, pixel, texel, centre, point, s), 0)).xyz;
        float flat = smoothstep(0.8, 0.95, normal.y);
        if (flat <= 0) return float4(0, 0, 0, 1);

        // Grass soaks the water up, asphalt and slabs keep it.
        float2 across = min(abs(world.zz - s.roads.xy), abs(world.xx - s.roads.zw));
        float grass = smoothstep(7.4, 7.7, min(across.x, across.y));
        float shape = noise(world.xz * 0.23) * 0.65 + noise(world.xz * 0.9 + 7) * 0.35;
        float puddle = smoothstep(0.56, 0.62, shape) * (1 - grass);
        float wet = s.ground.x * flat * (1 - 0.92 * grass);

        float2 rough = (float2(noise(world.xz * 9 + s.ground.y * 1.3), noise(world.zx * 9 - s.ground.y * 1.1)) - 0.5) * mix(0.10, 0.012, puddle);
        float3 up = normalize((transpose(s.cameraToWorld) * float4(rough.x, 1, rough.y, 0)).xyz);
        float3 eye = normalize(point), way = reflect(eye, up);
        if (s.look.y > 0 && centre < 90) {
            // Rings from drops.
            float2 spot = world.xz * 1.6, cell = floor(spot);
            float age = fract(s.ground.y * 0.9 + hash(cell)), away = length(fract(spot) - 0.5 - (hash(cell + 9) - 0.5) * 0.3);
            float ring = sin((away - age * 0.45) * 46) * smoothstep(0.09, 0.0, abs(away - age * 0.45)) * (1 - age);
            up = normalize(up + (transpose(s.cameraToWorld) * float4(ring * 0.07, 0, ring * 0.07, 0)).xyz * puddle * (1 - centre / 90));
        }
        float bounce = pow(1 - clamp(dot(-eye, up), 0.0, 1.0), 4.0);
        float strength = wet * mix(0.05 + 0.45 * bounce, 0.14 + 0.86 * bounce, puddle);

        float3 light = s.sky.rgb;
        float travel = centre * 0.012 * (0.6 + 0.8 * dither(in.position.xy)), step = travel;
        float3 before = point;
        for (int i = 0; i < 26; i++) {
            float3 p = point + way * travel;
            if (p.z > -0.1) break;
            float2 uv = screenPoint(p, s);
            if (any(uv < 0) || any(uv > 1)) break;
            float there = at(map, int2(uv / texel)), gap = -p.z - there;
            if (gap > 0 && gap < step * 1.6 + 0.3 && there < skyDistance) {
                float3 low = before, high = p;
                for (int k = 0; k < 4; k++) {
                    float3 middle = (low + high) / 2;
                    if (-middle.z > at(map, int2(screenPoint(middle, s) / texel))) high = middle; else low = middle;
                }
                uv = screenPoint(high, s);
                float2 side = smoothstep(0.0, 0.08, uv) * smoothstep(0.0, 0.08, 1 - uv);
                light = mix(light, encoded(scene.sample(smooth, uv).rgb, s.glow.z), side.x * side.y);
                break;
            }
            before = p;
            step *= 1.23;
            travel += step;
        }
        float fade = 1 - smoothstep(260.0, 420.0, centre);
        strength *= fade;
        float darker = 1 - wet * fade * mix(0.34, 0.48, puddle) * (1 - 0.6 * grass);
        return float4(light * strength, darker * (1 - strength));
    }

    fragment float4 bright(Corner in [[stage_in]], texture2d<float> scene [[texture(0)]], constant Settings &s [[buffer(0)]]) {
        float2 step = 1 / float2(scene.get_width(), scene.get_height());
        float3 sum = 0;
        for (int i = 0; i < 4; i++) {
            float2 shift = float2(i & 1 ? 1 : -1, i & 2 ? 1 : -1) * step;
            float3 c = encoded(scene.sample(smooth, in.uv + shift).rgb, s.glow.z);
            sum += min(c, 1.5) * smoothstep(s.glow.x, s.glow.x + 0.2, dot(c, float3(0.2126, 0.7152, 0.0722)));
        }
        return float4(sum / 4, 1);
    }

    // Edges are softened along their own direction, after Timothy Lottes' FXAA.
    static float4 picture(texture2d<float> scene, float2 uv, constant Settings &s) {
        float4 middle = scene.sample(smooth, uv);
        float3 c = encoded(middle.rgb, s.glow.z);
        if (s.look.x == 0) return float4(c, middle.a);
        float2 texel = 1 / float2(scene.get_width(), scene.get_height());
        const float3 weights = float3(0.299, 0.587, 0.114);
        float nw = dot(encoded(scene.sample(smooth, uv + float2(-1, -1) * texel).rgb, s.glow.z), weights);
        float ne = dot(encoded(scene.sample(smooth, uv + float2(1, -1) * texel).rgb, s.glow.z), weights);
        float sw = dot(encoded(scene.sample(smooth, uv + float2(-1, 1) * texel).rgb, s.glow.z), weights);
        float se = dot(encoded(scene.sample(smooth, uv + float2(1, 1) * texel).rgb, s.glow.z), weights);
        float m = dot(c, weights), low = min(m, min(min(nw, ne), min(sw, se))), high = max(m, max(max(nw, ne), max(sw, se)));
        if (high - low < max(0.04, high * 0.1)) return float4(c, middle.a);
        float2 way = float2((sw + se) - (nw + ne), (nw + sw) - (ne + se));
        float soften = max((nw + ne + sw + se) * 0.03125, 0.0078125);
        way = clamp(way / (min(abs(way.x), abs(way.y)) + soften), -8.0, 8.0) * texel;
        float3 a = 0.5 * (encoded(scene.sample(smooth, uv - way / 6).rgb, s.glow.z) + encoded(scene.sample(smooth, uv + way / 6).rgb, s.glow.z));
        float3 b = a * 0.5 + 0.25 * (encoded(scene.sample(smooth, uv - way / 2).rgb, s.glow.z) + encoded(scene.sample(smooth, uv + way / 2).rgb, s.glow.z));
        float level = dot(b, weights);
        return float4(level < low || level > high ? a : b, middle.a);
    }

    // Open sky between the pixel and the sun, seen on the screen.
    fragment float2 rays(Corner in [[stage_in]], texture2d<float> map [[texture(0)]], constant Settings &s [[buffer(0)]]) {
        float2 size = float2(map.get_width(), map.get_height()), way = s.sunPlace.xy - in.uv;
        way *= min(1.0, 0.75 / max(length(way), 1e-4));
        const int count = 32;
        float open = 0, total = 0, start = dither(in.position.xy);
        for (int i = 0; i < count; i++) {
            float share = (i + start) / count, weight = 1 - 0.6 * share;
            float2 uv = in.uv + way * share;
            bool inside = all(uv > 0) && all(uv < 1);
            open += (inside ? (at(map, int2(uv * size)) > skyDistance ? 1.0 : 0.0) : 0.5) * weight;
            total += weight;
        }
        return float2(open / total, 0);
    }

    // Three layers of falling streaks, the far ones are finer.
    static float streaks(float2 uv, float ratio, float time) {
        float sum = 0;
        for (int layer = 0; layer < 3; layer++) {
            float size = 1 + layer * 0.8;
            float2 p = float2((uv.x + uv.y * 0.05) * ratio * 34, uv.y * 2.6) * size + layer * 17.3;
            float column = floor(p.x), seed = hash(float2(column, layer));
            p.y -= time * (3.4 + seed * 1.4) + seed * 40;
            float2 cell = float2(p.x - column - 0.5, fract(p.y));
            float shown = step(0.62, hash(float2(column, floor(p.y) + layer * 31)));
            float across = smoothstep(0.055, 0.0, abs(cell.x + (seed - 0.5) * 0.7));
            float along = smoothstep(0.0, 0.16, cell.y) * smoothstep(0.24, 0.17, cell.y);
            sum += across * along * shown * (0.30 - layer * 0.06);
        }
        return sum;
    }

    // Four layers of soft flakes, the near ones are bigger and faster.
    static float flakes(float2 uv, float ratio, float time) {
        float sum = 0;
        for (int layer = 0; layer < 4; layer++) {
            float size = 7 + layer * 7;
            float2 p = float2(uv.x * ratio, uv.y) * size + layer * 11.7;
            p.y -= time * (1.9 - layer * 0.2);
            p.x += sin(time * 0.6 + layer + uv.y * 4) * 0.35;
            float2 cell = floor(p), spot = fract(p) - 0.5;
            float seed = hash(cell + layer * 19);
            spot += (float2(hash(cell + 3), hash(cell + 8)) - 0.5) * 0.6;
            float radius = mix(0.05, 0.12, hash(cell + 5));
            sum += step(0.45, seed) * smoothstep(radius, radius * 0.25, length(spot)) * (0.85 - layer * 0.12);
        }
        return min(sum, 1.0);
    }

    // Shift of the picture by drops that sit on a window or run down it. The z component is their gleam.
    static float3 drops(float2 p, float time) {
        float3 sum = 0;
        for (int layer = 0; layer < 2; layer++) {
            float size = layer == 0 ? 26 : 52;
            float2 q = p * size, cell = floor(q), spot = fract(q) - 0.5;
            float seed = hash(cell + layer * 7);
            spot += (float2(hash(cell + 2), hash(cell + 4)) - 0.5) * 0.5;
            spot.y *= 0.82;
            float radius = mix(0.10, 0.27, hash(cell + 6)), away = length(spot) / radius;
            if (seed > 0.42 && away < 1) sum += float3(spot / radius * (1 - away * away), smoothstep(0.35, 0.9, dot(normalize(spot + 1e-4), float2(-0.5, 0.86))) * away * away * (1 - away) * 3);
        }
        float2 lane = float2(p.x * 9, p.y);
        float column = floor(lane.x), seed = hash(float2(column, 3));
        float head = 1 - fract(time * (0.05 + seed * 0.09) + seed * 7), high = fract(p.y * 0.36 + seed);
        float across = (fract(lane.x) - 0.5 + 0.18 * sin(p.y * 11 + seed * 20)) / 0.13, above = high - head;
        if (seed > 0.45 && abs(across) < 1 && above > 0 && above < 0.22) sum += float3(across * (1 - across * across) * 0.8, 0, 0.12 * (1 - abs(across))) * (1 - above / 0.22);
        return sum;
    }

    fragment float4 shrink(Corner in [[stage_in]], texture2d<float> glow [[texture(0)]]) { return glow.sample(smooth, in.uv); }

    fragment float4 shrinkScene(Corner in [[stage_in]], texture2d<float> scene [[texture(0)]], constant Settings &s [[buffer(0)]]) {
        return float4(encoded(scene.sample(smooth, in.uv).rgb, s.glow.z), 1);
    }

    static float3 finish(float3 c, float2 uv, texture2d<float> glow, texture2d<float> wide, texture3d<float> lookup, constant Settings &s) {
        if (s.glow.y > 0) {
            float3 light = (glow.sample(smooth, uv).rgb + wide.sample(smooth, uv).rgb * 1.3) * s.glow.y;
            c = 1 - (1 - min(c, 1.0)) * exp(-light);
        }
        if (s.look2.x > 0) {
            float size = lookup.get_width();
            float3 graded = lookup.sample(smooth, saturate(c) * (size - 1) / size + 0.5 / size).rgb;
            c = graded + max(c - 1, 0.0);
        }
        if (s.look2.y > 0) {
            float2 p = (uv - 0.5) * float2(0.9, 1.1);
            c *= 1 - 0.2 * smoothstep(0.14, 0.66, dot(p, p));
        }
        return decoded(c, s.glow.w);
    }

    fragment float4 screen(
        Corner in [[stage_in]], texture2d<float> scene [[texture(0)]], texture2d<float> map [[texture(1)]], texture2d<float> shade [[texture(2)]],
        texture2d<float> mirror [[texture(3)]], texture2d<float> glow [[texture(4)]], depth2d<float> depth [[texture(5)]],
        texture2d<float> wide [[texture(6)]], texture2d<float> beams [[texture(7)]],
        texture2d<float> soft [[texture(8)]], texture3d<float> lookup [[texture(9)]], constant Settings &s [[buffer(0)]]
    ) {
        float centre = metres(depth.read(min(uint2(in.uv * float2(depth.get_width(), depth.get_height())), uint2(depth.get_width() - 1, depth.get_height() - 1))), s);
        float3 way = normalize((s.cameraToWorld * float4(viewPoint(in.uv, 1, s), 0)).xyz), eyes = s.cameraToWorld[3].xyz;
        float2 uv = in.uv;
        float gleam = 0;
        if (s.pane.w > 0) {
            float toWall = (s.pane.z - dot(eyes.xz, s.pane.xy)) / dot(way.xz, s.pane.xy), along = length(viewPoint(in.uv, 1, s));
            if (toWall > 0 && centre * along > toWall + 0.6) {
                float3 place = eyes + way * toWall;
                float3 drop = drops(float2(dot(place.xz, float2(s.pane.y, -s.pane.x)), place.y), s.ground.y) * smoothstep(9.0, 3.0, toWall);
                uv += float2(-drop.x, drop.y) * 0.03;
                gleam = drop.z;
            }
        }
        float4 source = picture(scene, uv, s);
        float3 c = source.rgb + gleam * 0.35 * s.haze.rgb;
        if (s.look2.w > 0) {
            float blurred = saturate(abs(centre - s.look2.z) / max(centre, 0.1) * 1.7 - 0.42) * s.look2.w;
            c = mix(c, soft.sample(smooth, in.uv).rgb, blurred);
        }
        bool shades = s.ground.z > 0 || s.ground.w > 0, mirrors = s.ground.x > 0;
        if (centre < skyDistance && (shades || mirrors)) {
            // Small textures are read with regard to depth, otherwise they leave halos around edges.
            float2 place = in.uv * float2(map.get_width(), map.get_height()) - 0.5, part = fract(place);
            int2 corner = int2(floor(place)), last = int2(map.get_width(), map.get_height()) - 1;
            float weight = 0;
            float2 light = 0;
            float4 water = 0;
            for (int i = 0; i < 4; i++) {
                int2 shift = int2(i & 1, i >> 1);
                uint2 p = uint2(clamp(corner + shift, int2(0), last));
                float2 near = mix(1 - part, part, float2(shift));
                float w = near.x * near.y / (0.002 + abs(map.read(p).r - centre) / centre) + 1e-5;
                if (shades) light += shade.read(p).rg * w;
                if (mirrors) water += mirror.read(p) * w;
                weight += w;
            }
            if (shades) {
                light /= weight;
                float bright = dot(c, float3(0.2126, 0.7152, 0.0722));
                c *= mix(1.0, light.x, s.ground.z * 0.8) * mix(1.0, light.y, s.ground.w * smoothstep(0.25, 0.6, bright));
            }
            if (mirrors) { water /= weight; c = c * water.a + water.rgb; }
        }
        if (s.weather.x > 0 && centre < 900) {
            // Everything that looks up is white, wheels keep the roads half clear.
            int2 pixel = int2(in.uv * float2(map.get_width(), map.get_height()));
            float near = at(map, pixel);
            float2 texel = 1 / float2(map.get_width(), map.get_height());
            float3 point = viewPoint((float2(pixel) + 0.5) * texel, near, s);
            float3 world = (s.cameraToWorld * float4(viewPoint(in.uv, centre, s), 1)).xyz;
            float up = dot((s.cameraToWorld * float4(normalAt(map, pixel, texel, near, point, s), 0)).xyz, float3(0, 1, 0));
            if (s.look.z == 0 || world.y < eyes.y - 2.4 || centre > 14) {
                float2 across = min(abs(world.zz - s.roads.xy), abs(world.xx - s.roads.zw));
                float road = world.y < 0.4 ? 1 - smoothstep(3.0, 3.8, min(across.x, across.y)) : 0;
                float lying = smoothstep(0.35, 0.8, up) * (0.86 + 0.14 * noise(world.xz * 1.7)) * (1 - 0.72 * road) * (abs(near - centre) < centre * 0.06 + 0.3 ? 1 : 0.4);
                float light = dot(c, float3(0.2126, 0.7152, 0.0722)), sky = dot(s.haze.w > 0 ? s.haze.rgb : s.sky.rgb, float3(0.33));
                float3 snow = float3(0.95, 0.98, 1.03) * max(sky * mix(0.72, 1.12, smoothstep(0.08, 0.5, light / max(sky, 0.1))), light);
                c = mix(c, snow, lying * s.weather.x);
            }
        }
        float toSun = max(dot(way, s.sun.xyz), 0.0);
        if (centre < skyDistance && s.haze.w > 0) {
            float high = s.cameraToWorld[3].y + way.y * centre;
            // Real fog starts at the doorstep, plain haze only far away.
            float fog = (1 - exp(-max(centre - mix(70.0, 14.0, smoothstep(0.004, 0.0055, s.haze.w)), 0.0) * s.haze.w)) * exp(-max(high, 0.0) / 420);
            c = mix(c, mix(s.haze.rgb, s.sunHaze.rgb, pow(toSun, 5.0) * 0.8), fog);
        }
        // The sky sinks into the fog as well.
        if (centre >= skyDistance) c = mix(c, s.haze.rgb, smoothstep(0.004, 0.0055, s.haze.w) * exp(-max(way.y, 0.0) * 2.2));
        if (s.sunHaze.w > 0) {
            float2 texel = 1 / float2(beams.get_width(), beams.get_height());
            float beam = 0;
            for (int i = 0; i < 4; i++) beam += beams.sample(smooth, in.uv + float2(i & 1 ? 1 : -1, i & 2 ? 1 : -1) * texel).r / 4;
            float3 light = s.sunHaze.rgb * beam * beam * (pow(toSun, 6.0) * 0.75 + 0.05) * s.sunHaze.w;
            c = 1 - (1 - min(c, 1.0)) * exp(-light);
        }
        if (s.look.y > 0 && (s.look.z == 0 || centre > 7)) {
            float light = dot(s.haze.w > 0 ? s.haze.rgb : s.sky.rgb, float3(0.33));
            c += streaks(in.uv, float(scene.get_width()) / scene.get_height(), s.ground.y) * s.look.y * (0.35 + 0.65 * light);
        }
        if (s.weather.y > 0 && (s.look.z == 0 || centre > 7)) {
            float light = dot(s.haze.w > 0 ? s.haze.rgb : s.sky.rgb, float3(0.33));
            c = mix(c, float3(0.4 + 0.65 * light), flakes(in.uv, float(scene.get_width()) / scene.get_height(), s.ground.y) * s.weather.y * 0.85);
        }
        return float4(finish(c, in.uv, glow, wide, lookup, s), source.a);
    }

    fragment float4 flatScreen(Corner in [[stage_in]], texture2d<float> scene [[texture(0)]], texture2d<float> glow [[texture(4)]], texture2d<float> wide [[texture(6)]],
        texture3d<float> lookup [[texture(9)]], constant Settings &s [[buffer(0)]]) {
        float4 source = picture(scene, in.uv, s);
        return float4(finish(source.rgb, in.uv, glow, wide, lookup, s), source.a);
    }
    """
}
