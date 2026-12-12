#include <metal_stdlib>
using namespace metal;

struct Vertex { float4 position, normal; };
struct Instance { float4x4 model; float4 color, surface; };
struct Uniforms {
    float4x4 camera, light, inverse;
    float4 eye, sun, show, feel, display, rhythm, concert, timbre;
};
struct Placed {
    float4 clip [[position]];
    float3 world, normal, object;
    float4 color [[flat]];
    float4 surface [[flat]];
    float depth, tint;
};

float3 sizes(float4x4 model) {
    return float3(length(model[0].xyz), length(model[1].xyz), length(model[2].xyz));
}

float3 localPoint(Vertex input, Instance item, float3 size) {
    float3 point = input.position.xyz;
    if (input.position.w > 0.0) {
        float edge = min(min(size.x, min(size.y, size.z)) * 0.497, item.surface.y);
        point += (input.normal.xyz - 2.0 * point) * edge / size;
    }
    return point;
}

vertex float4 castShadow(uint index [[vertex_id]], uint id [[instance_id]],
                         const device Vertex *vertices [[buffer(0)]], const device Instance *items [[buffer(1)]],
                         constant Uniforms &scene [[buffer(2)]]) {
    Instance item = items[id];
    if (item.surface.x == 13.0 || item.surface.w > 0.5) return float4(2.0,2.0,2.0,1.0);
    float3 point = localPoint(vertices[index], item, sizes(item.model));
    return scene.light * item.model * float4(point, 1.0);
}

vertex Placed place(uint index [[vertex_id]], uint id [[instance_id]],
                    const device Vertex *vertices [[buffer(0)]], const device Instance *items [[buffer(1)]],
                    constant Uniforms &scene [[buffer(2)]]) {
    Vertex input = vertices[index];
    Instance item = items[id];
    float3 size = max(sizes(item.model), 0.000001);
    float3 point = localPoint(input, item, size);
    float4 world = item.model * float4(point, 1.0);
    Placed result;
    result.clip = scene.camera * world;
    result.depth = result.clip.w;
    result.tint = input.normal.w;
    result.world = world.xyz;
    result.normal = normalize((item.model * float4(input.normal.xyz / (size * size), 0.0)).xyz);
    result.object = point;
    result.color = item.color;
    result.surface = item.surface;
    return result;
}

float hash21(float2 point) {
    float3 value = fract(float3(point.xyx) * float3(0.1031,0.1030,0.0973));
    value += dot(value, value.yzx + 33.33);
    return fract((value.x + value.y) * value.z);
}

float noise2(float2 coord) {
    float2 cell = floor(coord), amount = fract(coord);
    amount *= amount * (3.0 - 2.0 * amount);
    return mix(mix(hash21(cell),hash21(cell + float2(1,0)),amount.x),
               mix(hash21(cell + float2(0,1)),hash21(cell + 1.0),amount.x),amount.y);
}

float checker(float2 point) {
    return sin(point.x) * sin(point.y);
}

struct Paper {
    float4 clip [[position]];
    float2 local;
    float4 color [[flat]];
    float4 gesture [[flat]];
    float4 surface [[flat]];
    float depth;
};

