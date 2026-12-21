fn flick(t: f32, start: f32) -> f32 {
    let s = t-start;
    return smoothstep(0.,.14,s)-1.19*smoothstep(.15,.43,s)+.19*smoothstep(.44,.67,s);
}

fn sleep(p: vec2f, m: vec3f, a: f32, t: f32) -> vec2f {
    let b = fract((6.*a+.53*sin(2.*a)+.32*sin(3.*a+1.6))*.15915494);
    let rise = (smoothstep(.0,.335,b)-smoothstep(.335,.89,b))*(4.9+.85*sin(a)+.31*cos(3.*a));
    let left = flick(t,4.52)+.46*flick(t,5.08)+.61*flick(t,19.1);
    let right = .32*flick(t,4.66)+flick(t,13.21)+.59*flick(t,18.79);
    let ear = left*m.g*vec2f(492.-p.y,p.x-537.)*.123 + right*m.b*vec2f(p.y-466.,596.-p.x)*.119;
    return rise*(m.r*vec2f((609.-p.x)*.002,1.)+vec2f(0.,dot(m.gb,vec2f(.055,.105))))+ear;
}

fn dream(p: vec2f, t: f32) -> vec2f {
    let sniff = .91*flick(t,8.12)+.54*flick(t,8.56)+.83*flick(t,18.48);
    let nose = 1.-smoothstep(.14,1.,length((p-vec2f(623.,553.))/vec2f(33.,21.)));
    let s = t+.0024*(p.x-532.);
    let curl = flick(s*.67,8.94)+.41*flick(s,14.08)+.63*flick(s*.61,11.86);
    let tail = 1.-smoothstep(.1,1.,length((p-vec2f(541.,582.))/vec2f(80.,16.)));
    return vec2f(1.23,1.56)*sniff*nose + vec2f(-2.87,3.54)*tail*curl;
}

fn atlas(p: vec2f) -> vec4f {
    return textureSampleLevel(field,smp,p/vec2f(1536.,1256.),0.);
}

fn flightKey(t: f32, row: f32) -> vec4f {
    let p = vec2f(t*120.+.5,row);
    return (atlas(p)*256.+atlas(p+vec2f(0.,1.)))/257.;
}

fn silhouette(p: vec2f, root: vec2f, tip: vec2f) -> f32 {
    let d = tip-root;
    let u = saturate(dot(p-root,d)/max(.001,dot(d,d)));
    return 1.-smoothstep(.07,.82,length(p-root-d*u));
}

