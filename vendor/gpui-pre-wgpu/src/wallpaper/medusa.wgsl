struct Scene { frame: vec4f, bounds: vec4f, clip: vec4f }
@group(0) @binding(0) var<uniform> scene: Scene;
@group(0) @binding(1) var linear: sampler;
@group(0) @binding(2) var plate: texture_2d<f32>;
@group(0) @binding(3) var layers: texture_2d<f32>;
const tau = 6.28318530718;
const across = vec2f(.886,.464);
const down = vec2f(-.464,.886);

@vertex fn vert(@builtin(vertex_index) n:u32) -> @builtin(position) vec4f {
    return vec4f(f32(n&1u)*4-1,f32(n>>1u)*4-1,0,1);
}
fn gauss(p:vec2f) -> f32 { return exp(-dot(p,p)); }
fn extra(p:vec2f) -> vec3f { return textureSampleLevel(layers,linear,p/1024.,0).rgb; }
fn pigment(p:vec2f) -> vec3f { return textureSampleLevel(plate,linear,p/vec2f(textureDimensions(plate)),0).rgb; }
fn beat(t:f32) -> f32 {
    let b = t*6.+.47*sin(t*2.)+.26*sin(t*3.+.4);
    return sin(b-.38*cos(b))+.13*sin(2.*b+.7);
}
fn current(p:vec2f,t:f32) -> vec2f {
    let d = p-vec2f(552,309);
    let y = dot(d,down);
    let x = dot(d,across);
    let span = x+.15*max(y,0.);
    let trail = smoothstep(10.,440.,y);
    let loose = smoothstep(0.,165.,y);
    let reach = max(0.,y);
    let lag = reach*.012;
    let squeeze = beat(t-.015-lag*.14);
    let pulse = beat(t-.075-.12*lag);
    let contraction = (1.-smoothstep(20.,204.,y))*(.047+.043*smoothstep(-135.,0.,y));
    let roll = sin(t*2.-reach*.007)+.34*sin(t*3.+.005*x);
    let flight = reach*(.0032+.0000021*reach);
    let wake = t-flight+.16*sin(.019*span)*loose;
    let bend = beat(wake);
    let follow = sin(4.*t-2.27*flight-.017*span+.47*sin(2.*wake));
    let flutter = sin(7.*wake-.013*span+.56*follow);
    let swing = 8.*sin(t+.6-.002*reach)+roll*(4.+4.5*trail);
    let dx = swing-x*contraction*squeeze+loose*((8.+4.*trail)*bend+6.*follow+2.7*flutter);
    let dy = 9.*cos(t-.005*reach)-pulse*(11.-trail*7.)+clamp(y+20.,-142.,56.)*.066*squeeze+
        x*.023*roll+loose*(3.2*cos(6.*wake)-2.3*bend+2.1*flutter);
    let zone = (1.-smoothstep(188.,284.,abs(span)))*smoothstep(-216.,-135.,y)*(1.-smoothstep(532.,663.,y));
    return (across*dx+down*dy)*zone;
}
fn school(p:vec2f,t:f32) -> vec3f {
    let side = select(-1.,1.,p.x>450.);
    let drift = side*(t*2.+side*.006*p.y)+.4*sin(t*3.);
    let sway = t*3.+p.x*.009+p.y*.013;
    let chase = vec2f(12.*sin(drift)+5.2*sin(sway)+side*4.*sin(t),6.*cos(drift)+3.*cos(sway));
    let q = p-chase;
    let flex = textureSampleLevel(layers,linear,q/1024.,0).a;
    let phase = q.x*.041+q.y*.064;
    let tail = 29.*t+phase+.64*sin(t*5.+phase)+.42*sin(t*3.-phase);
    let thrust = .68+.32*sin(4.*t+phase);
    let fins = flex*thrust*vec2f(1.7*side*cos(2.*tail),3.7*sin(tail));
    return extra(q-fins)*(.98+.11*sin(sway+2.*t));
}
fn snow(p:vec2f,t:f32,depth:f32) -> f32 {
    let cells = p/(41.+depth*31.);
    let flow = cells+vec2f(.46*sin(t+cells.y*.33)+.11*sin(t*3.+cells.x*.82),.54*cos(t+cells.x*.31)+.17*sin(t*2.));
    let id = floor(flow);
    let hash = fract(sin(vec3f(44.2,17.4,6.6)+dot(id,vec2f(16.1,74.9)))*3141.73);
    let r = (fract(flow)-.16-.68*hash.xy)*(53.-22.*depth);
    let light = .5+.5*sin(t*(2.+depth)+tau*hash.z+cells.y);
    return gauss(r)*light*hash.z*.32;
}
fn sea(pos:vec2f,p:vec2f,t:f32,scale:f32,mask:f32) -> vec3f {
    let surface = (1.-smoothstep(35.,132.,p.y));
    let ripple = vec2f(5.*sin(p.y*.062+t*3.+sin(p.x*.018+t))+3.*sin(p.x*.024-t*2.),1.8*cos(p.x*.041+t*4.+p.y*.064)+1.2*sin(p.x*.077-t*5.));
    let reef = 1.-smoothstep(752.,813.,p.y+.24*(p.x-320.));
    let q = p-mask*(current(p,t)*reef+surface*ripple);
    var c = pigment(pos+(q-p)*scale);
    if p.y>420. && p.y<779. {
        c += school((p-vec2f(487,470))*scale+select(vec2f(497,480),vec2f(487,470),scale==1.),t)*(1.-smoothstep(.17,.8,c.g))*mask;
    }
    let rel = q-vec2f(552,309);
    let u = dot(rel,across);
    let v = dot(rel,down);
    let ray = (p.x-485.)/(1.+p.y*.0011);
    let shimmer = sin(.037*ray+2.*t+1.6*sin(.011*ray-3.*t))+.45*sin(.091*ray-3.*t+sin(.019*ray+4.*t));
    let shaft = gauss((p-vec2f(480,45))/vec2f(225,284));
    let bio = smoothstep(.16,.76,c.g)*(1.-smoothstep(185.,243.,abs(u+.14*v)))*smoothstep(123.,188.,q.y);
    let arc = v+.003*u*u;
    let flash = pow(.5+.5*cos(t*3.-arc*.019+.42*sin(t*2.)),6.);
    let firefly = pow(.5+.5*cos(2.*t-.037*v+.015*u),14.);
    let radiance = (.054*beat(t)+.16*flash+.12*firefly-.035)*bio;
    let dust = snow(p,t,0.)+snow(p,t,1.);
    let caustic = .055*shimmer*shaft+.021*shimmer*smoothstep(730.,944.,p.y);
    let halo = gauss(rel/vec2f(171,133))*(.033*beat(t)+.037*flash);
    c += mask*(vec3f(.22,.91,1.)*(caustic+halo+dust)+vec3f(.8,.74,.56)*radiance);
    return c;
}
fn hearth(p:vec2f,t:f32,c:vec3f) -> vec3f {
    let d = p-vec2f(120,196);
    let ember = .48*sin(t*19.)+.26*sin(t*33.+1.2)+.18*cos(t*51.)+.3*sin(t*8.+1.);
    var color = c*(1.+vec3f(.087,.122,.075)*ember*gauss(d/vec2f(275,230)));
    if p.x>0. && p.x<240. && p.y>0. && p.y<240. {
        let rise = 1.-smoothstep(58.,211.,p.y);
        let w = p.y*.069+t*22.+.9*sin(p.x*.104+t*9.);
        let curl = sin(w)+.56*sin(1.7*p.y*.069+t*36.+p.x*.061);
        let tips = smoothstep(65.,94.,p.x)*smoothstep(-159.,-122.,-p.x);
        let gust = mix(sin(17.*t+p.x*.072),sin(11.*t+.76*sin(7.*t)+p.x*.039),tips);
        let shift = vec2f(4.3*curl+2.6*sin(t*12.+p.y*.03)+2.7*gust,8.*sin(t*13.+p.x*.091)+4.*sin(w+t*8.)+6.*gust);
        let flame = textureSampleLevel(layers,linear,(p-rise*shift)/1024.,0);
        color = color*(1.-flame.a)+flame.rgb*(1.+.098*ember+.066*curl);
    }
    return color;
}
@fragment fn frag(@builtin(position) coord:vec4f) -> @location(0) vec4f {
    if any(coord.xy<scene.clip.xy) || any(coord.xy>=scene.clip.zw) { discard; }
    let size = vec2f(textureDimensions(plate));
    let pos = (coord.xy-scene.bounds.xy)/scene.bounds.zw*size;
    let wide = size.x>3500.;
    let t = tau*fract(scene.frame.z/20.);
    let scale = select(1.092,1.,wide);
    let p = (pos-select(vec2f(2137,780),vec2f(2507,730),wide))/scale+vec2f(487,470);
    let f = pos-select(vec2f(310,1160),vec2f(810,1030),wide);
    let radius = length((p-vec2f(487,478))*vec2f(1.,.945));
    var c = pigment(pos);
    if radius<442. {
        let lamps = min(distance(p,vec2f(125,215)),distance(p,vec2f(836,168)));
        let barrel = length(vec2f(max(0.,792.-p.x),p.y-614.-.41*max(0.,p.x-790.)));
        let bevel = mix(1.,smoothstep(119.,148.,p.x-.43*(p.y-658.)),smoothstep(565.,613.,p.y));
        let mask = (1.-smoothstep(411.,442.,radius))*smoothstep(67.,105.,lamps)*smoothstep(select(54.,47.,wide),select(62.,59.,wide),barrel)*bevel;
        c = sea(pos,p,t,scale,mask);
    } else if abs(f.x-120.)<895. {
        c = hearth(f,t,c);
    }
    return vec4f(saturate(c)*scene.frame.w,1.);
}
