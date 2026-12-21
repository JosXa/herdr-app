struct Scene { frame: vec4f, bounds: vec4f, clip: vec4f }
@group(0) @binding(0) var<uniform> scene: Scene;
@group(0) @binding(1) var linear: sampler;
@group(0) @binding(2) var plate: texture_2d<f32>;
@group(0) @binding(3) var randoms: texture_2d<f32>;
@group(0) @binding(4) var current: texture_2d<f32>;
const tau = 6.28318530718;
const ice = vec3f(.59,.93,1.);
const gold = vec3f(1.,.61,.26);

@vertex fn vert(@builtin(vertex_index) n:u32) -> @builtin(position) vec4f {
    return vec4f(f32(n&1u)*4-1,f32(n>>1u)*4-1,0,1);
}
fn sq(x:f32) -> f32 { return x*x; }
fn bell(d:vec2f) -> f32 { return exp(-dot(d,d)); }
fn paint(uv:vec2f) -> vec3f {
    let edge = .5/vec2f(textureDimensions(plate));
    return textureSampleLevel(plate,linear,clamp(uv,edge,1.-edge),0).rgb;
}
fn noise(p:vec2f) -> vec4f {
    let f = fract(p);
    return textureSampleLevel(randoms,linear,(floor(p)+.5+f*f*(3.-2.*f))/512.,0)-.5;
}
fn roll(p:vec2f,v:vec2f,t:f32) -> vec4f {
    let a = fract(t);
    return mix(noise(p-a*v),noise(p-fract(a+.5)*v),sq(cos(a*3.14159265)));
}
fn stream(c:vec3f,uv:vec2f,dx:vec2f,m:vec4f,t:f32) -> vec3f {
    let s = m.y;
    let far = select(0.,1.,s<10.);
    let fall = smoothstep(163.,330.,s);
    let along = vec2f(cos(m.z),sin(m.z));
    let normal = vec2f(-along.y,along.x);
    let bend = max(0.,s-155.);
    let travel = s-bend+124.*log(1.+bend/124.);
    let lane = (m.x-.5)*85.;
    let cycles = select(vec3f(5,11,19),vec3f(2,4,7),s<10.);
    let vein = roll(vec2f(lane/13.,travel/23.),vec2f(0,16),t*cycles.x);
    let filament = roll(vec2f(lane/4.,travel/9.)+vein.xy*.8,vec2f(0,19),t*cycles.y);
    let lace = roll(vec2f(lane/1.9,travel/4.7)+filament.zw*.57+vein.xy,vec2f(0,21),t*cycles.z);
    let ripple = vein.x*.52+filament.x*.4+lace.x*.22;
    let edge = smoothstep(.015,.13,c.b-c.r+.03)*smoothstep(.055,.19,c.g);
    let weight = smoothstep(.02,.95,m.w)*mix(edge,.97,fall);
    let shift = normal*(vein.z*3.+filament.z*1.2+lace.y*.63)+along*(vein.w*6.+filament.w*2.)*(.6+fall);
    let water = paint(uv+dx*shift*weight);
    let shine = smoothstep(.15,.38,ripple)*(.55+.45*filament.w);
    let silk = .105*vein.y+.13*filament.y+.08*lace.y;
    let glint = smoothstep(.24,.47,filament.x*.74+lace.z*.32+vein.x*.29);
    return mix(c,water*(.927+silk)+ice*(shine*.46+silk*.42+glint*.26),weight*(1.-.27*far));
}
fn shallows(p:vec2f,uv:vec2f,dx:vec2f,c:vec3f,t:f32) -> vec3f {
    let mask = textureSampleLevel(current,linear,(p+vec2f(750,0))/vec2f(1400,900),0).r;
    let coverage = mask*smoothstep(.03,.14,c.g-c.r);
    if coverage<.001 { return c; }
    let depth = smoothstep(324.,355.,p.y)+smoothstep(392.,417.,p.y);
    let slope = select(.033,select(.091,.22,p.y>400.),p.y>340.);
    let channel = vec2f(p.x,p.y-slope*p.x);
    let group = roll(channel/vec2f(27,5),vec2f(9,0),t*(3.+floor(depth+.5)));
    let fleck = roll(channel/vec2f(11,1.45)+group.xy*.43,vec2f(13,0),t*(5.+2.*floor(depth+.5)));
    let wave = group.x*.37+fleck.z*.68;
    let flash = smoothstep(.185,.39,wave);
    let shift = vec2f(4.*group.y,.95*fleck.y+1.4*group.w);
    let base = paint(uv+dx*shift*coverage);
    return mix(c,base*(.919+.14*wave)+ice*(flash*.415+.062*wave),coverage);
}
fn axis(y:f32) -> f32 {
    return textureSampleLevel(current,linear,vec2f(745.5,clamp(y,.5,198.5))/vec2f(1400,900),0).r;
}
fn carry(p:vec2f,uv:vec2f,dx:vec2f,offset:f32,lift:f32) -> vec3f {
    let y = p.y+lift;
    return paint(uv+dx*vec2f(axis(y)+offset-p.x,lift));
}
fn chimney(p:vec2f,uv:vec2f,dx:vec2f,c:vec3f,t:f32) -> vec3f {
    let h = 192.-p.y;
    let base = smoothstep(0.,26.,h);
    let fade = smoothstep(13.,83.,p.y);
    let w = tau*t;
    let air = roll(p/vec2f(26,36),vec2f(2,-6),t*2.);
    let bend = 10.*sin(h*.072-w*3.-1.4)+3.6*sin(h*.118-w*5.+1.)+5.*air.y;
    let x = mix(axis(p.y),566.+h*.166+bend,base*fade);
    let spread = 19.+h*.28;
    let distance = min(abs(p.x-x),abs(p.x-axis(p.y)));
    let envelope = (1.-smoothstep(spread*.74,spread*1.46,distance))*smoothstep(0.,7.,h)*smoothstep(1.,56.,p.y);
    let phase = fract(t*6.);
    let lift = 43.*smoothstep(0.,53.,h)*fade;
    let offset = p.x-x+air.x*3.*base;
    let a = carry(p,uv,dx,offset,(phase-.5)*lift);
    let b = carry(p,uv,dx,offset,(fract(phase+.5)-.5)*lift);
    return mix(c,mix(a,b,sq(cos(phase*3.14159265))),envelope);
}
fn bowl(p:vec2f,uv:vec2f,dx:vec2f,t:f32) -> vec3f {
    let d = (p-vec2f(716,760))*vec2f(1,4.8);
    let r = length(d);
    let wind = roll(p/vec2f(37,6),vec2f(-5,3),t*3.);
    let facets = roll(p/vec2f(13,2.4)+wind.xy*.6,vec2f(6,5),t*5.);
    let a = r+wind.x*8.+facets.x*3.;
    let crest = sin(a*.096-tau*t*32.+wind.z*.8)+.53*sin(a*.157-tau*t*49.);
    let swell = exp(-r/305.);
    let reflection = bell(d/vec2f(58,410));
    let slope = wind.xy*.66+facets.xy*.43;
    let shift = vec2f(10.,2.1)*slope*(.9+reflection)+d/max(1.,r)*vec2f(5,1.45)*crest*swell;
    let water = paint(uv+dx*shift);
    let broken = smoothstep(.58,1.38,crest+facets.z*.84)*swell;
    let foam = bell(d/vec2f(61,42));
    return water*(1.+slope.x*.29)+ice*(broken*(.17+.28*wind.w)+reflection*facets.y*.16+foam*(.05+facets.z*.21));
}
fn splash(p:vec2f,t:f32) -> f32 {
    let spray = roll(p/vec2f(5,2.4),vec2f(1,-8),t*6.);
    let lip = p.y-759.-.074*(p.x-717.)+spray.w*5.;
    var light = bell(vec2f((p.x-716.)/53.,lip/8.))*(.12+spray.z*.28+spray.x*.18);
    for (var i=0; i<14; i++) {
        let seed = noise(vec2f(f32(i)*13.,27.))+.5;
        let age = fract(t*(23.+floor(seed.x*21.))+seed.w);
        let side = select(1.,-1.,i%2==0);
        let launch = vec2f(715.+side*(12.+17.*seed.z),760.+side*2.);
        let arc = vec2f(side*(9.+37.*seed.x)*age,age*(age-1.)*(24.+76.*seed.y));
        let drop = (p-launch-arc)/vec2f(.65+seed.y*.67,1.+abs(age-.5)*1.8);
        light += bell(drop)*(.21+.21*seed.w)*sin(age*3.14159265);
    }
    return light;
}
fn star(p:vec2f,phase:f32) -> f32 {
    let pulse = sin(phase)*.5+.5;
    return (sq(pulse)-.26)*(.18*bell(p/12.)+.32*bell(p/3.));
}
@fragment fn frag(@builtin(position) coord:vec4f) -> @location(0) vec4f {
    if any(coord.xy<scene.clip.xy) || any(coord.xy>=scene.clip.zw) { discard; }
    let uv = (coord.xy-scene.bounds.xy)/scene.bounds.zw;
    let size = vec2f(textureDimensions(plate));
    let small = size.x<3500.;
    let dx = select(1.,.911116,small)/size;
    let p = (uv*size-select(vec2f(0),vec2f(-237.36,247.79),small))/(dx*size)-vec2f(1800,550);
    let t = fract(scene.frame.z/20.);
    let w = tau*t;
    var c = paint(uv);
    if all(p>vec2f(1)) && all(p<vec2f(1399,899)) {
        let m = textureSampleLevel(current,linear,p/vec2f(1400,900),0);
        if m.w>.001 {
            c = stream(c,uv,dx,m,t);
        } else if m.w<-.001 {
            c = mix(c,bowl(p,uv,dx,t),smoothstep(.01,.97,-m.w));
        }
        if p.x<636. && p.y>259. && p.y<490. {
            c = shallows(p,uv,dx,c,t);
        }
        if abs(p.x-715.)<110. && abs(p.y-758.)<36. {
            c += ice*splash(p,t);
        }
    }
    if p.y<330. && p.x > -1100. && p.x<1100. {
        let h = 192.-p.y;
        if h>0. && h<196. && abs(p.x-598.)<117. {
            c = chimney(p,uv,dx,c,t);
        }
        let mist = bell((p-vec2f(-230,133))/vec2f(398,69))+bell((p-vec2f(357,182))/vec2f(175,76))+bell((p-vec2f(732,165))/vec2f(141,78));
        let air = roll(p/vec2f(121,46),vec2f(3,.23),t);
        let veil = roll(p/vec2f(43,17)+air.zw,vec2f(4,.3),t*2.);
        c += ice*mist*(air.x*.094+veil.x*.052)*smoothstep(.05,.24,c.b);
        if p.y<0. {
            c += gold*(star(p-vec2f(-668,-66),3.*w)+star(p-vec2f(-568,-68),2.*w+2.)+
                star(p-vec2f(292,-155),4.*w+3.1)+star(p-vec2f(566,-96),3.*w+4.4));
            c += ice*star(p-vec2f(62,-120),5.*w+2.);
        }
        let hearth = .6*sin(3.*w)+.28*sin(7.*w+1.6)+.19*cos(11.*w);
        c += gold*hearth*bell((p-vec2f(572,253))/vec2f(36,24))*(.04+.17*c.r);
    }
    let flame = p-vec2f(-1530,295);
    if abs(flame.x)<310. {
        let flicker = .48*sin(w*9.)+.33*sin(w*17.+1.4)+.19*cos(w*33.)+.1*sin(w*49.);
        let tip = smoothstep(5.,83.,-flame.y)*bell((flame+vec2f(0,66))/vec2f(25,42));
        c = mix(c,paint(uv+dx*tip*vec2f(5.*sin(7.*w)+3.*flicker,9.*flicker)),tip);
        c += gold*flicker*(.055+.17*c.r)*bell(flame/vec2f(151,187));
    }
    if p.x>1140. {
        let lamp = .46*sin(w*6.)+.27*cos(w*15.)+.22*sin(w*21.+1.)+.1*cos(w*37.);
        let halo = bell((p-vec2f(1491,120))/vec2f(145,151))+.72*bell((p-vec2f(1510,402))/vec2f(79,233));
        c += gold*lamp*halo*(.015+.21*c.r);
    }
    return vec4f(saturate(c)*scene.frame.w,1);
}