vertex Paper seat(uint index [[vertex_id]], uint id [[instance_id]],
                  const device Vertex *vertices [[buffer(0)]], const device Instance *items [[buffer(1)]],
                  constant Uniforms &scene [[buffer(2)]]) {
    Instance item = items[id];
    float3 center = item.model[3].xyz;
    float2 local = vertices[index].position.xy;
    float4 gesture = float4(0);
    float4 color = item.color;
    float seed = item.surface.z;
    float seconds = scene.show.x;
    if (item.surface.x < 0.5) {
        float opening = smoothstep(0.084,0.78,scene.show.y);
        float movement = scene.concert.y * scene.concert.z * scene.concert.w;
        float lead = scene.rhythm.z * smoothstep(-2.0,2.1,center.x) * (1.0 - smoothstep(3.0,11.0,length(center.xz)));
        float choir = scene.rhythm.w * scene.concert.w * smoothstep(0.0,0.7,sin(center.z*2.11 + center.x*0.9));
        float age = scene.rhythm.x - item.surface.y;
        float pulse = smoothstep(0.018,0.296,age) * (1.0-smoothstep(0.58,1.87,age));
        float chorus = scene.timbre.y * step(0.5,scene.timbre.z) * step(0.26,seed);
        float wave = movement * max(pulse * step(0.149,seed),chorus * 0.82);
        float phase = seed * 11.25 + seconds * (1.7 + seed * 1.4);
        float sway = sin(phase) * 0.024 + 0.019 * sin(scene.rhythm.y*0.5 + 1.9*seed);
        center.x += movement * (sway + 0.067 * lead * sign(2.42-center.x));
        center.y += movement * (0.023 * sin(phase*1.42) + 0.042 * sin(scene.rhythm.y + seed*3.1));
        center.y += wave * 0.143 - (1.0-opening)*0.494;
        float clap = 0.5 + 0.5*cos(scene.rhythm.y - seed*0.83);
        float hand = 0.33 + 0.11*sin(phase*0.71)*movement + 0.48*wave + 0.21*choir;
        float pocket = 0.5 + 0.5*sin(center.z*1.16 + center.x*0.59 + seconds*0.47*movement);
        float pocketLight = 0.21 + 0.79*smoothstep(0.3,0.89,pocket);
        float shine = ((0.43 + 0.21*sin(phase*0.713)*movement)*pocketLight + wave*0.95 + 2.73*choir) * (1.0-scene.feel.z*0.49);
        gesture = float4(wave*clap,hand,shine,opening);
        color.a *= opening * (0.45 + 0.55 * scene.concert.y);
    } else {
        color.a *= 0.82 + 0.18 * cos(seconds * (1.3 + seed) + seed*31.2) * scene.concert.z;
    }
    float3 forward = normalize(scene.eye.xyz-center);
    float3 right = normalize(cross(float3(0,1,0),forward));
    float3 up = cross(forward,right);
    float3 world = center + right * local.x * item.model[0].x + up * local.y * item.model[1].y;
    float4 clip = scene.camera * float4(world,1.0);
    return {clip,local,color,gesture,item.surface,clip.w};
}

float segmentDistance(float2 point, float2 start, float2 end) {
    float2 axis = end-start;
    float factor = saturate(dot(point-start,axis)/dot(axis,axis));
    return length(point-start-factor*axis);
}

fragment half4 starLight(Paper input [[stage_in]]) {
    float2 point = input.local;
    float radius = length(point);
    if (input.surface.x > 1.5) radius *= 0.84 + 4.12 * sqrt(abs(point.x*point.y));
    float3 light = input.color.rgb * input.color.rgb * input.color.a * (1.0-smoothstep(0.037,0.49,radius));
    return half4(half3(light),0);
}

fragment half4 spectator(Paper input [[stage_in]]) {
    float2 point = input.local;
    float3 color = input.color.rgb * input.color.rgb;
    float power = input.color.a;
    float seed = input.surface.z;
    if (input.gesture.w < 0.005) discard_fragment();
    float2 mirrored = float2(abs(point.x),point.y*1.626);
    float2 hand = float2(mix(0.361,0.065,input.gesture.x),-0.16+0.823*input.gesture.y);
    hand.y -= step(0.0,point.x*(seed-0.5))*0.18*(1.0-input.gesture.x);
    float bulb = length(mirrored-hand);
    float head = length(mirrored-float2(0,0.064))-0.271;
    float torso = length((mirrored-float2(0,-0.449))*float2(1.0,0.621))-0.245;
    float ear = length(mirrored-float2(0.185,0.291))-0.093;
    float arm = segmentDistance(mirrored,float2(0.145,-0.35),hand)-0.05;
    float edge = min(min(head,torso),min(arm,ear));
    if (edge > 0.0 && bulb > 0.083) discard_fragment();
    float3 ink = float3(0.006,0.006,0.021) + (color*0.018 + 0.009) * (0.48 + seed);
    float rim = (1.0-smoothstep(0.0,0.085,-edge)) * smoothstep(-0.1,0.34,mirrored.y);
    ink += color * (0.071 + input.gesture.x*0.126) * rim;
    if (input.surface.w < 0.5 && length(mirrored-float2(0.093,0.067)) < 0.029) ink += float3(0.18,0.15,0.19);
    float phone = step(0.0, -point.x*(seed-0.5)) * step(0.177,fract(seed*4.42));
    float signal = phone * (1.0-smoothstep(0.053,0.09,bulb));
    ink += signal * color * power * input.gesture.z * 1.89;
    ink = mix(ink,float3(0.012,0.009,0.031),smoothstep(14.0,41.0,input.depth)*0.55);
    return half4(half3(ink),half(input.depth));
}

