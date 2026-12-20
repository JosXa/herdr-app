fn oval(d: vec2f, radius: vec2f) -> f32 {
    let q = d / radius;
    return exp2(-dot(q,q));
}

fn weather(v: vec2f) -> vec4f {
    let coord = (fract(v)*vec2f(1536,1024)+1)/vec2f(1538,1026);
    return textureSampleLevel(layer,smp,coord,0);
}

fn room(p: vec2f, center: vec2f, size: vec2f, phase: f32, c: vec3f) -> vec3f {
    let loc = (p-center)/size;
    let panes = smoothstep(.015,.115,c.r-c.b)*smoothstep(.15,.43,c.r);
    let shade = oval(loc-vec2f(1.7*sin(phase),.32),vec2f(.24,.69));
    let glow = .18*sin(phase*3)+.09*sin(phase*7)-.84*shade;
    return vec3f(1,.63,.24)*glow*(panes*oval(loc,vec2f(1))*.68+.061*oval(loc,vec2f(1.4)));
}

fn bead(p: vec2f, tip: vec2f, cycle: f32, rate: f32) -> vec2f {
    let d = p-tip;
    let age = fract(cycle*rate+tip.x*.037);
    let growth = smoothstep(.0,.84,age)*(1-smoothstep(.86,1,age));
    let w = (1-smoothstep(6,13,abs(d.x)))*smoothstep(-35,-9,d.y)*(1-smoothstep(4,19,d.y));
    return vec2f(w*(growth-.66)*9, (1-smoothstep(.75,2.4,abs(d.x+1.4)))*(1-smoothstep(2,8,abs(d.y-4-2900*pow(max(0,age-.853),2))))*smoothstep(.85,.89,age)*(1-smoothstep(.944,1,age)));
}

fn foldFrame(d: vec2f, index: f32, bird: f32) -> vec4f {
    let tile = vec2f(index%16,8*bird+floor((index%128)/16));
    return textureSampleLevel(detail,smp,(d+vec2f(40,1016)+80*tile)/vec2f(1536,2896),0);
}

fn crane(c: vec3f, p: vec2f, center: vec2f, cycle: f32, id: f32) -> vec3f {
    let t = cycle*6.28318530718;
    let phase = fract(cycle*(12+id)+.27*id+.06*sin(3*t+id));
    let glide = vec2f(13*sin(t+id*.43)+4*sin(3*t+id),10*sin(2*t+id*1.6)+3*sin(6.28318530718*phase));
    let d = p-center-glide;
    if max(abs(d.x),abs(d.y))>38 {
        return c;
    }
    let index = 128*phase;
    let paper = mix(foldFrame(d,floor(index),id),foldFrame(d,floor(index)+1,id),fract(index));
    return paper.rgb+c*(1-paper.a);
}

fn wake(p: vec2f, cycle: f32, lane: f32) -> f32 {
    let flight = fract(cycle*(4+lane)+lane*.273);
    let along = (1-flight)*flight;
    let stream = vec2f(1187-154*flight,913+lane*1.6-22*along+4*sin(6.28318530718*(flight+lane*.33)));
    let d = p-stream;
    let spark = oval(d,vec2f(1.7,.76))+.43*oval(d-vec2f(6,-.3),vec2f(7,.54));
    return spark*along*(.78+.46*sin(flight*31.416));
}

