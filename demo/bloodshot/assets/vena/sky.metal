// Positions and optical widths are in points. Palette values are sRGB code values.
inline float vena_bell(float x) { return exp2(-x * x); }
inline float vena_spot(float2 p) { return exp2(-dot(p, p)); }

// Broaden subpixel features by the pixel footprint, conserving their light.
inline float vena_line(float d, float width, float px) {
    float inv = rsqrt(width * width + 0.16f * px * px);
    return width * inv * vena_bell(d * inv);
}

inline uint vena_cell(float2 p) {
    uint2 ij = as_type<uint2>(int2(floor(p)));
    return ij.x + 65537u * ij.y;
}

inline float vena_rand(uint i) { return bm_u01(bm_hash32(i)); }

inline float vena_noise(float2 p) {
    uint i = vena_cell(p);
    float2 f = fract(p);
    f = f * f * (3.0f - 2.0f * f);
    return mix(mix(vena_rand(i), vena_rand(i + 1u), f.x),
               mix(vena_rand(i + 65537u), vena_rand(i + 65538u), f.x), f.y);
}

inline float2 vena_octave(float2 p) {
    return 1.69f * p + 1.23f * float2(-p.y, p.x);
}

// Fold a thin, oblique band of dust back over itself. The fine structure travels
// with the cloud, rather than being re-seeded as it drifts through the shot.
inline float vena_dust(float2 p) {
    float across = p.y + 0.43f * p.x - 414.0f;
    float2 q = float2(p.x / 128.0f, across / 58.0f);
    float curl = vena_noise(q * 0.48f + 13.2f) - 0.5f;
    across += 122.0f * curl;
    q += float2(0.87f, 2.1f) * curl;
    float n = vena_noise(q);
    q = vena_octave(q + float2(0.0f, 0.78f * n));
    float cloud = 0.47f * n + 0.28f * vena_noise(q);
    q = vena_octave(q);
    cloud += 0.16f * vena_noise(q) + 0.09f * vena_noise(vena_octave(q));
    float lace = vena_bell((across + 164.0f * (cloud - 0.5f)) / 15.0f);
    float mass = smoothstep(0.29f, 0.76f, cloud);
    return vena_bell(across / 91.0f) * (0.07f + mass * (0.82f * mass + 0.4f * lace));
}

// Grid margins contain the entire point spread, including the four diffraction
// rays on the nearest stars. Only the coordinates move, never a star's exposure.
inline float vena_stars(float2 p, float pitch, float radius, float px) {
    float2 q = p / pitch;
    uint h = bm_hash32(vena_cell(q) + uint(pitch) * 17497u);
    float2 jitter = float2(h & 65535u, h >> 16u) * (0.74f / 65536.0f);
    float2 d = (fract(q) - 0.13f - jitter) * pitch;
    float gain = vena_rand(h);
    float r = radius * (0.76f + 0.48f * gain);
    float area = r * r + 0.16f * px * px;
    float light = (r * r / area) * exp2(-dot(d, d) / area);
    if (pitch > 24.0f) light += 0.072f * vena_spot(d / (3.1f * r));
    if (pitch > 80.0f) {
        light += 0.28f * (vena_line(d.x, 0.28f, px) * vena_bell(d.y / 2.8f)
                         + vena_line(d.y, 0.28f, px) * vena_bell(d.x / 2.2f));
        light += 0.043f * vena_spot(d / 4.1f);
    }
    return light * (0.065f + 0.935f * gain * gain * gain);
}