fn silk(p: vec2f, axes: mat3x3f, hinges: vec2f, lamp: vec3f) -> vec4f {
    var closest = -50.;
    var skin = vec4f(0.);
    let spine = axes[1];
    let head = -spine*6.;
    for (var i = 0; i<4; i++) {
        let side = select(-1.,1.,i%2==0);
        let hind = i<2;
        let angle = select(hinges.x,hinges.y,hind);
        let arm = side*axes[0]*cos(angle)+axes[2]*sin(angle);
        let base = axes[2]*select(.69,-.61,hind)+axes[0]*side*.51;
        let normal = cross(arm,spine);
        let v = p-base.xy;
        if abs(normal.z)<.008 { continue; }
        let st = vec2f(v.x*spine.y-v.y*spine.x,arm.x*v.y-arm.y*v.x)/normal.z;
        let coord = st+vec2f(0.,14.);
        if any(coord<vec2f(.05)) || any(coord>vec2f(23.95,31.95)) { continue; }
        let hit = base+arm*st.x+spine*st.y;
        let dye = atlas(vec2f(select(0.,192.,hind),1000.)+8.*coord);
        if dye.a<.02 || hit.z<closest { continue; }
        let sheen = .62+.3*abs(dot(normal,lamp))+.08*abs(normal.z);
        let underside = select(vec3f(.84,.86,.93),vec3f(1.),normal.z*side>0.);
        skin = mix(skin,vec4f(dye.rgb*sheen*underside,1.),dye.a);
        closest = hit.z;
    }
    let ray = vec3f(0.,0.,1.);
    let inv = transpose(axes);
    let radii = vec3f(1.81,8.7,1.73);
    let org = inv*vec3f(p,0.)/radii;
    let dir = inv*ray/radii;
    let mid = -dot(org,dir)/dot(dir,dir);
    let foot = org+dir*mid;
    let dz = 1.-dot(foot,foot);
    if dz>0. {
        let z = mid+sqrt(dz/dot(dir,dir));
        if z>closest {
            let n = org+dir*z;
            let norm = axes*normalize(n/radii);
            let fur = vec3f(.46,.38,.31)*(.6+.42*max(dot(norm,lamp),0.)+.07*cos(23.*n.y));
            skin = mix(skin,vec4f(fur,1.),smoothstep(0.,.3,dz));
            closest = z;
        }
    }
    if head.z+.8>closest {
        let crown = head+axes[2]*1.05;
        for (var j=0; j<2; j++) {
            let side = select(-1.,1.,j==1);
            let joint = crown-spine*4.+axes[0]*side*2.7;
            let end = joint+axes[0]*side*2.3-spine*1.6+axes[2]*1.6;
            let antenna = max(silhouette(p,crown.xy,joint.xy),silhouette(p,joint.xy,end.xy));
            skin = mix(skin,vec4f(.6,.52,.44,1.),antenna*.6);
        }
        skin = mix(skin,vec4f(.6,.5,.4,1.),1.-smoothstep(1.18,1.82,length(p-head.xy)));
    }
    return skin;
}

fn moth(p: vec2f, uv: vec2f, pixel: vec2f, t: f32, c: vec3f, glow: f32, footprint: f32) -> vec3f {
    let flight = flightKey(t,990.5)*vec4f(400.,300.,400.,14.)+vec4f(200.,200.,-200.,-10.);
    let center = flight.xyz;
    let d = p-center.xy;
    if dot(d,d)>1024. { return c; }
    let kilnEdge = mix(435.+.074*(p.y-284.),448.+.114*(p.y-300.)-max(0.,295.-p.y)*.24,smoothstep(283.,285.,p.y));
    let visible = mix(smoothstep(kilnEdge-1.,kilnEdge+1.,p.x),1.,smoothstep(-34.,-7.,center.z));
    if visible<.001 { return c; }
    let bones = flightKey(t,992.5)*4.-2.;
    let yaw = flight.w;
    let lateral = vec3f(cos(yaw),sin(yaw),0.);
    let aft = vec3f(-sin(yaw)*cos(bones.x),cos(yaw)*cos(bones.x),sin(bones.x));
    let right = lateral*cos(bones.y)+cross(lateral,aft)*sin(bones.y);
    let frame = mat3x3f(right,aft,cross(right,aft));
    let fire = vec3f(282.,464.,-15.)-center;
    let scale = 670./(815.-center.z);
    let reach = 1.-smoothstep(45.,420.,length(fire));
    let contact = smoothstep(3.77,4.,t)*(1.-smoothstep(4.65,4.87,t));
    let shade = (d-vec2f(2.,5.))/vec2f(9.,3.7);
    let back = c*(1.-.52*contact*exp(-dot(shade,shade)));
    var room = vec3f(0.);
    for (var k=0; k<8; k++) {
        let turn = .785398*f32(k);
        room += textureSampleLevel(plate,smp,uv+pixel*(vec2f(cos(turn),sin(turn))*15.-d),0.).rgb;
    }
    let tone = dot(room,vec3f(.0375,.0625,.025));
    room = mix(vec3f(tone),room*.125,.6);
    let grain = clamp(dot(c,vec3f(.3,.5,.2))/max(.01,tone),.8,1.25);
    let warmth = room*(mix(1.55,1.,smoothstep(.15,.45,tone))+reach*vec3f(.6,.28,.06)*(1.+glow))*grain/.7;
    var ink = vec4f(0.);
    for (var i=0; i<4; i++) {
        let jitter = vec2f(f32(i%2)-.5,f32(i/2)-.5)*.51*footprint;
        ink += silk((d+jitter)/scale,frame,bones.zw,normalize(fire));
    }
    ink *= .25;
    return mix(c,back*(1.-ink.a)+ink.rgb*warmth,visible);
}

