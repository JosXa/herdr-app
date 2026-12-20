fn air(p: vec2f) -> vec4f {
    return textureSampleLevel(detail,smp,fract(p),0);
}

fn plume(p: vec2f, radius: vec2f, t: f32) -> f32 {
    let d = p/radius;
    let mass = saturate(1.0-dot(d,d));
    let q = vec2f(abs(p.x)*0.84+0.16*p.x,p.y+abs(p.x)*0.19);
    let eddy = air(q/427.0 + vec2f(-2.0,1.0)*t).b;
    let roll = air(q/172.0 + vec2f(-4.0,3.0)*t + eddy*0.085).b;
    return mass * (eddy+0.66*roll-0.72);
}

fn ring(p: vec2f, age:f32, radius: f32) -> f32 {
    let r = length(p*vec2f(1,4));
    let d = r - radius*age;
    return (0.46-smoothstep(0,3,abs(d))+0.54*smoothstep(0,3,abs(d+4))) * sin(3.141593*age)*(1-age);
}

fn shade(d: vec2f, t:f32) -> f32 {
    let q = d/vec2f(730,400)+vec2f(t+.21,.35);
    let haze = air(q).b+.38*air(2*q+vec2f(.16,.29)).b;
    return smoothstep(.57,1.02,haze);
}

fn flightCenter(n:i32,i:i32) -> vec2f {
    let b = textureLoad(layer,vec2i(n,1584+i),0);
    return (b.rg*256+b.ba)*(255.0/16.0)-vec2f(0,640);
}

fn wing(q:vec2f,n:i32,i:i32) -> vec4f {
    let index = 384*i+n;
    let origin = vec2i(index%22*64,1600+index/22*64);
    return textureSampleLevel(layer,smp,(vec2f(origin)+32+q*26.33)/vec2f(1440,7232),0);
}

fn colony(p:vec2f, sec:f32, sky:f32, background:vec3f) -> vec3f {
    var c=background;
    for (var i=4; i>=0; i--) {
        let age=sec-5.0-0.47*f32(i);
        if age<0 || age>=7.978 {continue;}
        let d=age-4.1;
        let dx=p.x-1086-166*d-14*min(0,d)-118*pow(max(0,d-1),2);
        if abs(dx)>155 {continue;}
        let f=age*48;
        let n=i32(f);
        let center=mix(flightCenter(n,i),flightCenter(n+1,i),fract(f));
        let radius=textureLoad(layer,vec2i(n,1589+i),0).r*127.5;
        let q=(p-center)/radius;
        if all(abs(q)<vec2f(1.19)) {
            let bat=mix(wing(q,n,i),wing(q,n+1,i),fract(f));
            let cover=mix(smoothstep(.22,.74,sky),1.0,smoothstep(1.5,2.4,age));
            let scattering=.035+.076*(1-smoothstep(16,65,radius));
            let fleck=air(q*.18+vec2f(.3,.2)).b-.5;
            c+=cover*(bat.rgb+(fleck*.013-c*(1-scattering))*bat.a);
        }
    }
    return c;
}