vertex Paper projector(uint index [[vertex_id]], uint id [[instance_id]],
                       const device Vertex *vertices [[buffer(0)]], const device Instance *items [[buffer(1)]],
                       constant Uniforms &scene [[buffer(2)]]) {
    Instance item = items[id];
    float2 local = vertices[index].position.xy + float2(0.0,0.5);
    float3 source = item.model[0].xyz, target = item.model[1].xyz;
    float3 side = cross(target-source,scene.eye.xyz-source);
    side *= rsqrt(max(0.0001,dot(side,side)));
    float width = mix(item.model[2].x,item.model[2].y,local.y);
    float3 world = mix(source,target,local.y) + 2.0*local.x*width*side;
    float4 clip = scene.camera * float4(world,1.0);
    return {clip,float2(local.x*width,local.y),item.color,item.model[2],item.surface,clip.w};
}

fragment half4 scatter(Paper input [[stage_in]]) {
    float along = saturate(input.local.y);
    float across = input.local.x / mix(input.gesture.x,input.gesture.y,along);
    float falloff = (1.0-smoothstep(0.07,0.51,abs(across))) * (1.0-smoothstep(0.42,1.0,along));
    float rays = 0.91 + 0.068*sin(across*67.0) + 0.064*hash21(input.clip.xy);
    float power = input.color.w * rays * falloff / (1.0+5.93*along);
    return half4(half3(power*input.color.rgb*input.color.rgb),0);
}

float shadowAmount(float3 point, float3 normal, constant Uniforms &scene, depth2d<float> shade) {
    constexpr sampler depthSampler(filter::linear, address::clamp_to_edge, compare_func::less_equal);
    float3 loc = (scene.light * float4(point + 0.0032 * normal,1.0)).xyz;
    float2 coord = loc.xy * float2(0.5,-0.5) + 0.5;
    if (any(coord < 0.001) || any(coord > 0.999)) return 1.0;
    float amount = 0;
    float scale = 1.0 / float(shade.get_width());
    for (int row = -1; row <= 1; ++row) {
        for (int column = -1; column <= 1; ++column) {
            amount += shade.sample_compare(depthSampler, coord + float2(column, row) * 1.3 * scale, loc.z - 0.00028);
        }
    }
    return amount / 9.0;
}

float3 rugPattern(float2 uv, float3 base) {
    float2 position = abs(uv) * 2.0;
    float border = max(position.x, position.y);
    float2 tile = float2(uv.x * 14, uv.y * 9);
    float2 motif = abs(fract(tile + 0.5) - 0.5);
    float diamond = motif.x + motif.y;
    float medallion = abs(position.x + position.y - 0.65);
    float3 gold = float3(0.52,0.245,0.092);
    float3 night = float3(0.029,0.038,0.08);
    base *= 1.0 + 0.25 * step(0.47,diamond);
    if (medallion < 0.075 || (border > 0.80 && border < 0.955)) {
        base = mix(night, gold, smoothstep(0.26,0.21,abs(diamond-0.42)) * 0.6);
        if (diamond < 0.17) base = gold;
    }
    if (abs(border - 0.768) < 0.011 || abs(border - 0.977) < 0.008 || abs(medallion - 0.094) < 0.011) base = gold;
    return base * (0.81 + noise2(uv * float2(520,320)) * 0.34 + 0.07 * sin(1440*uv.y));
}