fn ember(p: vec2f, t: f32) -> vec3f {
    var light = vec3f(0.);
    for (var i=0; i<3; i++) {
        let n = f32(i);
        let start = array<f32,3>(2.3,15.34,21.07)[i];
        let age = fract((t-start)/24.)*24.;
        let life = 1.7+.35*n;
        if age>life { continue; }
        let launch = vec2f(34.+9.*n-14.*f32(i==1),-38.-7.*n);
        let lift = vec2f(-6.+5.*n,-31.);
        for (var k=0; k<3; k++) {
            let s = max(0.,age-f32(k)*.011);
            let drift = vec2f(sin(5.1*s+n*2.)*2.2,0.)*s;
            let spot = vec2f(284.+4.*n,463.)+launch*s+lift*s*s*.5+drift;
            let fade = pow(1.-s/life,.6)*(.7+.3*sin(37.*s+n*4.))*mix(1.,.55,s/life);
            let r = length(p-spot);
            light += fade*(exp(-r*r*.4)*vec3f(1.,.7,.34)+exp(-r*.32)*vec3f(.22,.08,.015))*(1.-.27*f32(k));
        }
    }
    return light*.75;
}

fn ivy(uv: vec2f, pixel: vec2f, p: vec2f, a: f32) -> vec3f {
    let m = atlas(p+vec2f(1210.,320.)).rg;
    let breeze = 2.67*sin(a*3.+1.2)+1.08*cos(5.*a-.4)+.79*sin(8.*a);
    let swing = 2.81*sin(a*3.+.54)+1.44*cos(4.*a)+.62*cos(9.*a);
    let d = vec2f(breeze,.17*breeze)*m.r+vec2f(swing,-.28*swing)*m.g;
    let inner = textureSampleLevel(plate,smp,uv+pixel*d,0.).rgb;
    let tip = p-vec2f(120.,150.);
    if tip.y<163. || tip.x<48. || tip.x>170. { return inner; }
    let fall = smoothstep(163.,192.,tip.y);
    let motion = swing*(.84+.006*(tip.y-183.))+.57*sin(7.*a)*fall;
    let shift = mix(d,vec2f(motion,-.23*motion),fall);
    let at = tip+vec2f(1210.,0.);
    let repair = atlas(at);
    let alpha = atlas(at+shift).a;
    let source = textureSampleLevel(plate,smp,uv+pixel*shift,0.).rgb;
    let back = mix(inner,repair.rgb,smoothstep(.02,.4,repair.a));
    return mix(inner,mix(back,source,alpha),fall);
}

fn scatter(p: vec2f, s: f32, speed: f32, spread: f32) -> vec4f {
    let center = vec2f(s*(14.+spread*.21),speed*s*s/(1.+s*.44));
    let point = (p-center)/vec2f(.19+spread*s*.006,.09+s*.68);
    if any(abs(point)>vec2f(127.,99.)) { return vec4f(0.); }
    return atlas(point+vec2f(1338.,890.));
}

fn snowfall(q: vec2f, s: f32) -> f32 {
    if s<0. || s>2.14 || q.x<440. || q.x>839. || q.y<280. || q.y>790. { return 0.; }
    let p = q-vec2f(579.,331.);
    let fine = scatter(p,s,109.,115.);
    let chunk = scatter(p,s,201.,51.);
    let dust = scatter(p,s,72.,65.);
    return smoothstep(.0,.11,s)*((.32*chunk.a+.37*chunk.b)*(1.-smoothstep(.48,1.48,s))+.33*fine.g*(1.-smoothstep(.63,1.84,s))+.29*dust.r*(1.-smoothstep(.65,2.14,s)));
}