fn paint(uv: vec2f, seconds: f32) -> vec3f {
    let size = vec2f(textureDimensions(plate));
    let px = select(1968.0/2160.0,1.0,size.x>3500.0)/size;
    let p = (uv-.5)/px+vec2f(1920,808);
    let cycle = (seconds-24.0*floor(seconds/24.0))/24.0;
    let t = cycle*6.28318530718;
    var q = p;
    var drift = vec2f(0);
    let grove = p.x<1190 || (p.x<2500 && p.y>1140);
    if grove {
        let weight = textureSampleLevel(field,smp,uv,0).r;
        if weight>.001 {
            let phi = .0046*p.x+.0018*p.y;
            let breeze = sin(3*t+phi)+.37*sin(7*t+phi*2)+.18*sin(11*t+phi);
            let bend = vec2f(-3.1*breeze,6.6*breeze+1.6*sin(t*5+phi));
            let leaves = vec2f(-8.1*breeze,3.8*breeze);
            let lift = vec2f(2.6*sin(t-.4),7.8*sin(t)+1.4*sin(2*t+.45));
            let isle = smoothstep(329,354,p.y)*(1-smoothstep(1190,1270,p.x))*(1-smoothstep(0,39,p.y-.58*p.x-161));
            let wind = mix(leaves,bend,smoothstep(330,535,p.y));
            q -= weight*mix(wind,lift,isle);
        }
    }
    var dew = vec2f(0);
    if p.x>560 && p.x<1650 && p.y<670 {
        dew += bead(p,vec2f(956,188),cycle,4);
        dew += bead(q,vec2f(1104,264),cycle,3);
        dew += bead(p,vec2f(1299,82),cycle,5);
        dew += bead(p,vec2f(1508,172),cycle,3);
        dew += bead(p,vec2f(1590,210),cycle,4);
        dew += bead(q,vec2f(814,329),cycle,5);
        dew += bead(p,vec2f(611,576),cycle,3);
    }
    if p.y>930 {
        dew += bead(p,vec2f(1817,1380),cycle,4);
        dew += bead(q,vec2f(655,981),cycle,3);
        dew += bead(q,vec2f(2417,1533),cycle,5);
    }
    q.y -= dew.x;
    if p.x>500 && p.x<1440 && p.y>700 && p.y<995 {
        let hull = p-vec2f(1263,854);
        let falloff = 1-smoothstep(0,1,length(max(abs(hull)-vec2f(99,73),vec2f(0))/vec2f(46,57)));
        let pitch = .018*sin(3*t-.6)+.009*sin(5*t);
        let glide = vec2f(9*sin(t-.7)+3*sin(3*t),7*sin(2*t)+3*sin(3*t-.5));
        drift = glide-vec2f(0,89*pitch);
        q -= falloff*(glide+pitch*vec2f(-hull.y,hull.x));
        if q.x>1215 && q.x<1307 && q.y>790 && q.y<875 {
            let look = smoothstep(.67,.995,cos(t+.49));
            let breath = 1.24*sin(5*t+.42)+.47*sin(8*t);
            let neck = q-vec2f(1263,841);
            let torso = (1-smoothstep(12,31,abs(neck.x)))*(1-smoothstep(5,23,neck.y))*smoothstep(-50,-29,neck.y);
            q.y += breath*torso;
            let head = (1-smoothstep(29,40,abs(neck.x)))*smoothstep(-46,-32,neck.y)*(1-smoothstep(-6,6,neck.y));
            let tilt = .166*look-.028+.024*sin(3*t+.9);
            let skull = q-vec2f(1263,838);
            let rot = vec2f(cos(tilt),sin(tilt));
            q += head*(vec2f(dot(skull,vec2f(rot.x,-rot.y)),dot(skull,rot.yx))-skull);
        }
        let scarf = smoothstep(0,62,1260-q.x)*(1-smoothstep(7,22,abs(q.y-847)))*smoothstep(1150,1177,q.x);
        q.y += scarf*(3.5*sin(9*t+q.x*.082)+1.4*sin(14*t+q.x*.13));
        let hook = q-vec2f(1354,791);
        q.x += .056*sin(4*t+.45)*clamp(hook.y,0,45)*(1-smoothstep(10,18,abs(hook.x)))*(1-smoothstep(40,67,hook.y));
        if p.x<1175 {
            q -= glide*vec2f(.5,.75)*(1-falloff)*smoothstep(515,1100,p.x)*oval(p-vec2f(1100,875),vec2f(470,62))*(1-smoothstep(945,995,p.y));
            let bird = textureSampleLevel(detail,smp,clamp(q-vec2f(500,740),vec2f(.5),vec2f(679.5,199.5))/vec2f(1536,2896),0);
            let id = round(bird.b*15);
            let beat = t*(10+id%4)+id*2.7;
            let sail = 3.8*sin(3*t+id*1.72)+2.3*sin(5*t-id);
            q.y -= bird.r*(sail+bird.g*(4.4*sin(beat)+1.2*sin(beat*2))*(1.15-bird.a*.56));
            q.x -= bird.r*2.2*sin(2*t+id*2.3);
        }
    }
    if p.y>485 && p.x>1370 {
        let root = max(oval(p-vec2f(2120,1040),vec2f(365,360)),oval(p-vec2f(3115,1020),vec2f(225,365)));
        q.x += root*smoothstep(485,1210,p.y)*(4.3*sin(t*2+p.x*.008-p.y*.005)+1.85*sin(t*3+p.x*.014-p.y*.008));
    }
    let at = uv+(q-p)*px;
    var material = textureSampleLevel(field,smp,at,0);
    var c = textureSampleLevel(plate,smp,at,0).rgb;
    if abs(q.x-932)<130 && abs(q.y-432)<70 {
        c += room(q,vec2f(933,434),vec2f(27,10),2*t+1.3,c);
    }
    if q.y<120 && q.x>2250 && q.x<3430 {
        c += room(q,vec2f(2603,-9),vec2f(42,19),t+.37,c);
        c += room(q,vec2f(2604,-57),vec2f(26,12),2*t-.38,c);
        c += room(q,vec2f(3197,48),vec2f(50,22),t+2,c);
        c += room(q,vec2f(2478,-230),vec2f(51,32),t-.7,c);
    }
    if abs(q.x-2679)<63 && abs(q.y-602)<95 {
        c += room(q,vec2f(2681,599),vec2f(13,28),t-1.6,c);
    }
    if material.b>.003 {
        let travel = vec2f(47+23*sin(p.y*.012),-7+5*cos(p.x*.01))*material.b;
        let phase = fract(cycle+p.y*.00061);
        let a = at+px*travel*phase;
        let b = a-px*travel;
        let blend = smoothstep(.08,.92,phase);
        c = mix(textureSampleLevel(plate,smp,a,0).rgb,textureSampleLevel(plate,smp,b,0).rgb,blend);
        material = mix(textureSampleLevel(field,smp,a,0),textureSampleLevel(field,smp,b,0),blend);
    }
    if p.x>1000 && p.x<1193 && p.y>820 && p.y<962 {
        let trail = p-drift*smoothstep(1040,1180,p.x);
        if abs(trail.y-913)<21 {
            let glitter = wake(trail,cycle,0)+wake(trail,cycle,1)+wake(trail,cycle,2)+wake(trail,cycle,3)+wake(trail,cycle,4);
            c += vec3f(.91,.606,.328)*glitter;
        }
        c = crane(c,p,vec2f(1135,875),cycle,2);
        c = crane(c,p,vec2f(1062,887),cycle,0);
        c = crane(c,p,vec2f(1106,907),cycle,1);
    }
    let d = p-vec2f(2679,724);
    let front = sin(t);
    let axis = vec2f(-cos(t),.198+.146*front);
    let length2 = dot(axis,axis);
    let range = max(0,dot(d,axis)/length2);
    let across = length(d-axis*range);
    let radius = 8.5+range*(.094+.025*front*front);
    let u = across/radius;
    var air = 0.0;
    let alignment = smoothstep(.91,.999,-axis.x);
    if (u<4.2 || (alignment>0 && q.y>440 && q.y<1200 && q.x>1330 && q.x<2665)) && range<2100 {
        let fog = weather((p+vec2f(25*sin(t),13*cos(t)))/vec2f(1080,680)).a;
        let edge = min(1.0,.07+range*.00115);
        let core = 1-smoothstep(.86-edge,1.08+edge,u);
        let scatter = .22*exp2(-.52*u*u);
        let decay = exp2(-range*.0021)*(1-smoothstep(1450,2100,range));
        air = (core*.88+scatter)*decay*(.77+.46*fog)*smoothstep(3,20,range);
        let surface = mix(material.a,material.g,1-smoothstep(25,62,abs(d.x)));
        let direct = air*(.31+.46*surface+.22*material.g);
        let roots = select(material.r,0.0,grove)*(.28*core+.72*exp2(-.31*u*u))*(1-smoothstep(1400,2050,range));
        let bounce = material.g*exp2(-.19*u*u)*smoothstep(80,480,range)*(1-smoothstep(950,1770,range));
        let receive = (.19+.23*max(0,front))*bounce;
        let painted = smoothstep(.64,.99,-axis.x);
        let finial = (1-smoothstep(0,4,abs(d.x)-max(1,21-.37*d.y)))*smoothstep(8,15,d.y)*(1-smoothstep(58,65,d.y));
        let light = mix(.83*direct+receive,max(.42*direct+.28*receive,roots*1.07+.13*direct),painted)*(1-.82*finial);
        var radiance = vec3f(.91,.586,.269)*light;
        if alignment>0 && q.y>440 && q.y<1200 && q.x>1330 && q.x<2665 {
            let correction = textureSampleLevel(detail,smp,(q-vec2f(1230,232))/vec2f(1536,2896),0).rgb;
            let strength = smoothstep(0,.045,material.r)*(1-smoothstep(1130,1190,q.y));
            radiance = mix(radiance,correction,alignment*strength);
        }
        c += radiance;
        if p.x<1640 && p.x>620 {
            let passage = oval(q-vec2f(1235,874),vec2f(274,90))*smoothstep(.7,.95,-axis.x)*exp2(-1.6*u*u);
            c += vec3f(1,.64,.31)*passage*(.023+.19*material.g+.21*smoothstep(.26,.64,c.r));
        }
    }
    if abs(d.x)<380 && abs(d.y)<300 {
        let flash = smoothstep(.78,1,front);
        let halo = oval(d,vec2f(60,48))*(.044+.24*flash)+oval(d,vec2f(145,91))*.09*flash;
        let glass = oval(d-vec2f(14*axis.x,0),vec2f(10,12))*smoothstep(.41,.72,c.r);
        c += vec3f(1,.66,.32)*(halo+.15*glass)*(1-.9*alignment);
    }
    if abs(q.x-1354)<220 && abs(q.y-829)<170 {
        let glow = oval(q-vec2f(1354,829),vec2f(46,40));
        c += vec3f(1,.54,.205)*glow*(.047*sin(7*t)+.028*sin(17*t+.6)+.02*sin(29*t));
    }
    let rain = p/vec2f(1536,1024);
    let fine = weather(rain-vec2f(0,7*cycle)).r;
    let mid = weather(rain*1.13-vec2f(0,12*cycle)).g;
    let near = weather(rain*.82-vec2f(0,15*cycle)).b;
    let wet = (.085*fine+.156*mid+.245*near)*(.35+smoothstep(.03,.34,c.b));
    c += wet*mix(vec3f(.57,.71,.94),vec3f(.95,.74,.53),min(1,air*3.2))+dew.y*vec3f(.2,.25,.36);
    return saturate(c);
}