float3 glassCity(float2 uv, float3 eye, float seconds) {
    float2 glass = uv + 0.5;
    float2 view = glass - eye.xy * 0.12;
    float3 color = mix(float3(0.12,0.37,0.65),float3(0.021,0.036,0.15),smoothstep(0.02,1.02,view.y));
    color += float3(0.18,0.23,0.62)*smoothstep(0.77,0.27,length(view - float2(0.35,0.36)));
    for (int row=0;row<3;row++) {
        float2 position = view + eye.xy * (0.03 * float(row));
        float lane = position.x*(9.0-float(row)*1.81) + float(row)*11.3;
        float height = 0.107 + hash21(float2(floor(lane),row+1)) * 0.64 - float(row)*0.106;
        float ledge = abs(fract(lane)-0.5);
        if (position.y < height && ledge < 0.464) {
            float2 windows = float2(lane*4,position.y*19);
            float pattern = hash21(floor(windows));
            float2 light = abs(fract(windows) - 0.5);
            color = float3(0.075,0.139,0.272) * (1.02 - float(row)*0.36);
            color += float3(0.012,0.022,0.062)*step(0.39,ledge);
            if (light.x < 0.219 && light.y < 0.262 && pattern > 0.54) {
                color += (pattern > 0.866 ? float3(1.4,0.79,0.33) : float3(0.27,0.62,1.12)) * 0.97;
            }
        }
    }
    float droplets = 0;
    for (int layer=0;layer<2;layer++) {
        float2 streak = glass * float2(24.0,7.0) * (1.0+float(layer)*0.71);
        float speed = hash21(float2(floor(streak.x),21+layer));
        streak.y += seconds * (0.21+speed*0.90) + speed*31;
        float2 cell = fract(streak)-0.5;
        cell.x += sin(streak.y*3.0+speed*5.0)*0.055;
        float drop = length(cell * float2(1.0,1.68));
        float body = smoothstep(0.114,0.051,drop);
        float tail = smoothstep(0.061,0.017,abs(cell.x))*step(0.0,cell.y)*smoothstep(0.49,0.047,cell.y);
        droplets += (body*0.52 + tail*0.22) * smoothstep(0.34,0.77,hash21(floor(streak)));
    }
    color += droplets*float3(0.87,1.21,1.4);
    color += float3(0.022,0.091,0.158) * smoothstep(0.03,0.01,abs(fract(glass.x-glass.y*0.55)-0.46));
    return color * float3(0.87,0.97,1.11);
}

float3 apartment(Placed input, float3 base) {
    float3 point = input.world;
    float3 normal = input.normal;
    float2 front = input.object.xy;
    if (abs(front.x) > 0.499) front.x = input.object.z;
    float seed = input.surface.z;
    float columns = 3 + floor(3.0 * hash21(float2(seed,71)));
    float2 grid = float2((front.x + 0.5)*columns,point.y*3.471);
    float2 loc = abs(fract(grid)-0.5);
    float2 id = floor(grid) + float2(seed,seed*2.0);
    float random = hash21(id);
    float width = 0.216 + 0.083*step(0.41,hash21(float2(13,seed)));
    float lit = smoothstep(width+0.057,width-0.018,loc.x)*smoothstep(0.34,0.225,loc.y);
    float intensity = step(0.29,random) * (0.38 + 0.63*random) * lit * (1.0-abs(normal.y));
    float3 inside = mix(float3(1.0,0.56,0.19),float3(0.9,0.21,0.34),step(0.78,random));
    inside = mix(inside,float3(0.23,0.63,1.0),step(0.71,hash21(float2(seed,7))));
    float3 brick = base * (0.25+0.29*normal.z) * (0.74+0.2*random);
    float3 color = brick + inside * intensity * (0.121 + input.color.a);
    float fog = smoothstep(15.7,41.0,input.depth) + 0.31 * smoothstep(0.04,-4.6,point.y);
    return mix(color,float3(0.049,0.057,0.214),min(0.86,fog));
}

float3 moon(Placed input) {
    float2 point = input.object.xy;
    float maria = 0;
    for (int index=0;index<14;index++) {
        float2 center = float2(hash21(float2(index,4)),hash21(float2(index,16)))-0.5;
        float radius = 0.011 + hash21(float2(index,77))*0.091;
        maria += smoothstep(radius,radius-0.012,length(point-center));
    }
    float3 color = mix(float3(1.86,0.665,0.31),float3(2.72,1.93,0.96),smoothstep(-0.48,0.31,point.y));
    return (color - float3(0.261,0.246,0.099)*maria) * (0.787 + 0.121*noise2(point*16.0));
}