inline float3 vena_orbit(float2 p, float px, float t, float title, float impact) {
    float x = p.x - 480.0f;
    float name = vena_bell((p.y - 135.0f) / 38.0f) * vena_bell(x / 425.0f);
    float wordmark = vena_spot(float2(x / 247.0f, (p.y - 243.0f) / 123.0f));
    float quiet = 1.0f - 0.94f * mix(name, wordmark, title);
    float dust = vena_dust(p - t * float2(1.8f, -0.38f));
    float fine = vena_stars(p - t * float2(0.83f, -0.17f), 13.0f, 0.24f, px);
    float mid = vena_stars(p - t * float2(2.3f, -0.42f), 32.0f, 0.37f, px);
    float nearStars = vena_stars(p - t * float2(5.6f, -0.84f), 101.0f, 0.54f, px);
    float3 sky = float3(7.0f, 5.0f, 13.0f)
               + float3(9, 5, 18) * vena_spot((p - float2(501, 258)) / float2(405, 305));
    sky += quiet * (float3(26, 15, 49) * dust + float3(22, 20, 32) * fine * (0.74f + dust)
                   + float3(73, 68, 98) * mid + float3(162, 151, 181) * nearStars);

    // The sun rides the same circle as the limb; the optical streak stays level.
    float crest = mix(449.0f, 400.0f, title) + 17.0f * cos(1.64f * t);
    float radius = mix(1050.0f, 824.0f, title) + 84.0f * sin(1.34f * t);
    float2 q = float2(x, p.y - crest - radius);
    float h = length(q) - radius;
    float sx = 240.0f * sin(0.86f * t - 1.05f);
    float2 sun = q - float2(sx, -sqrt(radius * radius - sx * sx));
    float light = 0.30f + 0.70f * vena_bell(sun.x / 213.0f);
    float air = smoothstep(-0.58f * px, 0.58f * px, h);
    float depth = abs(h);
    sky += float3(26, 13, 56) * light * exp2(-depth / 46.0f);
    sky += float3(39, 18, 53) * vena_bell(sun.x / 83.0f) * exp2(-depth / 29.0f);
    float3 night = float3(4, 3, 10) + float3(14, 7, 24) * light * exp2(-depth / 19.0f);
    float3 c = mix(night, sky, air);
    c += light * (float3(53, 29, 93) * exp2(-depth / mix(3.6f, 9.0f, air))
                + float3(57, 38, 76) * exp2(-depth / 1.5f)
                + float3(147, 130, 159) * vena_line(h, 0.31f, px));

    // A grazing dotted orbital path disappears into the dawn.
    float dotX = 8.5f * (fract((p.x - 5.0f * t) / 8.5f) - 0.5f);
    float track = h - 17.0f + 0.036f * x;
    c += float3(37, 31, 56) * vena_bell((p.x - 168.0f) / 161.0f)
       * vena_line(track, 0.42f, px) * vena_line(dotX, 0.42f, px);
    float3 glint = float3(83, 53, 77) * vena_spot(sun / float2(29, 6))
                 + float3(102, 85, 89) * vena_spot(sun / float2(61, 0.72f))
                 + float3(63, 47, 57) * vena_spot(sun / float2(1.2f, 7))
                 + float3(326, 321, 294) * vena_spot(sun / float2(5.6f, 2.4f));
    return c + glint * (1.0f + 0.38f * impact);
}

inline float3 vena_eclipse(float2 p, float px, float t) {
    float radius = 338.0f + 28.0f * sin(1.38f * t);
    float2 q = p - float2(586.0f + 23.0f * sin(1.06f * t), 175.0f + 24.0f * cos(1.20f * t));
    float h = length(q) - radius;
    float a = 0.61f + 0.38f * sin(1.17f * t);
    float2 flare = q - radius * float2(cos(a), sin(a));
    float cool = 0.025f + 0.72f * vena_spot(flare / 276.0f) + 0.25f * vena_spot(flare / 54.0f);
    float outside = smoothstep(-0.58f * px, 0.58f * px, h);
    float3 space = float3(8, 7, 15) + float3(20, 18, 29) * vena_stars(p - t, 38.0f, 0.31f, px);
    space += float3(18, 15, 39) * cool * exp2(-abs(h) / 32.0f);
    float3 disk = float3(4, 3, 9) + float3(3, 4, 8) * cool * exp2(-abs(h) / 20.0f);
    float3 c = mix(disk, space, outside);
    c += cool * (float3(124, 134, 184) * vena_line(h, 0.29f, px)
               + float3(14, 16, 29) * exp2(-abs(h) / 2.3f));
    c += float3(50, 24, 99) * vena_spot(flare / 37.0f) * (0.13f + 0.87f * outside);
    return c + float3(88, 65, 118) * vena_spot(flare / 4.4f);
}

// Compress the lane coordinate toward the right so heads accelerate and tails
// stretch as they pass. The edit can fade either way without reversing motion.
inline float vena_trails(float2 p, float px, float t, float pitch, float rate, float drive) {
    float row = p.y / pitch;
    uint id = as_type<uint>(int(floor(row))) + uint(pitch) * 2387u;
    float y = (fract(row) - 0.23f - 0.54f * vena_rand(id)) * pitch;
    float gain = vena_rand(id + 907u);
    float along = p.x - 0.00034f * (p.x - 480.0f) * (p.x - 480.0f);
    float travel = rate * t * (0.72f + 0.59f * vena_rand(id + 701u));
    float x = 2048.0f * (fract((along - travel) / 2048.0f + vena_rand(id + 157u)) - 0.5f);
    float tail = (105.0f + 189.0f * vena_rand(id + 389u)) * (0.66f + 0.34f * drive);
    float beam = vena_line(y, 0.19f + 0.008f * pitch + 0.16f * gain, px)
               + 0.14f * vena_bell(y / (0.094f * pitch));
    return beam * (0.18f + 0.82f * gain * gain) * vena_bell(x / (x < 0.0f ? tail : 18.0f + rate * 0.026f));
}

