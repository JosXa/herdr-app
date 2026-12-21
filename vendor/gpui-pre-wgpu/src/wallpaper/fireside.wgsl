struct Scene { frame: vec4f, bounds: vec4f, clip: vec4f }
@group(0) @binding(0) var<uniform> scene: Scene;
@group(0) @binding(1) var linear: sampler;
@group(0) @binding(2) var plate: texture_2d<f32>;
@group(0) @binding(3) var masks: texture_2d<f32>;
@group(0) @binding(4) var randoms: texture_2d<f32>;
@group(0) @binding(5) var ears: texture_2d<f32>;
const tau = 6.28318530718;

@vertex fn vert(@builtin(vertex_index) n:u32) -> @builtin(position) vec4f {
    return vec4f(f32(n&1u)*4-1,f32(n>>1u)*4-1,0,1);
}
fn glow(p:vec2f) -> f32 {return exp(-dot(p,p));}
fn painting(p:vec2f) -> vec3f {
    let extent = vec2f(textureDimensions(plate));
    return textureSampleLevel(plate,linear,clamp(p,vec2f(.5),extent-.5)/extent,0).rgb;
}
fn noise(p:vec2f) -> vec4f {
    let f = fract(p);
    return textureSampleLevel(randoms,linear,(floor(p)+.5+f*f*(3.-2.*f))/256.,0);
}
fn flurry(p:vec2f,t:f32,cells:f32,radius:f32,seed:f32) -> f32 {
    let s = t*tau;
    let pos = p/vec2f(126,107)-vec2f(.36*sin(s+seed)+.16*sin(3.*s),t*cells);
    let tile = floor(pos);
    let r = noise(vec2f(tile.x+seed,fract(tile.y/cells+.001)*cells+seed));
    let phase = tau*r.y+2.*s+3.*r.x;
    let offset = vec2f(.112*sin(phase)+.045*sin(3.*s+r.w*tau),.052*cos(phase));
    let d = (fract(pos)-.5-(r.xy-.5)*vec2f(.56,.73)-offset)*vec2f(126,107);
    let q = d/(radius*(.54+.77*r.z));
    return (.62+.38*r.w)*(.76+.24*sin(phase*2.))*(.67*glow(q)+.33*glow(q*.57));
}
fn snowfall(p:vec2f,t:f32) -> f32 {
    return .23*flurry(p*1.52,t,13.,1.85,13.)+.41*flurry(p,t,16.,1.93,71.)+.32*flurry(p*.54,t,10.,2.,131.);
}
fn current(p:vec2f,t:f32) -> vec4f {
    let a = fract(t);
    let b = fract(t+.5);
    return mix(noise(p+vec2f(0,a*5.)),noise(p+vec2f(0,b*5.)),.5+.5*cos(a*tau))-.5;
}
fn flames(p:vec2f,d:vec2f,t:f32,k:f32,weight:f32,fuel:f32) -> vec3f {
    let s = t*tau;
    let h = smoothstep(-8.,168.,-d.y);
    let updraft = current(d/vec2f(37,71),t*11.);
    let curls = current(d/vec2f(17,34)+.5*updraft.xy,t*17.);
    let fine = current(d/vec2f(9,19),t*21.);
    let sway = 8.*sin(7.*s+.018*d.y)+6.*cos(13.*s+.04*d.y);
    let bend = updraft.x*22.+curls.x*7.+fine.y*2.+sway*h;
    let rise = updraft.z*20.+curls.y*11.+fine.x*3.+h*(fuel*21.-19.);
    let joint = smoothstep(4.,17.,abs(d.x+73.));
    let displacement = vec2f(bend,rise)*weight*joint;
    let moved = painting(p+displacement*k);
    let still = painting(p);
    let wall = vec3f(108.,49.,25.)+vec3f(.52,.202,.003)*(d.y+180.)+vec3f(.17,.05,0.)*d.x;
    let clean = mix(still,wall/255.,smoothstep(.013,.079,still.r-wall.r/255.));
    let depth = d.y+displacement.y;
    let coverage = smoothstep(.075,.263,moved.r-(wall.r+.52*displacement.y)/255.)*smoothstep(-188.,-181.,depth);
    let color = mix(moved,mix(clean,moved,coverage),1.-smoothstep(-80.,-46.,d.y));
    let licks = weight*(.55*updraft.w+.33*curls.z+.14*fine.z);
    return color+vec3f(.17,.28,.16)*licks*smoothstep(.57,.98,color.r);
}
fn tongue(p:vec2f,tip:vec2f,size:vec2f,s:f32,cycles:f32) -> vec2f {
    let d = (p-tip)/size;
    let phase = s*cycles+cycles*3.4;
    let swell = .5+.31*sin(phase+d.y)+.19*sin(phase+s*13.+1.+d.y*1.5);
    let turn = .22*sin(cycles+s*17.+d.y*3.)+.15*sin(phase+d.y*2.);
    return glow(d)*size*vec2f(turn,.91*swell);
}
fn kindling(p:vec2f,s:f32,c:vec3f) -> vec3f {
    let wide = textureDimensions(plate).x>3500u;
    let q = (p-select(vec2f(2668,1139),vec2f(2910,960),wide))/select(1.13,1.,wide);
    var upper = tongue(q,vec2f(52,30),vec2f(5.5,14),s,32.);
    upper += tongue(q,vec2f(60,35),vec2f(5.,11),s,23.);
    upper += tongue(q,vec2f(72,28),vec2f(6.,14),s,29.);
    upper += tongue(q,vec2f(87,3),vec2f(8.,17),s,19.);
    let r = select((p-vec2f(2663,1134))/vec2f(1.18,1.18),q,wide);
    let tips = r-select(vec2f(2,3),vec2f(0),wide);
    var lower = tongue(tips,vec2f(14,102),vec2f(5.,8),s,28.);
    lower += tongue(tips,vec2f(34,96),vec2f(6.,11),s,21.);
    lower += tongue(tips,vec2f(47,86),vec2f(6.,11),s,34.);
    lower += tongue(tips,vec2f(63,60),vec2f(7.,14),s,26.);
    lower += tongue(tips,vec2f(78,79),vec2f(5.,10),s,33.);
    lower += tongue(tips,vec2f(89,75),vec2f(5.,10),s,24.);
    let lifted = painting(p+(upper+lower)*select(1.15,1.,wide));
    let bright = smoothstep(.44,.67,lifted.g)*smoothstep(.76,.97,lifted.r);
    return mix(c,max(c,lifted),bright*smoothstep(.02,.85,length(upper+lower)));
}
fn cinders(d:vec2f,t:f32) -> vec3f {
    var light = vec3f(0.);
    for (var i=0; i<10; i++) {
        let r = noise(vec2f(f32(i)*11.,83.));
        let age = fract(t*(6.+floor(r.w*7.))+r.y);
        let pulse = sin(age*3.14159265);
        let z = t*tau;
        let x = -138.+r.x*139.+pulse*(15.*sin(3.*z+r.z*12.)+9.*cos(7.*z+age*7.));
        let y = -8.-age*(94.+r.z*92.+16.*sin(z*2.+r.x*tau));
        let q = (d-vec2f(x,y))/vec2f(.95+.69*r.z,1.42+1.23*r.w);
        let flicker = .66+.34*sin(z*31.+r.x*31.);
        light += vec3f(1,.58,.18)*pulse*pulse*flicker*(glow(q)+.17*glow(.31*q));
    }
    return light;
}
fn candle(p:vec2f,d:vec2f,k:f32,s:f32,c:vec3f) -> vec3f {
    let lean = sin(s*8.)*2.6+cos(s*13.)*1.3+sin(s*31.)*.82;
    let heat = .52*sin(s*9.)+.36*cos(s*22.)+.21*sin(s*39.);
    let edge = (1.-smoothstep(11.,21.,abs(d.x)))*(1.-smoothstep(43.,52.,-d.y));
    let tip = edge*smoothstep(0.,36.,-d.y);
    let color = mix(c,painting(p+k*tip*vec2f(lean,-3.3*heat)),edge);
    return color+vec3f(.09,.062,.025)*heat*glow((d+vec2f(0,14))/vec2f(57,61))*color.r;
}
fn flick(t:f32) -> f32 {
    return smoothstep(0.,.145,t)-1.24*smoothstep(.145,.36,t)+.24*smoothstep(.36,.59,t);
}
fn ear(p:vec2f,offset:vec2f,wide:bool,time:f32,still:vec3f) -> vec3f {
    let far = p.x > select(1860.,2160.,wide);
    let nearRoot = select(vec2f(1791,1510),vec2f(2098,1277),wide);
    let farRoot = select(vec2f(1914,1510),vec2f(2212,1280),wide);
    let root = select(nearRoot,farRoot,far);
    let d = p-root;
    let height = select(-d.y,d.x*.71-d.y*.71,far);
    let flex = smoothstep(0.,42.,height);
    let left = flick(time-2.8)+.39*flick(time-3.24)+.58*flick(time-14.19);
    let right = .57*flick(time-2.96)+flick(time-13.98)+.27*flick(time-14.42);
    let angle = select(.128*left,-.155*right,far)*flex;
    if abs(angle)<.00001 { return still; }
    let q = root + d*cos(angle) + vec2f(-d.y,d.x)*sin(angle);
    let size = vec2f(textureDimensions(ears));
    let backdrop = textureSampleLevel(ears,linear,offset/size,0);
    let coverage = textureSampleLevel(ears,linear,clamp(offset+q-p,vec2f(.5),size-.5)/size,0).a;
    let moved = mix(backdrop.rgb,painting(q),coverage);
    return mix(still,moved,smoothstep(0.,1.4,length(q-p)));
}
@fragment fn frag(@builtin(position) coord:vec4f) -> @location(0) vec4f {
    if any(coord.xy<scene.clip.xy) || any(coord.xy>=scene.clip.zw) { discard; }
    let extent = vec2f(textureDimensions(plate));
    let p = (coord.xy-scene.bounds.xy)/scene.bounds.zw*extent;
    let wide = extent.x>3500.;
    let t = fract(scene.frame.z/20.);
    let s = t*tau;
    let m = textureSampleLevel(masks,linear,p/extent,0).rgb;
    var c = painting(p);
    let offset = p-select(vec2f(1726,1398),vec2f(2032,1176),wide);
    if all(offset>=vec2f(0)) && all(offset<vec2f(textureDimensions(ears))) {
        c = ear(p,offset,wide,t*20.,c);
    }
    if m.r>0. {
        let sky = 1.-smoothstep(223.,335.,p.y);
        let star = smoothstep(.47,.95,c.b)*sky;
        let shimmer = sin(5.*s+p.x*.082+p.y*.037)*sin(2.*s+p.y*.011);
        c += m.r*(vec3f(.68,.85,1.)*snowfall(p,t)+star*shimmer*.21);
    }
    if m.g>0. {
        let phase = fract(5.*t+.038*sin(s)+.023*sin(2.*s));
        let breath = smoothstep(0.,.354,phase)-smoothstep(.354,.916,phase);
        let lift = breath*(5.9+.52*sin(2.*s))*select(1.16,1.,wide);
        c = painting(p+vec2f(.21,1.)*m.g*lift);
    }
    let k = select(1.15,1.,wide);
    let d = (p-select(vec2f(2831,1169),vec2f(3051,993),wide))/k;
    if all(abs(d)<vec2f(527,405)) {
        let fuel = .38*sin(7.*s)+.29*sin(13.*s+1.7)+.21*cos(23.*s)+.127*sin(39.*s+.54);
        if m.b>0. { c = flames(p,d,t,k,m.b,fuel); }
        if d.x > -157. && d.x < -32. && d.y > -66. && d.y < 90. {
            c = kindling(p,s,c);
        }
        if d.x > -182. && d.x < 32. && d.y > -188. && d.y < -10. {
            c += cinders(d,t)*smoothstep(-188.,-162.,d.y)*(1.-smoothstep(-38.,-12.,d.y));
        }
        let bounce = glow((d+vec2f(70,0))/vec2f(204,207))*smoothstep(-354.,-282.,d.x)*(1.-smoothstep(191.,245.,d.y));
        let coals = glow((d-vec2f(-73,109))/vec2f(143,27))*smoothstep(.42,.93,c.r);
        let coalHeat = sin(s*11.+d.x*.075)+.62*cos(s*17.+d.y*.12);
        c += vec3f(.95,.62,.27)*c.r*(bounce*fuel*.128+coals*coalHeat*.127);
    }
    let wick = (p-select(vec2f(290,1453),vec2f(730,1220),wide))/k;
    if all(abs(wick)<vec2f(152)) { c = candle(p,wick,k,s,c); }
    return vec4f(saturate(c)*scene.frame.w,1.);
}