fragment half4 material(Placed input [[stage_in]], constant Uniforms &scene [[buffer(0)]], depth2d<float> shade [[texture(0)]]) {
    float3 point = input.world;
    float3 normal = normalize(input.normal);
    float3 eye = normalize(scene.eye.xyz - point);
    float3 local = input.object;
    int surface = int(input.surface.x);
    float3 base = pow(max(input.color.rgb,0.0),float3(2.2));
    if (input.tint > 0.0001 && input.surface.z > 0) {
        uint style = uint(input.surface.z);
        float3 accent = float3(style >> 16,(style >> 8) & 255,style & 255) / 255.0;
        base = mix(base,pow(accent,float3(2.2)),smoothstep(0.415,0.585,input.tint));
    }
    float seconds = scene.show.x, arena = scene.show.y, rising = scene.show.z, beat = scene.show.w;
    float energy = scene.feel.x, rooftop = scene.feel.y, gentle = scene.feel.z;
    float intensity = 1.0 - 0.65 * gentle;
    float fresnel = pow(saturate(1.0 - dot(eye,normal)),3.0);
    float gloss = 0.13, polish = 33.0;
    float3 specular = float3(1);
    float3 emission = base * input.color.a;
    if (surface == 13) return half4(half3(emission + base * 0.14),half(input.depth));
    if (surface == 17) return half4(half3(glassCity(local.xy,eye,seconds)),half(input.depth));
    if (surface == 19) return half4(half3(apartment(input,base)),half(input.depth));
    if (surface == 21) return half4(half3(moon(input)),half(input.depth));
    if (surface == 1 || surface == 14) {
        float flock = hash21(floor((local.xy + local.z * float2(0.67,0.28)) * 350.0));
        base *= 0.92 + 0.16 * flock;
        if (surface == 14) base *= 1.0 + 0.075 * checker(local.xy * 510.0);
        emission += (sqrt(base) + 0.07) * fresnel * (0.17 + 0.22 * flock);
        gloss = 0.031;
        polish = 12;
    } else if (surface == 22) {
        float angle = atan2(local.z,local.x);
        float weave = sin(angle*8.0 + local.y*27) * sin(angle*8.0-local.y*27);
        float braid = smoothstep(0.26,0.51,sin(4*angle+local.y*7.0));
        base = mix(base,float3(0.42,0.29,0.105),braid*0.79)*(0.82+0.42*weave);
        gloss = 0.11;
    } else if (surface == 2) {
        gloss = 0.95;
        polish = 67;
        specular = 0.23 + 0.86 * base;
        float3 reflected = reflect(-eye,normal);
        float horizon = smoothstep(0.08,0.18,abs(reflected.y-0.16));
        base *= 0.62 + 0.25 * sin(reflected.y * 8) + 0.07 * noise2(local.xz * float2(40,420));
        emission += specular * (0.055 + (1.0 - horizon) * 0.21 + 0.25 * fresnel);
    } else if (surface == 3) {
        float2 line = local.xz + local.y * float2(0.03,0.85);
        float grain = noise2(line * float2(4.5,18));
        float ring = sin(78 * line.y + 4.5 * grain + 5 * sin(line.x * 4));
        base *= 0.72 + 0.33 * grain + 0.075 * ring + 0.13 * noise2(line * float2(23,155));
        gloss = 0.09;
    } else if (surface == 4 || surface == 15) {
        base *= 0.82 + 0.36 * noise2((local.xy + local.z) * 145);
        gloss = surface == 4 ? 0.065 : 0.105;
    } else if (surface == 6) {
        base = rugPattern(local.xz,base);
        gloss = 0.016;
    } else if (surface == 7) {
        float2 fabric = local.xy * float2(283,315);
        base *= 0.72 + 0.42 * checker(fabric) + 0.13 * sin(fabric.x * 2);
        gloss = 0.043;
    } else if (surface == 8 || surface == 10) {
        gloss = surface == 8 ? 0.7 : 0.37;
        polish = 104;
        emission += fresnel * 0.17 * float3(0.68,0.76,1);
    } else if (surface == 9 || surface == 11) {
        gloss = 0.019;
        float2 pattern = (local.xy + local.z * 0.77) * 27;
        base *= 0.74 + 0.28 * noise2(pattern) + 0.27 * noise2(pattern * 7);
    } else if (surface == 16) {
        float2 grain = local.xy + local.z * float2(0.72,0.9);
        float grainNoise = noise2(grain * 61.0);
        float wear = smoothstep(0.76,0.95,grainNoise) * smoothstep(0.27,0.63,1.0 - max(abs(normal.x),max(abs(normal.y),abs(normal.z))) + 0.24);
        base = mix(base * (0.76 + grainNoise * 0.41),float3(0.53,0.35,0.21),wear);
        gloss = 0.058 + 0.15 * wear;
    } else if (surface == 18) {
        float2 masonry = local.xy * float2(3.95,16.5);
        masonry.x += 0.5 * fmod(floor(masonry.y),2.0);
        float2 within = abs(fract(masonry)-0.5);
        float pointing = smoothstep(0.88,0.98,max(within.x*1.95,within.y*2.04));
        float variation = 0.59 + 0.43 * hash21(floor(masonry));
        base = mix(base*variation,float3(0.082,0.045,0.042),pointing);
        base *= 0.76 + noise2(masonry * 14.7)*0.48;
        gloss = 0.007;
    }
    float3 sun = scene.sun.xyz;
    float light = max(0.0,dot(normal,sun));
    float visibility = light > 0.001 ? shadowAmount(point, normal, scene, shade) : 0.0;
    float3 primary = mix(float3(1.30,0.88,0.60),float3(1.12,0.93,1.07),arena);
    float3 fill = mix(float3(0.24,0.275,0.435),float3(0.215,0.24,0.47),arena);
    float3 rim = mix(float3(0.13,0.38,0.69),float3(0.06,0.72,1.58),arena);
    float3 pink = mix(float3(0.70,0.23,0.09),float3(1.24,0.08,0.32),arena);
    primary = mix(primary,float3(0.742,0.79,1.15),rooftop);
    fill = mix(fill,float3(0.218,0.213,0.45),rooftop);
    rim = mix(rim,float3(0.39,1.08,1.93),rooftop);
    pink = mix(pink,float3(1.58,0.27,0.302),rooftop);
    float3 left = normalize(float3(-3.8,3.1,-2.8) - point);
    float3 right = normalize(float3(4.2,3.6,-1.7) - point);
    float scatter = 0.48 + 0.52 * max(0.0,normal.y);
    float3 ambient = fill * scatter + float3(0.145,0.072,0.059) * (1.0 - normal.y);
    float backlight = 0.64 + (rising * 0.5 + arena * (0.7 + beat * 0.35)) * intensity;
    float3 edges = (rim * max(0.0,dot(left,normal)) + pink * max(0.0,dot(right,normal))) * backlight;
    float3 memory = mix(float3(0.072,0.64,1.0),float3(1.0,0.18,0.27),scene.feel.w);
    edges += memory * scene.timbre.y * (0.17 + 0.18*min(2.0,scene.timbre.z)) * intensity * fresnel;
    float focus = 1.0 - smoothstep(2.8,5.3,length(point.xz));
    float overhead = saturate(1.0 - abs(point.y-1.75)*0.17);
    float3 diffuse = primary * light * visibility + ambient + edges;
    diffuse += float3(0.52,0.32,0.19) * focus * max(0.0,dot(normal,normalize(float3(0.4,0.26,1))));
    diffuse *= 0.65 + 0.35 * focus + 0.1 * overhead;
    float3 shine = primary * pow(saturate(dot(normal,normalize(eye+sun))),polish) * visibility;
    shine += rim * pow(saturate(dot(normal,normalize(eye+left))),polish * 0.5);
    shine += pink * pow(saturate(dot(normal,normalize(eye+right))),polish * 0.5);
    float3 lit = base * diffuse + gloss * specular * shine + emission;
    float3 localLight = float3(0.0);
    float2 signDistance = (point.xy - float2(0,3.26)) * float2(0.51,1.42);
    localLight += float3(1.71,0.44,0.12) * exp(-dot(signDistance,signDistance)) * smoothstep(-2.17,-3.07,point.z);
    float3 window = point - float3(-3.18,2.81,-2.73);
    localLight += float3(0.174,0.68,1.67) * exp(-dot(window,window)*0.71);
    float3 recording = point - float3(3.6,3.02,-2.71);
    localLight += float3(2.13,0.067,0.034) * exp(-dot(recording,recording)*2.71);
    float3 lamps = float3(abs(point.x)-3.57,point.y-3.03,point.z+0.606);
    localLight += float3(0.842,0.331,0.083) * exp(-dot(lamps,lamps)*0.58);
    lit += localLight * base * (1.0 - max(arena,rooftop));
    if (rooftop > 0.001) {
        float3 lamp = float3(abs(point.x)-4.27,point.y-0.78,fract(point.z*1.4+0.25)-0.5);
        float3 moonRim = float3(0.63,0.61,1.31) * saturate(dot(normal,normalize(float3(-0.4,0.35,-1.0))));
        float glow = 0.74 + 0.057 * scene.timbre.x;
        lit += rooftop * glow * (moonRim*(0.44*base + 0.395*fresnel) + base*float3(2.85,0.978,0.16)*exp(-dot(lamp,lamp)*1.97));
    }
    if (arena > 0.01) {
        float side = sign(point.x);
        float3 hue = side > 0.0 ? float3(1.0,0.047,0.19) : float3(0.034,0.76,1.0);
        float dance = scene.concert.z * (seconds*0.31 + scene.rhythm.y*0.036);
        float phase = dance + side*0.54;
        float2 sweep = float2(side*(0.96+sin(phase)*2.23*scene.concert.z),-0.302+cos(phase)*1.773*scene.concert.z);
        float2 center = mix(sweep,float2(side*1.674,-3.017),saturate(point.y/4.284));
        float wash = 1.0-smoothstep(0.12,1.27,length(center-point.xz));
        float3 spill = hue * arena * intensity * (0.77 + 0.28 * energy);
        lit += (0.074 + base)*spill*wash*(0.28 + 0.71*saturate(normal.y));
        lit += spill * fresnel * smoothstep(0.3,1.0,point.y) * 0.19;
        if (point.y < 0.06 && normal.y > 0.8) {
            float2 shine = float2(abs(point.x)-4.77,point.z+2.44) * float2(2.9,0.32);
            lit += spill * 0.52 * exp(-dot(shine,shine));
        }
    }
    if (point.y < 0.049 && normal.y > 0.5) {
        float2 ground = point.xz;
        float2 sid = (ground - float2(-2.37,0.26)) * float2(1.7,2.67);
        float2 rue = (ground - float2(2.47,0.09)) * float2(1.65,2.42);
        float2 bea = (ground - float2(0.73,0.96)) * float2(1.81,2.7);
        float2 amps = (float2(abs(ground.x),ground.y) - float2(3.415,-1.345)) * float2(1.25,1.7);
        float ambient = exp(-min(min(dot(sid,sid),dot(rue,rue)),min(dot(bea,bea),dot(amps,amps))));
        lit *= 1 - 0.56 * ambient;
    }
    float fog = saturate(0.026 * (-point.z - 2.8));
    lit = mix(lit,float3(0.021,0.016,0.064),fog * 0.77);
    return half4(half3(lit),half(input.depth));
}