inline float vena_facet(float d, float px) {
    float fold = 1.0f - smoothstep(-0.56f * px, 0.56f * px, d);
    return 0.68f * fold * exp2(-abs(d) / 12.0f) + 0.55f * vena_line(d, 0.37f, px)
         + 0.11f * vena_bell(d / 5.5f);
}

inline float vena_chevron(float d, float px) {
    return vena_facet(d, px) + 0.53f * vena_facet(d + 17.0f, px) + 0.24f * vena_facet(d + 33.0f, px);
}

inline float3 vena_flight(float2 p, float px, float t, float drive, bool horizontal) {
    float x = p.x - 480.0f;
    float edge = smoothstep(157.0f, 448.0f, abs(x));
    float slope = horizontal ? 0.0f : 0.266f;
    float rate = horizontal ? 1.0f : 0.6f;
    float2 lane = float2(p.x, p.y + slope * x);
    float haze = vena_bell((lane.y - 271.0f - 24.0f * sin(0.7f * t)) / 154.0f);
    float3 c = float3(8, 6, 16) + float3(17, 8, 35) * (0.23f + 0.77f * edge) * haze;
    float exposure;
    if (horizontal) {
        // Leave the metric and its qualification in a quiet pool of ink.
        float center = smoothstep(51.0f, 172.0f, p.y) * (1.0f - smoothstep(432.0f, 506.0f, p.y));
        exposure = 1.0f - 0.97f * center * (1.0f - edge);
    } else {
        float header = vena_bell((p.y - 135.0f) / 39.0f) * vena_bell(x / 409.0f);
        exposure = (0.33f + 0.67f * edge) * (1.0f - 0.94f * header);
        float y = p.y - 275.0f;
        float fold = p.x + abs(y) + 17.0f * sin(0.62f * t);
        float echoes = vena_chevron(0.7071f * (fold - 119.0f), px)
                     + vena_chevron(0.7071f * (fold - 936.0f), px);
        float sheen = 0.66f + 0.34f * vena_bell((y + 110.0f * sin(0.81f * t)) / 113.0f);
        c += mix(float3(33, 21, 57), float3(46, 32, 68), smoothstep(-px, px, y))
           * echoes * sheen * exposure;
    }
    float2 spread = float2(0.0f, 0.14f * slope * x);
    float3 trails = float3(57, 33, 103) * vena_trails(lane - spread, px, t, 9.0f, rate * 431.0f, drive)
                  + float3(92, 67, 135) * vena_trails(lane, px, t, 21.0f, rate * 712.0f, drive)
                  + float3(137, 108, 172) * vena_trails(lane + spread, px, t, 39.0f, rate * 975.0f, drive);
    return c + exposure * trails;
}

kernel void vena_sky(device uchar4 *img [[buffer(0)]], constant BmCustomUni &u [[buffer(1)]],
                     uint2 gid [[thread_position_in_grid]]) {
    if (gid.x >= u.rw || gid.y >= u.rh) return;
    uint2 pixel = uint2(u.x0, u.y0) + gid;
    if (pixel.x >= u.w || pixel.y >= u.h) return;
    float px = 1.0f / u.scale;
    float2 p = (float2(pixel) + 0.5f) * px - float2(u.rx, u.ry);
    float title = u.params[0], accelerate = u.params[1], eclipse = u.params[2];
    float speed = u.params[3], impact = u.params[4];
    float total = accelerate + eclipse + speed;
    float3 c = 0.0f;
    if (total < 1.0f) c = (1.0f - total) * vena_orbit(p, px, u.time_s, title, impact);
    if (accelerate > 0.0f) c += accelerate * vena_flight(p, px, u.time_s, accelerate, false);
    if (eclipse > 0.0f) c += eclipse * vena_eclipse(p, px, u.time_s);
    if (speed > 0.0f) c += speed * vena_flight(p, px, u.time_s, speed, true);
    c /= max(1.0f, total);

    // Soft shoulder on the tiny specular cores, then pixel-locked one-LSB dither.
    float3 peak = max(c - 184.0f, 0.0f);
    c -= peak * peak / (71.0f + peak);
    img[pixel.y * u.stride + pixel.x] = uchar4(uchar3(c.bgr + bm_ign(float2(pixel))), 255);
}