fn firebox(p: vec2f, uv: vec2f, scale: vec2f, a: f32, glow: f32) -> vec3f {
    let h = 480.-p.y-(p.x-265.)*.063;
    let x = p.x-265.;
    let grate = smoothstep(0.,2.,x)*(1.-smoothstep(32.,34.,x))*smoothstep(-.4,1.5,h)*(1.-smoothstep(28.,31.,h));
    let sway = sin(h*.26-49.*a)+1.4*sin(23.*a+x*.25-h*.11);
    let lift = 1.6*sin(31.*a+x*.34-h*.09)+.9*sin(47.*a-x*.27)+2.4*glow;
    let rim = smoothstep(7.,11.,x);
    let still = textureSampleLevel(plate,smp,uv,0).rgb;
    let flame = smoothstep(.42,.75,dot(still,vec3f(.5,.4,.1)));
    let drift = vec2f(.45*sway*rim,clamp(lift,(h-30.)*.67,h*.68))*grate*smoothstep(0.,8.,h)*flame;
    let c = textureSampleLevel(plate,smp,uv+scale*drift,0).rgb;
    let w = x+sway*smoothstep(1.,18.,h);
    let tip = 12.+9.*glow+6.*sin(a*25.+w*.34)+3.*cos(a*39.-w*.31);
    let plume = 1.-smoothstep(tip-4.,tip+3.,h+abs(w-17.)*.41);
    return c+grate*smoothstep(.22,.74,c.r)*(vec3f(.13,.15,.19)*plume+vec3f(.12,.21,.13)*glow);
}

fn snowUV(p: vec2f, height: f32, cycle: f32, wind: f32) -> vec2f {
    return fract(vec2f((p.x+wind)/1536.,p.y/height-cycle))*vec2f(1.,height/3456.);
}

fn pondDrop(p: vec2f, center: vec2f, s: f32) -> f32 {
    let q = p-center;
    if s<0. && s> -3.4 {
        let d = q-vec2f(-19.*s+6.*sin(3.*s),113.*s);
        return .39*smoothstep(-3.4,-3.,s)*(1.-smoothstep(.5,2.5,length(d)));
    }
    if s>=0. && s<1.84 {
        let r = length(q*vec2f(1.,4.4))+.91*sin(q.x*.32+q.y*.63+3.*s);
        let d = (r-46.*s-2.)*.26;
        return (.22*exp(-d*d)+.084*exp(-(d+2.2)*(d+2.2)))*(1.-smoothstep(.0,1.84,s))*(.8+.2*sin(q.y*.48-q.x*.28));
    }
    return 0.;
}