fn paint(uv: vec2f, seconds: f32) -> vec3f {
    let t = fract(seconds/24.0);
    let a = 6.2831853*t;
    let wide = textureDimensions(plate).x == 3840u;
    let size = select(vec2f(3319.0244,2160),vec2f(3840,1616),wide);
    let p = uv*size-select(vec2f(1089.5,602),vec2f(1350,330),wide);
    let m = textureSampleLevel(field,smp,uv,0);
    var col = textureSampleLevel(plate,smp,uv,0).rgb;
    let wind = air(p/vec2f(1350,720)+vec2f(t,0)).b;
    let gust = 4*sin(a*3)+2*cos(5*a+0.2);
    if p.x < 54 && p.y>770 {
        let px = uv*vec2f(textureDimensions(plate));
        let thorn = p.x > -450;
        let start = select(select(vec2f(0,1290),vec2f(90,1150),wide),select(vec2f(701,1369),vec2f(1030,1230),wide),thorn);
        let local = px-start;
        if all(local>=vec2f(0)) && all(local<vec2f(560,340)) {
            let s = local*select(1.09756,1.0,wide)+select(vec2f(170.5,-6.1),vec2f(0),wide||thorn);
            let pivot = select(vec2f(202,327),vec2f(162,186),thorn);
            let arm = s-pivot;
            let phase = .021*arm.x+.009*arm.y;
            let sway = gust+2.6*sin(7*a+phase)+1.4*cos(11*a+.6*phase)+.63*sin(19*a+phase);
            let weight = smoothstep(0,select(195.0,114.0,thorn),-arm.y+.23*abs(arm.x)) * smoothstep(0,21,local.x);
            let delta = vec2f(1,-.0027*arm.x)*weight*sway*select(.96,.62,thorn);
            let atlas = local+vec2f(select(16.0,656.0,thorn),1216)+delta;
            let sprig = (textureSampleLevel(layer,smp,atlas/vec2f(1440,7232),0).rgb-128.0/255.0)*2;
            col += sprig;
        }
        col *= 1.0-.39*shade(vec2f(0),t)*smoothstep(.032,.19,col.r-col.b);
    }
    if m.g>0.01 {
        let radial = length(p-vec2f(1086,-290));
        let veil = air(p/vec2f(695,430)+vec2f(t,wind*0.09)).b;
        let scud = air(p/vec2f(376,232)+vec2f(2*t,veil*.13)).b;
        let change = (veil-0.5)*0.42 + (wind-0.5)*0.25+(scud-.5)*.24;
        col += m.g*(col+vec3f(0.026,0.041,0.051))*change;
        if radial<250 {
            let shadow = shade(p-vec2f(1086,-290),t)*(1-smoothstep(62,250,radial));
            col = mix(col,vec3f(.078,.106,.12),shadow*.61);
        }
    }
    if p.x > -520 && p.x<379 && p.y> -174 && p.y<120 {
        let u=p.x+900;
        let crest=mix(80+.158*(u-540),107+.274*(u-755),smoothstep(718,804,u));
        let h=crest-145-p.y;
        let gustFront=air(vec2f(u/690+2*t,.32)).b;
        let lift=12+58*gustFront;
        let cloud=air(vec2f(u/394+4*t,h/111-2*t+gustFront*.32));
        let spray=air(vec2f(u/914+2*t,(h+.24*u)/930-t));
        let falloff=smoothstep(-6,6,h)*(1-smoothstep(4,lift,h));
        let extent=smoothstep(384,547,u)*(1-smoothstep(1100,1276,u));
        let wisp=smoothstep(.35,.91,cloud.b+.28*gustFront);
        col+=vec3f(.81,.645,.454)*extent*falloff*gustFront*(.14*wisp+.41*spray.g);
    }
    if m.r>0 {
        let packed = textureSampleLevel(layer,smp,(p+vec2f(240,120))/vec2f(1440,7232),0);
        let st = (packed.rg*256+packed.ba)*(255.0/48.0);
        let q = st/980.0;
        let coarse = air(q*vec2f(1.13,0.87)-vec2f(0,2*t));
        let fine = air(q*vec2f(2.4,1.99)-vec2f(0,5*t)+vec2f(coarse.b*0.021,0));
        let dune = smoothstep(50,170,p.y);
        let strand = coarse.r-0.5+(fine.r-0.5)*0.58;
        let loose = air(q*vec2f(1.24,2.73)-vec2f(0,7*t)+vec2f(0.004*coarse.r,0.193));
        let dust = (loose.g+fine.g*0.76-0.029)*(0.48+coarse.r);
        let value = strand*mix(0.13,0.215,dune)*smoothstep(0.0,0.26,col.r)+dust*mix(0.21,0.49,dune);
        col += vec3f(1,0.783,0.513)*m.r*value;
    }
    if p.x>430 && p.x<1680 && p.y>315 && p.y<1125 {
        let foot = p-vec2f(954,958);
        let puff = plume(foot,vec2f(295,107),t);
        let breakwater = plume(p-vec2f(802,476),vec2f(157,82),t+0.28);
        let side = plume(p-vec2f(557,911),vec2f(110,88),t+0.72);
        col += vec3f(1,.75,.49)*(0.236*puff+0.194*breakwater+0.098*side);
        let v = vec2f(foot.x,5.6*(foot.y+0.03*foot.x));
        let r = length(v);
        if r < 710 && foot.y > -70 {
            let arc = atan2(v.y,v.x)/6.2831853;
            let whirl = air(vec2f(r/940,arc-t));
            let flick = air(vec2f(r/492,3*arc-2*t));
            let shine = smoothstep(0.023,0.18,col.r-col.b);
            let gate = shine*smoothstep(-70,6,foot.y)*(1-smoothstep(260,710,r))*smoothstep(0,110,r);
            col += vec3f(1,.739,.438)*gate*((whirl.r-.5)*.156+(flick.r-.5)*.079+(flick.g-.016)*.23);
        }
    }
    if m.b>0 {
        let drift = air(p/vec2f(1030,408)+vec2f(t,0.12*wind)).b;
        let curl = air(p/vec2f(490,269)+vec2f(2*t,0.134*drift)).b;
        let fog = drift+.52*curl-.71;
        col += m.b*vec3f(.102,.127,.144)*fog*mix(smoothstep(.0,.21,col.b),1.0,smoothstep(-.16,.0,fog));
    }
    let time=t*24;
    let charge=smoothstep(16.2,17.63,time)*(1-smoothstep(17.63,18.64,time));
    let returnStroke=smoothstep(17.54,17.67,time)*(1-smoothstep(17.67,18.06,time));
    let storm=charge*.48+returnStroke*.52;
    var litRain=0.0;
    if storm>0 && p.x>1160 && p.y<490 {
        let d=(p-vec2f(1787,-97))/vec2f(610,439);
        let falloff=saturate(1-dot(d,d));
        let volume=m.g*falloff*falloff*(.055+.94*col.b+.043*wind);
        let channel=m.a*smoothstep(-312,-97,p.y+245-427*(1-smoothstep(17.54,17.67,time)));
        litRain=storm*falloff*falloff*1.35;
        let ground=vec2f((p.x-1716)/282,(p.y-343)/63);
        let glint=saturate(1-dot(ground,ground))*smoothstep(.096,.31,col.r)*.15;
        col+=vec3f(.656,.856,1)*storm*(volume+glint)+vec3f(.81,.928,1)*returnStroke*channel*.68;
    }
    if m.a>0 && p.y>770 {
        let z = (p+vec2f(1089.5,602))*(1968.0/2160.0)-vec2f(0,1368);
        let rings = ring(z-vec2f(403,270),fract(17*t),61)+ring(z-vec2f(447,281),fract(13*t+.37),47)
            +ring(z-vec2f(722,419),fract(19*t+.64),74)+ring(z-vec2f(782,429),fract(11*t+.13),55)
            +ring(z-vec2f(685,430),fract(15*t+.25),38);
        col += m.a*vec3f(.28,.2,.125)*max(rings,-.061)*(1-.39*shade(vec2f(0),t));
        col += m.a*vec3f(.028,.045,.059)*storm*(.35+col.r+max(0,rings));
    }
    if t*24>5 && t*24<15 && p.y<410 && p.x>260 {
        col=colony(p,t*24,m.g,col);
    }
    let far = air(vec2f((p.x+p.y*.052+gust)*1.23,p.y*1.54)/1016-vec2f(0,t*8)).a;
    let mid = air(vec2f(p.x+p.y*.085+gust*2.2,p.y)/1016-vec2f(.377,t*11)).a;
    let near = air(vec2f((p.x+p.y*.135+gust*3)*.52,p.y*.53)/1016-vec2f(.12,t*10)).a;
    let light = .57+wind*.89+litRain;
    let rain = (.114*far+.133*mid)*(.14+.88*m.g+.42*m.b)+.064*near;
    return saturate(col+vec3f(.77,.886,1)*light*rain);
}