struct Screen { float4 position [[position]]; float2 uv; };
vertex Screen canvas(uint index [[vertex_id]]) {
    float2 coord = float2((index << 1) & 2, index & 2);
    return {float4(coord * float2(2,-2) + float2(-1,1),0,1), coord};
}
constexpr sampler linearSample(coord::normalized, address::clamp_to_edge, filter::linear);
fragment half4 highlight(Screen input [[stage_in]], texture2d<half> source [[texture(0)]], constant Uniforms &scene [[buffer(0)]]) {
    float2 pixel = 1.0 / scene.display.xy;
    half3 value = half3(0);
    for (int row = -1; row <= 1; row += 2) {
        for (int column = -1; column <= 1; column += 2) {
            half3 color = source.sample(linearSample,input.uv + float2(column,row) * pixel).rgb;
            value += max(color - half3(0.78h),half3(0)) * 0.25h;
        }
    }
    return half4(value,1);
}
fragment half4 soften(Screen input [[stage_in]], texture2d<half> source [[texture(0)]], constant Uniforms &scene [[buffer(0)]]) {
    float2 pixel = 4.0 / scene.display.xy;
    half3 value = source.sample(linearSample,input.uv).rgb * 0.14h;
    for (int index = 0; index < 18; ++index) {
        float angle = 2.39996 * index;
        float2 offset = float2(cos(angle),sin(angle)) * (0.7 + 0.33 * index);
        value += source.sample(linearSample,input.uv + offset * pixel).rgb * half(0.073 - 0.003 * index);
    }
    return half4(value,1);
}