fn paint(uv: vec2f, seconds: f32) -> vec3f {
    let wide = textureDimensions(plate).x==3840u;
    let extent = select(vec2f(3319.0244,2160.),vec2f(3840.,1616.),wide);
    let pixel = 1./extent;
    let pos = uv*extent+select(vec2f(260.4878,-272.),vec2f(0.),wide);
    let footprint = dpdx(pos.x);
    let cycle = fract(seconds/24.);
    let a = 6.2831853*cycle;
    let vine = pos-vec2f(300.,250.);
    if all(vine>vec2f(1.)) && all(vine<vec2f(325.,469.)) {
        return ivy(uv,pixel,vine,a);
    }
    let p = pos-vec2f(900.,620.);
    if all(p>vec2f(0.)) && all(p<vec2f(1210.,990.)) {
        let m = atlas(min(p,vec2f(1209.5,989.5)));
        let glow = .30*sin(7.*a+.71*sin(4.*a))+.23*sin(13.*a+1.2)+.18*cos(22.*a)+.16*sin(29.*a+.8*cos(7.*a))+.10*cos(43.*a+1.)+.11*sin(3.*a);
        var shift = vec2f(0.);
        if any(m.rgb>vec3f(0.)) {
            shift = sleep(p,m.rgb,a,seconds);
        }
        if all(abs(p-vec2f(560.,568.))<vec2f(108.,40.)) {
            shift += dream(p,seconds);
        }
        var c = textureSampleLevel(plate,smp,uv+pixel*shift,0.).rgb;
        if all(abs(p-vec2f(282.,465.))<vec2f(20.,20.)) {
            c = firebox(p,uv,pixel,a,glow);
        }
        let warmth = max(.0,c.r-.48*c.b);
        let falloff = smoothstep(0.,94.,min(p.x,p.y))*smoothstep(0.,94.,min(1210.-p.x,990.-p.y));
        c += m.a*falloff*(.37*glow+.043)*vec3f(1.,.51,.19)*(.095+warmth);
        if all(abs(p-vec2f(345.,375.))<vec2f(95.,110.)) {
            c += ember(p,seconds);
        }
        if seconds<10.8 && all(abs(p-vec2f(422.,348.))<vec2f(215.,172.)) {
            return moth(p,uv,pixel,seconds,c,glow,footprint);
        }
        return c;
    }
    let q = pos-vec2f(2510.,20.);
    if all(q>vec2f(0.)) && all(q<vec2f(1240.,1190.)) {
        let m = textureSampleLevel(detail,smp,q/vec2f(1240.,1190.),0.);
        if m.r>0. {
            let gust = sin(3.*a+q.y*.003)+.57*cos(5.*a+q.x*.005)+.29*sin(7.*a);
            let shed = seconds-9.17;
            let spring = 5.9*flick(shed*.72,-.02)-2.15*flick(shed*.93,.48)+.89*flick(shed,1.);
            let branch = 1.-smoothstep(.13,1.,length((q-vec2f(585.,338.))/vec2f(106.,93.)));
            let bend = m.a*vec2f(1.37*gust,.88*sin(5.*a+q.x*.012)+.5*gust)+branch*spring*vec2f(-.37,1.);
            var wave = vec2f(0.);
            if m.g>0. {
                let v = q.y+2.1*sin(.011*q.x+3.*a)+.9*sin(.023*q.x-4.*a);
                let ripples = 1.12*sin(.19*v-5.*a)+.54*cos(.37*v-7.*a+.6*sin(.008*q.x));
                wave = m.g*vec2f(ripples,.22*sin(.13*v+4.*a));
            }
            let c = textureSampleLevel(plate,smp,uv+pixel*(wave+bend),0.).rgb;
            let far = textureSampleLevel(layer,smp,snowUV(q,1376.,cycle,13.*gust),0.).r;
            let mid = textureSampleLevel(layer,smp,snowUV(q,2240.,cycle,29.*gust+13.*sin(2.*a+q.y*.008)),0.).g;
            let near = textureSampleLevel(layer,smp,snowUV(q,3456.,cycle,49.*gust+25.*cos(4.*a+q.x*.009)),0.).b;
            let close = textureSampleLevel(layer,smp,snowUV(q*.73,3456.,cycle,66.*gust+36.*sin(a+q.y*.009)),0.).a;
            var flakes = far*(.09+.29*m.b)*(1.-smoothstep(734.,886.,q.y)) + mid*.46*(1.-smoothstep(866.,972.,q.y))+near*.62+close*.48;
            flakes += snowfall(q,shed);
            if q.y>534. {
                flakes += pondDrop(q,vec2f(503.,991.),seconds-5.67)+pondDrop(q,vec2f(744.,1061.),seconds-11.45)+pondDrop(q,vec2f(305.,984.),seconds-14.91)+pondDrop(q,vec2f(629.,1030.),seconds-21.14);
            }
            return mix(c,vec3f(.77,.85,.98),m.r*min(1.,flakes));
        }
    }
    return textureSampleLevel(plate,smp,uv,0.).rgb;
}
