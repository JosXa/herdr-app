struct Scene { frame: vec4f, bounds: vec4f, clip: vec4f }
@group(0) @binding(0) var<uniform> scene: Scene;
@group(0) @binding(1) var linear: sampler;
@group(0) @binding(2) var plate: texture_2d<f32>;
@group(0) @binding(3) var masks: texture_2d<f32>;
@group(0) @binding(4) var grain: texture_2d<f32>;
@group(0) @binding(5) var head: texture_2d<f32>;
const tau = 6.28318530718;
const copper = vec3f(1,.74,.46);
const ice = vec3f(.51,.81,1);

@vertex fn vert(@builtin(vertex_index) n:u32) -> @builtin(position) vec4f {
    return vec4f(f32(n&1u)*4-1,f32(n>>1u)*4-1,0,1);
}
fn sq(x:f32) -> f32 { return x*x; }
fn bell(x:f32) -> f32 { return exp(-x*x); }
fn noise(p:vec2f) -> vec4f {
    let f = fract(p);
    return textureSampleLevel(grain,linear,(floor(p)+.5+f*f*(3.-2.*f))/512.,0);
}
fn flow(p:vec2f,v:vec2f,t:f32) -> vec4f {
    let a = fract(t);
    let b = fract(t+.5);
    return mix(noise(p-v*a),noise(p-v*b),sq(cos(3.14159265*a)))-.5;
}
fn rain(p:vec2f,t:f32,cell:vec2f,width:f32,tail:f32,speed:f32,seed:f32) -> f32 {
    let x = (p.x+.027*p.y)/cell.x+seed;
    let lane = floor(x);
    let rate = noise(vec2f(lane,seed));
    let y = p.y/cell.y-t*16.*(speed+floor(rate.r*4.))+rate.g*16.;
    let key = noise(vec2f(lane, floor(y)-16.*floor(y/16.)+seed));
    let d = (fract(x)-.13-.74*key.x)*cell.x;
    let h = (fract(y)-.5)*cell.y;
    let blur = width*(.74+.55*key.y);
    let k = h/(tail*(.62+.72*key.z));
    return bell(d/blur)*bell(k)*(1.+.55*k)*sq(key.w)*(1.-smoothstep(.38,.5,abs(fract(y)-.5)));
}
fn steam(p:vec2f,t:f32) -> f32 {
    let h = 845.-p.y;
    let r = h/146.;
    let x = p.x-1566.-95.*r*r;
    let q = vec2f(x,h);
    let rolls = flow(q/37.,vec2f(.5,6.8),t*8.);
    let eddy = flow(q/19.+rolls.xy*1.35,vec2f(-.5,10.),t*10.);
    let fine = flow(q/9.+eddy.zw*1.18+rolls.xy*2.,vec2f(0,15.),t*14.);
    let lace = flow(q/4.+fine.zw*1.6+eddy.xy*2.,vec2f(0,22),t*18.);
    let drift = (rolls.x*62.+eddy.z*30.+fine.w*14.+lace.z*4.)*(.46+r);
    let u = (x+drift)/(29.+r*31.);
    let folds = .78+.45*eddy.y+.38*fine.y+.32*lace.x;
    let curl = bell((u+eddy.x*.73)*1.3)+.43*bell((abs(u+rolls.w)-.75)*7.5)+.28*bell((u+fine.z*.68+rolls.w)*8.);
    let canopy = 701.+max(0.,p.x-1550.)*.043;
    let limit = 1.-smoothstep(79.,117.,abs(x));
    return limit*folds*curl*smoothstep(0.,3.,h)*smoothstep(0.,32.,p.y-canopy)*(.57-.31*r);
}
fn drip(p:vec2f,start:vec2f,cycles:f32,seed:f32,t:f32) -> f32 {
    let q = p-start;
    let beat = t*cycles+seed;
    let a = fract(beat);
    let id = floor(beat)-cycles*floor(floor(beat)/cycles);
    let key = noise(vec2f(id,seed*71.));
    let s = max(0.,a-.21)*20./cycles;
    let head = 2.+57.*s+870.*s*s;
    let d = q.x+s*(6.+key.x*12.);
    let size = .85+key.z*.91;
    let streak = 2.+s*24.;
    let drop = bell(d/size)*bell((q.y-head)/streak);
    let thread = bell((d-1.)/.86)*bell((q.y-head+2.6*streak)/(streak*1.6));
    return (.82*drop+.37*thread)*smoothstep(0.,.15,a)*(1.-smoothstep(.73,.99,a))*(.36+.64*key.w)*smoothstep(0.,2.,q.y);
}
fn bead(p:vec2f,lip:vec2f,run:vec2f,beat:f32) -> f32 {
    let a = fract(beat+.47);
    let u = smoothstep(.02,.55,a);
    let off = p-lip+run*vec2f(sq(1.-u),1.-u);
    let x = off.x-off.y*2.*(1.-u)*run.x/run.y;
    let head = bell(x/1.53)*bell(off.y/2.5);
    let trace = bell(x/.86)*bell((off.y+7.)/10.);
    return (.62*head+.21*trace)*smoothstep(0.,.16,a)*(1.-smoothstep(.55,.69,a));
}
fn runoff(p:vec2f,t:f32) -> vec3f {
    var drops = drip(p,vec2f(1562,703),13.,.11,t)+drip(p,vec2f(1539,702),19.,.82,t);
    drops += (drip(p,vec2f(1749,710),16.,.37,t)+drip(p,vec2f(1796,711),11.,.69,t))*(1.-smoothstep(747.,768.,p.y));
    drops += drip(p,vec2f(1372,701),20.,.76,t)+drip(p,vec2f(1518,699),14.,.24,t);
    let edge = drip(p,vec2f(2178,727),27.,.71,t)+drip(p,vec2f(2165,725),24.,.41,t)
        +drip(p,vec2f(2124,722),17.,.35,t)+drip(p,vec2f(2081,721),23.,.93,t)
        +drip(p,vec2f(2109,721),19.,.64,t)+drip(p,vec2f(2022,721),15.,.26,t);
    return copper*drops*.71*(1.-smoothstep(815.,843.,p.y))+mix(copper,ice,smoothstep(730.,834.,p.y))*edge*.74*(1.-smoothstep(905.,920.,p.y));
}
fn splash(p:vec2f,t:f32) -> f32 {
    let lane = floor(p.x/41.);
    let beat = t*(18.+floor(noise(vec2f(lane,30.)).x*18.))+noise(vec2f(lane,5.)).x;
    let a = fract(beat)*3.;
    let r = noise(vec2f(lane,42.));
    let x = p.x-41.*(lane+.31+.38*r.g);
    let y = 918.+.007*(p.x-2080.)-p.y;
    let dots = bell((abs(x)-a*9.)/1.23)*bell((y-a*(1.-a)*(21.+r.x*32.))/1.85);
    return (dots+.57*bell(x/6.)*bell(y/2.)*bell(a*4.))*(1.-smoothstep(.5,1.,a))*r.z;
}
fn cascade(p:vec2f,t:f32,c:vec3f) -> vec3f {
    if p.y>400. && p.y<760. && p.x<2600. {
        let h = p.y-462.;
        let track = vec2f(p.x+h*.062,h);
        let veil = flow(track/vec2f(7,36),vec2f(0,8),t*5.);
        let silk = flow(track/vec2f(2.6,17)+veil.xy*.45,vec2f(0,12),t*7.+.34);
        let lit = smoothstep(.10,.31,c.g);
        return vec3f(.43,.88,1.)*lit*(veil.z*.093+silk.w*.138);
    }
    let crest = select(select(830.,-45.,p.y<400.),678.,p.x>2800.);
    let h = max(0.,p.y-crest);
    let age = sqrt(h+9.)-3.;
    let q = vec2f(p.x+5.25*age,age*32.);
    let ropes = flow(q/vec2f(14,79),vec2f(.14,9.),5.*t);
    let strands = flow(q/vec2f(5,38)+ropes.xy*.78,vec2f(.4,14.),7.*t+.07);
    let spray = flow(q/vec2f(2,16)+strands.zw*.57,vec2f(-.24,21.),11.*t);
    let shine = ropes.x*.49+strands.y*.43+spray.w*.22;
    let base = smoothstep(.074,.36,c.g);
    return vec3f(.42,.91,1.)*base*shine*.49*smoothstep(0.,25.,h);
}
fn gesture(s:f32) -> f32 {
    return .59*smoothstep(3.35,5.25,s)-1.51*smoothstep(5.71,7.44,s)
        +.18*smoothstep(7.43,8.36,s)+.74*smoothstep(9.3,11.91,s)
        +.35*(smoothstep(14.85,16.33,s)-smoothstep(16.6,18.86,s));
}
fn diner(p:vec2f,t:f32,uv:vec2f,size:vec2f) -> vec3f {
    let scale = select(1.,.911111,size.x<3500.);
    let lean = gesture(t*20.);
    let follow = gesture(t*20.-.24);
    let breath = sin(t*tau*4.)+.24*sin(t*tau*7.);
    let torso = smoothstep(1710.,1743.,p.x)*smoothstep(750.,780.,p.y)
        *max(1.-smoothstep(823.,837.,p.y),smoothstep(1732.,1748.,p.x))
        *(1.-smoothstep(1830.,1920.,p.x))*(1.-smoothstep(822.,940.,p.y));
    let shift = vec2f(1.37*follow,.54*breath-.58*follow)*torso;
    let noodles = bell((p.x-1700.)/5.)*smoothstep(854.,858.,p.y)*(1.-smoothstep(858.,863.,p.y));
    let sway = .62*sin(t*tau*9.)+.36*lean;
    let body = textureSampleLevel(plate,linear,uv+(shift+vec2f(noodles*sway,0.))*scale/size,0).rgb;
    let local = uv*size+shift*scale-select(vec2f(1696,744),vec2f(1307,925),size.x<3500.);
    let extent = vec2f(textureDimensions(head));
    if any(local<vec2f(1.)) || any(local>=extent-1.) { return body; }
    let visible = textureSampleLevel(head,linear,local/extent,0).a;
    let pivot = p+shift-vec2f(1772,819);
    let angle = .101*lean+.004*breath;
    let turn = vec2f(-pivot.y,pivot.x)*sin(angle)+pivot*(cos(angle)-1.);
    let face = textureSampleLevel(head,linear,(local+turn*scale)/extent,0).rgb;
    return mix(body,face,visible);
}
fn lamp(p:vec2f,t:f32,c:vec3f) -> vec3f {
    let q = p-vec2f(1351,314);
    let pulse = .095*sin(t*tau*7.)+.053*sin(t*tau*13.+1.2)+.037*sin(t*tau*31.+.5);
    let glass = bell(q.x/25.)*bell(q.y/32.)*smoothstep(.2,.8,c.g);
    let glow = bell(q.x/53.)*bell(q.y/59.);
    let glint = bell((q.x-4.)/33.)*bell((q.y-75.)/6.);
    return copper*pulse*(glass*.83+glow*.24+glint*c.r*.57);
}
fn bridge(p:vec2f,t:f32,c:vec3f,drops:f32) -> vec3f {
    let bend = max(0.,p.x-2310.)/320.;
    let height = 145.+.241*(p.x-2050.)+82.*bend*bend*bend;
    let distance = p.y-height;
    let beam = bell(distance/48.)*smoothstep(1970.,2020.,p.x)*(1.-smoothstep(2640.,2680.,p.x));
    let warm = smoothstep(.02,.21,c.r-c.b);
    let tint = mix(ice,copper,warm);
    let veil = flow(vec2f(p.x/23.,p.y/52.),vec2f(-.9,9.),t*11.);
    let bulbs = smoothstep(.31,.76,c.g);
    let scatter = smoothstep(.11,.35,max(c.r,c.b));
    return beam*tint*(scatter*drops*.72+bulbs*(veil.x*.41-.5*drops)+scatter*veil.z*.096);
}
fn violet(p:vec2f,t:f32,c:vec3f) -> vec3f {
    let q = p-vec2f(2730,493);
    let y = q.y+.093*q.x;
    let strip = bell(q.x/192.)*bell(y/23.);
    let neon = smoothstep(.018,.18,min(c.r,c.b)-c.g);
    let wave = sin(t*tau*6.-q.x*.024)+.54*sin(t*tau*13.+q.x*.081);
    let halo = bell(q.x/87.)*bell(y/15.);
    return c*(.155*wave*strip*neon)+vec3f(.94,.29,1.)*(.029*halo*max(wave,0.));
}
@fragment fn frag(@builtin(position) coord:vec4f) -> @location(0) vec4f {
    if any(coord.xy<scene.clip.xy) || any(coord.xy>=scene.clip.zw) { discard; }
    let uv = (coord.xy-scene.bounds.xy)/scene.bounds.zw;
    let size = vec2f(textureDimensions(plate));
    let p = select(uv*size,(uv*size-vec2f(-237.36,247.8))/.911111,size.x<3500.);
    let t = fract(scene.frame.z/20.);
    let m = textureSampleLevel(masks,linear,uv,0);
    var c = textureSampleLevel(plate,linear,uv,0).rgb;
    if p.x>1685. && p.x<1920. && p.y>747. && p.y<940. {
        c = diner(p,t,uv,size);
    }
    if m.g>0. { c += m.g*cascade(p,t,c); }
    if m.a+m.b>0. {
        let wave = flow(p/vec2f(33,4),vec2f(1.7,6.),t*5.);
        let ripple = flow(p/vec2f(14,2)+wave.xy,vec2f(-3,8),t*8.);
        let slope = wave.xy*.74+ripple.zw*.52;
        let offset = slope*vec2f(11.,3.8)*m.a;
        let wet = textureSampleLevel(plate,linear,clamp(uv+offset/size,vec2f(.0004),vec2f(.9996)),0).rgb;
        c = mix(c,wet,m.a*.71)*(1.+slope.x*(m.b*.68+m.a*.21));
        c += m.b*max(0.,slope.y-.33)*mix(ice,copper,smoothstep(.04,.2,c.r))*.47;
    }
    if p.x>1440. && p.x<1790. && p.y>694. && p.y<845. {
        c = mix(c,vec3f(1.,.884,.743),steam(p,t));
    }
    if p.x>1500. && p.x<1580. && p.y>590. && p.y<716. {
        c += copper*(bead(p,vec2f(1562,703),vec2f(3,103),13.*t+.11)+bead(p,vec2f(1518,699),vec2f(5,94),14.*t+.24));
    }
    if p.x>2130. && p.x<2190. && p.y>650. && p.y<737. {
        c += vec3f(.85,.89,.92)*bead(p,vec2f(2178,727),vec2f(30,65),27.*t+.71);
    }
    if p.x>1340. && p.x<2200. && p.y>695. && p.y<924. {
        c += runoff(p,t);
    }
    if p.x>2049. && p.x<2340. && p.y>895. && p.y<924. {
        c += ice*.44*splash(p,t);
    }
    let gust = sin(t*tau*3.-p.y*.002);
    let slant = vec2f(p.x+gust*7.,p.y);
    let far = rain(slant,t,vec2f(12,115),.76,16.,8.,52.);
    let mid = rain(slant,t,vec2f(25,190),1.04,23.,9.,153.);
    let near = rain(slant,t,vec2f(62,328),1.55,39.,8.,307.);
    if abs(p.x-1351.)<145. && abs(p.y-314.)<152. { c += lamp(p,t,c); }
    if p.x>1970. && p.x<2680. && p.y>0. && p.y<485. {
        c += bridge(p,t,c,far+.78*mid+.48*near);
    }
    if abs(p.x-2730.)<390. && abs(p.y-493.)<103. { c += violet(p,t,c); }
    let shelter = 1.-smoothstep(630.,701.,p.y)*smoothstep(1140.,1360.,p.x)*(1.-smoothstep(1935.,2060.,p.x))*(1.-smoothstep(1070.,1160.,p.y));
    let light = mix(ice,copper,exp(-sq((p.x-1460.)/660.)-sq((p.y-752.)/340.)));
    c += light*((far*.175+mid*.213)*m.r+near*.17*shelter)*(.68+.32*smoothstep(.01,.18,c.g));
    return vec4f(saturate(c)*scene.frame.w,1.);
}