float3 grade(float3 value) {
    float3 tone = (value * (2.51 * value + 0.03)) / (value * (2.43 * value + 0.59) + 0.14);
    return pow(saturate(tone),float3(0.454545));
}

fragment half4 composite(Screen input [[stage_in]], texture2d<half> source [[texture(0)]],
                         texture2d<half> glow [[texture(1)]], constant Uniforms &scene [[buffer(0)]]) {
    float2 uv = input.uv, pixel = 1.0 / scene.display.xy;
    float4 sample = float4(source.sample(linearSample,uv));
    float3 color = sample.rgb;
    float2 screen = (uv - 0.5) * 2.0;
    float depth = sample.a;
    float vignette = 1.0 - smoothstep(0.2,2.0,dot(screen,screen)) * 0.43;
    float3 haze = float3(glow.sample(linearSample,uv).rgb);
    if (depth < 0.001) {
        if (scene.display.z > 0.5) return half4(0);
        float3 night = mix(float3(0.008,0.010,0.025),float3(0.035,0.026,0.058),uv.y);
        night += float3(0.045,0.030,0.065) * exp(-2.1 * dot(screen,screen));
        night += scene.show.y * float3(0.02,0.024,0.065) * (1.0 - uv.y);
        if (scene.feel.y > 0.001) {
            float4 ray = scene.inverse * float4(screen * float2(1,-1),1,1);
            float3 direction = normalize(ray.xyz/ray.w - scene.eye.xyz);
            float horizon = 1.0-smoothstep(-0.117,0.132,direction.y);
            float3 sky = mix(float3(0.011,0.019,0.102),float3(0.272,0.137,0.405),horizon*horizon);
            float seconds = scene.show.x*scene.concert.z;
            float2 air = direction.xy + direction.z*float2(0.0,0.1);
            float clouds = noise2(air*float2(8,22) + float2(seconds*0.029,0))*0.64 + noise2(air*float2(22,55)+seconds*0.021)*0.36;
            sky += float3(0.31,0.111,0.158)*smoothstep(0.48,0.89,clouds)*horizon;
            float3 away = normalize(float3(-6.32,3.335-13.39*(1-smoothstep(0.03,0.68,scene.feel.y)),-12.821)-scene.eye.xyz)-direction;
            sky += float3(0.576,0.289,0.109)*exp(-66.0*dot(away,away));
            night = mix(night,sky,smoothstep(0.06,0.81,scene.feel.y));
        }
        color += night;
    } else {
        float occlusion = 0.0;
        float blur = smoothstep(1.8,5.4,abs(depth - scene.eye.w));
        float3 softness = float3(0);
        float scale = min(28.0,scene.display.y * 0.09 / max(1.4, depth * scene.sun.w));
        for (int index = 0; index < 12; ++index) {
            float angle = 2.39996 * index;
            float2 offset = float2(cos(angle),sin(angle)) * pixel;
            float neighbor = float(source.sample(linearSample,uv + offset * (0.12 + index * 0.08) * scale).a);
            float delta = depth - neighbor;
            occlusion += smoothstep(0.008,0.047,delta) * (1.0 - smoothstep(0.07,0.36,delta));
            if (blur > 0.01) softness += float3(source.sample(linearSample,uv + offset * blur * (0.7 + index * 0.14)).rgb);
        }
        if (blur > 0.01) color = mix(color,softness / 12.0,blur * 0.78);
        color *= max(0.53,1.0 - occlusion * 0.068);
    }
    color += haze * (0.29 - 0.14 * scene.feel.z);
    color = grade(color * vignette * scene.display.w * 0.78);
    color += (hash21(input.position.xy) - 0.5) * 0.012;
    return half4(half3(color),1);
}
