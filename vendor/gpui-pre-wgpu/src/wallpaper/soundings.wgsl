struct Scene { frame: vec4f, bounds: vec4f, clip: vec4f }
@group(0) @binding(0) var<uniform> scene: Scene;
@group(0) @binding(1) var linear: sampler;
@group(0) @binding(2) var plate: texture_2d<f32>;
@group(0) @binding(3) var randoms: texture_2d<f32>;
const extent = vec2f(1934,813);
const lens = vec2f(1404.0,190.0);
const tau = 6.28318530718;
const honey = vec3f(1,.696,.347);

@vertex fn vert(@builtin(vertex_index) n:u32) -> @builtin(position) vec4f {
    return vec4f(f32(n&1u)*4-1,f32(n>>1u)*4-1,0,1);
}
fn painting(p:vec2f) -> vec3f {
    return textureSampleLevel(plate,linear,clamp(p/extent,vec2f(.0003),vec2f(.9997)),0).rgb;
}
fn noise(p:vec2f) -> vec4f {
    let f = fract(p);
    return textureSampleLevel(randoms,linear,(floor(p)+.5+f*f*(3.-2.*f))/512.,0);
}
fn sq(x:f32) -> f32 {return x*x;}
fn glow(p:vec2f) -> f32 {return exp(-dot(p,p));}
fn puff(p:vec2f, v:vec2f, t:f32) -> vec4f {
    let a = fract(t);
    let b = fract(t+.5);
    return mix(noise(p-v*a),noise(p-v*b),sq(cos(3.14159265*a)))-.5;
}
fn mist(p:vec2f,t:f32) -> f32 {
    let q = p/vec2f(177,64);
    let warp = puff(q,vec2f(1.45,.16),t).xy;
    let l = puff(q*2.7+warp*1.35,vec2f(3.9,.45),t).z;
    let s = puff(q*7.+warp*2.5+l,vec2f(10,1.15),t).w;
    return clamp(.5+warp.x*.73+l*.46+s*.22,0.,1.);
}
fn shaft(p:vec2f, source:vec2f, dir:vec2f, density:f32, paint:vec3f) -> f32 {
    let off = p-source;
    let v = vec2f(dir.x,0)+dir.y*(source-vec2f(967,589))/1550.;
    let axis = normalize(v);
    let along = dot(off,axis);
    let across = dot(off,vec2f(axis.y,-axis.x));
    let run = abs(along)/length(v);
    let depth = 1.+along*dir.y/(1550.*length(v));
    let width = 8.*max(depth,.1)+run*.046;
    let edge = abs(across)/width;
    let range = run/max(depth,.04);
    let forward = sign(along)*dir.y;
    let veil = (.4+density*.74)*(.9+.42*forward);
    let beam = .36*(1.-smoothstep(.65,1.23,edge))+.38*exp(-sq(edge))+.15*exp(-.15*sq(edge))+.16*exp(-sq(edge*3.8))+.07*exp(-sq((edge-.68)*10.));
    let wall = 1.-smoothstep(414.,445.,p.x);
    let facade = .91+.00037*(p.x-250.)+.04*sin(p.x*.024);
    let occlusion = smoothstep(facade-.085,facade+.065,depth);
    let bounced = wall*glow(vec2f((depth-facade)/.066,edge))*(paint.g*6.+paint.r*3.);
    let tower = 1.-smoothstep(37.,46.,abs(off.x));
    let gallery = (1.-smoothstep(55.,65.,abs(off.x)))*smoothstep(16.,30.,off.y)*(1.-smoothstep(53.,82.,off.y));
    let blocked = max(tower,gallery)*smoothstep(4.,22.,off.y)*(1.-smoothstep(-.4,.05,forward));
    return (1.-blocked)*(beam*veil*mix(1.,occlusion,wall)+bounced)*exp(-range*.00087)*smoothstep(13.,44.,abs(along))*smoothstep(.02,.3,depth);
}
fn storm(t:f32) -> f32 {
    let s = t*24.-8.7;
    return .48*exp(-sq(s/.21))+.94*exp(-sq((s-.46)/.33))+.28*exp(-sq((s-.98)/.55));
}
fn drift(p:vec2f, h:f32, phase:f32) -> vec3f {
    let y = p.y-(phase-.5)*(.66+h*.06);
    return painting(vec2f(p.x,812.8-abs(812.8-y)));
}
fn water(p:vec2f, t:f32, bank:f32, dir:vec2f, flare:f32) -> vec3f {
    let h = p.y-bank;
    let scale = sqrt(max(h,0.)/216.);
    let pos = vec2f((p.x-967.)/(.75+scale*.25), 430.*log(1.+h/62.));
    let swell = puff(pos/vec2f(58,21),vec2f(2,5),t*2.);
    let wave = puff(pos/vec2f(23,8)+swell.xy*.83,vec2f(-2.7,6),t*3.+.24);
    let wind = puff(pos/vec2f(8,3.8)+wave.xy*.6,vec2f(5,6),t*4.+.55);
    let slope = swell.xy*.68+wave.zw*.49+wind.xy*.29;
    let displacement = scale*slope*vec2f(27,6);
    let group = .19*sin(t*tau*2.-p.x*.009+pos.y*.009)+.105*cos(t*tau*5.+p.x*.014);
    let phase = fract(t*11.+p.x*.0012+swell.x*.18+group);
    let tint = drift(p+displacement,h,phase);
    let split = drift(p+scale*(swell.zw+wind.zw*.34)*vec2f(31.,5.),h,fract(phase+.5));
    let base = mix(tint,split,sq(cos(phase*3.14159265)));
    let line = p.x-1404.+slope.x*137.;
    let wick = exp(-sq(line/42.))*smoothstep(.08,.51,slope.y);
    let path = shaft(vec2f(p.x+slope.x*170.,1178.-p.y+slope.y*262.),lens,dir,.5,base);
    let sky = glow(vec2f((p.x-860.+slope.x*180.)/192.,h/195.))*storm(t);
    let gold = smoothstep(.015,.25,base.r-base.b)*exp(-sq(line/133.));
    return base*(1.+slope.y*.19+gold*(flare*.38-.16))+honey*(wick*(.16+.31*flare)+path*.17)+sky*vec3f(.17,.21,.34)*(base.b+.08+wind.x*.16);
}
@fragment fn frag(@builtin(position) coord:vec4f) -> @location(0) vec4f {
    if any(coord.xy<scene.clip.xy) || any(coord.xy>=scene.clip.zw) { discard; }
    let p = (coord.xy-scene.bounds.xy)/scene.bounds.zw*extent;
    let t = scene.frame.z/24.;
    let theta = tau*t-.045;
    let dir = vec2f(cos(theta),sin(theta));
    let flare = .78*exp(-sq((dir.x+.282*dir.y)/.235));
    let bank = 590.+9.*smoothstep(1017.,1052.,p.x);
    var c = painting(p);
    if p.y>bank {
        c = mix(c,water(p,t,bank,dir,flare),smoothstep(0.,8.,p.y-bank));
    } else {
        let d = p-lens;
        let air = mist(p,t);
        let halo = glow(d/vec2f(74,61))*.12+glow(d/vec2f(171,133))*.04;
        let glass = glow(d/vec2f(37,18))*smoothstep(.14,.7,c.r);
        let lit = shaft(p,lens,dir,air,c);
        let haze = glow((p-vec2f(603,545))/vec2f(527,60));
        let clouds = glow((p-vec2f(922,218))/vec2f(169,127))+.18*glow((p-vec2f(997,300))/vec2f(215,155));
        let flash = storm(t)*clouds;
        c += flash*vec3f(.50,.60,.84)*max(c.b-.08,0.);
        c += vec3f(.11,.225,.32)*haze*(air-.33)*smoothstep(0.,12.,bank-p.y);
        c += honey*(lit*.302+halo*(.83+flare*2.05)+glass*(flare*.36-.045));
    }
    return vec4f(saturate(c)*scene.frame.w,1.);
}
