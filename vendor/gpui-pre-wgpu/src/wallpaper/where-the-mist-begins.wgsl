fn moor_noise(p: vec2f) -> vec2f {
    return textureSampleLevel(detail,smp,fract(p),0).ba-0.5;
}

fn moor_gale(t: f32, x: f32) -> f32 {
    let a = t - x*0.00029;
    let front = 0.48 + 0.29*sin(3*a+0.9*sin(a)) + 0.24*sin(5*a+2.1) + 0.13*sin(9*a-2.0);
    return front + 0.12*sin(16*a+0.41*sin(7*a)) + 0.06*sin(21*a+1);
}

fn moor_spot(p: vec2f, scale: vec2f) -> f32 {
    let q = p/scale;
    return exp(-dot(q,q));
}

fn moor_drop(p: vec2f, cycle: f32, n: f32, h: f32) -> f32 {
    let age = fract(cycle*n);
    let k = max(0.0, age-0.65)/0.35;
    let d = p-vec2f(2.9*k*k,h*k*k+1.5*age);
    return moor_spot(d,vec2f(1.0,1.3+4*k))*smoothstep(0.1,0.65,age)*(1-smoothstep(0.66,1,k));
}

fn moor_impact(p: vec2f, phase: f32) -> f32 {
    let flight = fract(phase)*5.0;
    if flight>1 {return 0;}
    let h = 1.0+0.28*sin(23.4*floor(phase));
    let dy = 52*flight*flight;
    let a = p-vec2f(-16*flight,dy-46*flight*h);
    let b = p-vec2f(11*flight,dy-35*flight*h);
    let c = p-vec2f(4*flight,dy-61*flight*h);
    let glint = moor_spot(a,vec2f(1,1.35))+0.65*moor_spot(b,vec2f(1.05,1.1))+0.85*moor_spot(c,vec2f(0.82,1.4));
    return (glint+moor_spot(p,vec2f(5,2))*exp(-flight*8))*0.56*(1-smoothstep(0.45,1,flight));
}

fn moor_scatter(p: vec2f, elapsed: f32, sign_x: f32) -> f32 {
    var scatter = 0.0;
    for (var i=0; i<10; i++) {
        let k = f32(i);
        let age = elapsed-k*0.012;
        let velocity = vec2f(sign_x*(130+74*sin(7.7*k)), -90+132*cos(3.83*k));
        let d = p-age*(velocity+vec2f(0,498*age))-vec2f(11*sin(k*2),35*cos(k*4));
        scatter += moor_spot(d,vec2f(1.36+0.38*cos(k),1.25+3*age))*smoothstep(0,0.038,age)*(1-smoothstep(0.18,0.62,age));
    }
    return scatter;
}

fn moor_lick(pixel: vec2f, sec: f32, base: vec3f, coord: vec2f, size: vec2f) -> vec3f {
    let press = smoothstep(0.06,0.61,sec)*(1-smoothstep(0.78,1.34,sec));
    let extension = smoothstep(0.0,0.62,sec)*(1-smoothstep(0.73,1.39,sec));
    let sweep = -0.43+0.59*smoothstep(0.46,1.19,sec);
    let along = vec2f(sin(sweep),cos(sweep));
    let side = vec2f(along.y,-along.x);
    let ray = vec2f(dot(pixel,side),dot(pixel,along));
    let palate = smoothstep(-1.5,4,pixel.y)*8.0+3.0*smoothstep(0,22,pixel.y)-0.011*pixel.x*pixel.x;
    let opening = moor_spot(pixel,vec2f(24,5.3))*press;
    var color = base*(1.0-0.64*opening);
    let damp = moor_spot(pixel-vec2f(-10,36),vec2f(15,9))*smoothstep(0.64,1.1,sec)*(1-smoothstep(1.38,3.8,sec));
    color += vec3f(0.096,0.132,0.16)*damp*smoothstep(0.12,0.35,base.g);
    if sec>1.39 {return color;}
    var depth = -70.0;
    var normal = vec3f(0,0,1);
    var material = vec2f(0);
    var coverage = -70.0;
    var mass = 0.0;
    let reach = -21+79*extension;
    for (var i=0; i<=36; i++) {
        let u = f32(i)/36;
        let distance = mix(-18.0,reach,u);
        let bend = clamp(distance/12,0,1.64);
        let extra = max(0,distance-19.68);
        let turn = bend+0.26*smoothstep(32,60,distance)*press;
        let sn = sin(turn);
        let cs = cos(turn);
        let roll = 0.21*sin(5*sec-1.6)*u*u;
        let lateral = vec2f(cos(roll),sin(roll));
        let center = vec3f(4*sin(3.14*u)*press,12*(1-cos(bend))+extra-3,12*sin(bend)+min(distance,0.0)+3-extra*0.045-3.1*smoothstep(30,62,distance));
        let tip = smoothstep(0.72,1,u);
        let width = 12.7-2.0*sin(3.14*u)+2.5*press*tip;
        let thick = 5.9-2.7*tip*press;
        let radius = 10.8+0.9*tip;
        let forward = vec3f(0,sn,cs);
        let crossAxis = vec3f(0,-cs,sn);
        let face = lateral.x*crossAxis-lateral.y*vec3f(1,0,0);
        let across = lateral.x*vec3f(1,0,0)+lateral.y*crossAxis;
        let local = transpose(mat3x3f(across/width,forward/radius,face/thick));
        let o = local*vec3f(ray-center.xy,0);
        let v = local[2];
        let inv = 1.0/dot(v,v);
        let near = -dot(o,v)*inv;
        let nearestPoint = o+near*v;
        let d = 1.0-dot(nearestPoint,nearestPoint);
        coverage = max(coverage,d*4.8);
        if d > -0.35 {
            let hit = near+sqrt(max(0.001,d)*inv);
            let pos = o+hit*v;
            let z = center.z+hit+min(0.0,d)*14;
            let contribution = exp2(1.7*z);
            mass += contribution;
            let weight = contribution/mass;
            normal = mix(normal,normalize(transpose(local)*pos),weight);
            material = mix(material,vec2f(pos.x,distance+pos.y*radius-reach),weight);
            depth = max(depth,z);
        }
    }
    let px = 1.0/size;
    let tap = textureSampleLevel(plate,smp,coord,0).rgb;
    let around = 0.25*(textureSampleLevel(plate,smp,coord+vec2f(2.5,0)*px,0).rgb+textureSampleLevel(plate,smp,coord-vec2f(2.5,0)*px,0).rgb
        +textureSampleLevel(plate,smp,coord+vec2f(0,2.5)*px,0).rgb+textureSampleLevel(plate,smp,coord-vec2f(0,2.5)*px,0).rgb);
    let side2 = 0.5*(textureSampleLevel(plate,smp,coord+vec2f(1.6,0)*px,0).rgb+textureSampleLevel(plate,smp,coord-vec2f(1.6,0)*px,0).rgb);
    let strand = max(0.0,dot(tap-side2,vec3f(0.33))-0.012);
    let fringe = moor_noise(vec2f(pixel.x/7.0,pixel.y/2.3));
    let lipLine = -3.4+0.009*pixel.x*pixel.x+2.6*fringe.x+max(0.0,dot(around,vec3f(0.33))-0.08)*9;
    let underLip = smoothstep(lipLine-2.4,lipLine+3.2,pixel.y);
    let mask = smoothstep(-1.9,1.9,coverage+1.1*fringe.y)*smoothstep(-2.5,1.5,depth-palate)*underLip;
    let shadow = smoothstep(-6.5,2.5,coverage)*press*smoothstep(-6,8,depth-palate);
    let patchUv = vec2f(2050+15.5*clamp(material.x,-1.0,1.0),801+13*abs(fract(material.y/31)*2-1));
    let patchColor = textureSampleLevel(plate,smp,(patchUv-vec2f(0,0))*px+coord-(vec2f(2050,852)+vec2f(pixel.x,-pixel.y))*px,0).rgb;
    let patchBlur = 0.5*(textureSampleLevel(plate,smp,(patchUv+vec2f(2.2,1.4))*px+coord-(vec2f(2050,852)+vec2f(pixel.x,-pixel.y))*px,0).rgb
        +textureSampleLevel(plate,smp,(patchUv-vec2f(2.2,1.4))*px+coord-(vec2f(2050,852)+vec2f(pixel.x,-pixel.y))*px,0).rgb);
    let brush = dot(patchColor-patchBlur,vec3f(0.33));
    let furrow = exp(-material.x*material.x*60);
    let n = normalize(vec3f(normal.x*side+normal.y*along,normal.z)+vec3f(brush*1.6,brush*0.9,0));
    let key = dot(n,vec3f(0.12,0.86,0.5));
    let wrap = saturate(key*0.6+0.42);
    let sky = max(0.0,dot(n,vec3f(0.15,0.62,0.77)));
    let edge = pow(1.0-saturate(n.z),2.4);
    let look = n.xy*vec2f(1,-1);
    let mirror = 0.5*(textureSampleLevel(plate,smp,coord+look*15*px,0).rgb+textureSampleLevel(plate,smp,coord+look*24*px+vec2f(0,-3)*px,0).rgb);
    let ao = mix(0.16,1.0,smoothstep(lipLine-1,lipLine+26,pixel.y))*smoothstep(-6,13,depth);
    let deep = vec3f(0.052,0.040,0.050);
    let flesh = vec3f(0.25,0.168,0.166);
    var surface = mix(deep,flesh,wrap)*(1+2.1*brush-0.2*furrow);
    surface = mix(surface,surface*vec3f(0.92,0.96,1.03),0.5);
    surface += mirror*vec3f(0.56,0.66,0.8)*(0.1+0.55*edge);
    surface += vec3f(0.62,0.72,0.84)*(0.085*pow(sky,9)+0.2*pow(sky,60)*smoothstep(0.004,0.03,brush+0.012));
    surface = mix(deep*0.6,surface,ao);
    surface += vec3f(0.55,0.65,0.78)*strand*2.1;
    let shaded = color*(1-0.5*shadow*(1-mask));
    return mix(shaded,surface,mask);
}

fn paint(uv: vec2f, seconds: f32) -> vec3f {
    let cycle = fract(seconds/24.0);
    let t = cycle*6.28318530718;
    let wide = textureDimensions(plate).x == 3840u;
    let origin = select(vec2f(260.5,-272),vec2f(0),wide);
    let size = select(vec2f(3319.0244,2160),vec2f(3840,1616),wide);
    let p = origin+uv*size;
    var q = p;
    let wind = moor_gale(t,p.x);
    let at = textureSampleLevel(field,smp,uv,0);
    if at.a>0 {
        let s = p.x*0.017+p.y*0.002;
        let flutter = sin(17*t-s+1.45*sin(5*t-0.42*s))+0.55*sin(22*t-1.42*s);
        let edge = smoothstep(0,24,min(min(p.x-origin.x,size.x+origin.x-p.x),size.y+origin.y-p.y));
        let sway = edge*at.a*((wind-0.27)*(11.0+2.5*sin(s*2.7))+(1.45+wind)*flutter);
        q -= vec2f(sway,sway*(0.12+0.20*sin(s*1.6)));
    }

    let ground = q;
    var bead = 0.0;
    var breath = 0.0;
    let lick = cycle*24-6.42;
    let mouth = smoothstep(-0.12,0.32,lick)*(1-smoothstep(1.06,1.53,lick));
    var lip = vec2f(-100);
    if p.x>1170 && p.x<2570 && p.y>400 && p.y<1300 {
        let rig = textureSampleLevel(layer,smp,(p-vec2f(1170,400))/vec2f(1400,1812),0);
        let clock = 6*t+0.39*sin(2*t)+0.23*sin(3*t-0.7);
        let lung = 0.5+0.5*cos(clock+0.28*cos(clock)-0.25);
        let lift = lung*lung-0.35;
        let pause = exp(14*(cos(t-2.6)-1));
        let shakeTime = cycle*24-15.58;
        let shake = exp(-7*shakeTime*shakeTime)*sin(13*shakeTime);
        let lag = exp(-6*shakeTime*shakeTime)*sin(13*shakeTime-1.1);
        let tilt = 0.007*sin(t*2)+0.031*pause-0.014*exp(15*(cos(t-5.3)-1))+0.047*shake;
        let pivot = p-vec2f(2022,732);
        let head = vec2f(2.2*sin(2*t+0.5)+3.5*pause, -3*lift+7.3*pause+1.65*sin(t*3)-5*mouth)+(tilt-0.016*mouth)*vec2f(-pivot.y,pivot.x);
        q -= rig.r*(head+vec2f(12*shake,4*lag));
        q -= rig.b*lift*vec2f((p.x-1590)*0.024,(p.y-931)*0.037);
        let flick = exp(210*(cos(t-1.46)-1))-0.46*exp(270*(cos(t-1.55)-1));
        let ear = moor_spot(q-vec2f(2172,725),vec2f(36,31));
        q -= vec2f(5,-11)*flick*ear;
        let twitch = exp(320*(cos(t-4.02)-1))-0.46*exp(370*(cos(t-4.12)-1));
        q -= vec2f(-7,-8)*twitch*moor_spot(q-vec2f(1875,704),vec2f(25,19));
        let locks = (wind-0.24)*8.4+(1.25+1.2*wind)*sin(14*t-rig.a*4.4-0.015*p.y)+0.95*sin(t*21-0.027*p.x);
        q -= rig.g*vec2f(locks+rig.r*8*lag,-0.16*locks);
        if p.x>1720 && p.y>500 && p.y<1080 {
            let nose = q-vec2f(2053,825);
            let jaw = moor_spot(nose-vec2f(0,40),vec2f(51,26));
            let chew = smoothstep(-0.15,0.6,sin(t*2+1));
            q -= jaw*chew*(1-mouth)*vec2f(3.2*sin(19*t),2.6*cos(19*t));
            lip = (q-vec2f(2050,852))*vec2f(1,-1);
            q.y -= 5.5*mouth*jaw*smoothstep(846,861,q.y);
            q += vec2f(1.5,2.7)*mouth*moor_spot(nose+vec2f(15,0),vec2f(18,18));
            let flare = vec2f(abs(nose.x)-21,nose.y);
            q -= vec2f(sign(nose.x)*flare.x,flare.y)*moor_spot(flare,vec2f(13,16))*0.29*lung;
            bead = moor_drop(q-vec2f(1843,684),cycle,11,96)+moor_drop(q-vec2f(2193,686),cycle+0.051,8,157)
                +moor_drop(q-vec2f(2098,913),cycle+0.16,14,147)+moor_drop(q-vec2f(1967,761),cycle+0.07,9,119)
                +moor_drop(q-vec2f(2163,773),cycle+0.033,13,170);
            if shakeTime>0 && shakeTime<1 && p.x>2100 {
                bead += moor_scatter(p-vec2f(2172,737),shakeTime-0.04,1);
                bead += moor_scatter(p-vec2f(2197,686),shakeTime-0.06,1)*0.7;
            }
            if shakeTime>0.2 && shakeTime<1.1 && p.x<1980 {
                bead += moor_scatter(p-vec2f(1855,713),shakeTime-0.26,-1);
            }
            if p.x>2045 && p.y>640 && p.y<1020 {
                let age = fract(clock/6.28318530718);
                let emission = smoothstep(0,0.19,age)*(1-smoothstep(0.35,0.93,age));
                let draft = moor_gale(t,2090);
                let local = p-vec2f(2072,830)-head-vec2f(12*shake,4*lag);
                let travel = age*(346+63*draft);
                let eddy = moor_noise((local-vec2f(travel,-age*27))/vec2f(428,362));
                let spread = smoothstep(0,240,local.x);
                let curl = vec2f(eddy.x*34,eddy.y*57-32*age+9*sin(age*7))*spread;
                let stretch = vec2f(0.24+1.85*age,0.36+1.49*age);
                let locus = vec2f(2072,830)+(local-curl-vec2f(155*max(age-0.34,0),0))/stretch;
                let cloud = textureSampleLevel(field,smp,(vec2f(max(2105,locus.x),locus.y)-origin)/size,0).g*smoothstep(2062,2108,locus.x);
                let gate = smoothstep(0,20,local.x)*(1-smoothstep(400,482,local.x))*(1-smoothstep(135,180,abs(local.y)));
                breath = cloud*emission*gate*(1.05+0.34*eddy.x);
            }
        }
        if q.x>1390 && q.x<1820 && q.y>685 && q.y<762 {
            let tuft = floor((q.x-1390)/48);
            let px = 1414+48*tuft;
            let py = 743+5*sin(0.83*tuft-2.2)-15*smoothstep(5,9,tuft);
            bead += moor_impact(q-vec2f(px,py),fract(cycle+tuft*0.71+0.22)*(11+tuft));
        }
        if q.y>606 && q.y<660 {
            bead += moor_impact(q-vec2f(1867,646),fract(cycle+0.54)*22)
                  + moor_impact(q-vec2f(2175,646),fract(cycle+0.16)*17)
                  + moor_impact(q-vec2f(2210,639),fract(cycle+0.73)*13);
        }
        if q.y>900 && q.y<1180 && q.x>1330 && q.x<1830 {
            bead += moor_drop(q-vec2f(1620,1046),cycle+0.14,16,136)
                  + moor_drop(q-vec2f(1646,1033),cycle+0.1,10,117)
                  + moor_drop(q-vec2f(1379,957),cycle+0.02,9,106)
                  + moor_drop(q-vec2f(1796,982),cycle+0.12,12,105);
        }
    }
    let coord = (q-origin)/size;
    let still = (ground-origin)/size;
    let dry = vec3f(0.225,0.248,0.27);
    let masks = textureSampleLevel(field,smp,still,0);
    var rgb = textureSampleLevel(plate,smp,still,0).rgb-masks.r*dry;
    var body = 0.0;
    if ground.x>1170 && ground.x<2570 && ground.y>400 && ground.y<1300 {
        let atlas = vec2f(1400,1812);
        let lift = vec2f(-1170,512);
        let behind = textureSampleLevel(layer,smp,(ground+lift)/atlas,0);
        let moved = textureSampleLevel(layer,smp,(q+lift)/atlas,0);
        let fur = textureSampleLevel(plate,smp,coord,0).rgb-textureSampleLevel(field,smp,coord,0).r*dry;
        rgb += moved.a*(fur-behind.rgb)-behind.a*(rgb-behind.rgb);
        body = moved.a;
    }
    if q.x>1310 && q.x<2190 && q.y>710 && q.y<1080 {
        let wet = body*smoothstep(0.29,0.74,min(rgb.b,rgb.g))*(1-smoothstep(1040,1080,q.y))*smoothstep(710,755,q.y);
        let glimmer = moor_noise(vec2f(q.x/90,q.y/166-8*cycle));
        rgb += wet*(glimmer.x*0.43+glimmer.y*0.18)*vec3f(0.75,0.92,1);
    }
    rgb += (breath-masks.g)*vec3f(0.252,0.252,0.259)+bead*vec3f(0.46,0.57,0.64);
    if lick>0 && lick<3.8 && abs(lip.x)<54 && lip.y > -20 && lip.y<71 {
        rgb = moor_lick(lip,lick,rgb,coord,size);
    }

    if at.b>0 {
        let drift = cycle+0.016*sin(t*3)+0.005*sin(5*t);
        let banks = moor_noise(vec2f(p.x/960-drift,p.y/351+0.034*sin(2*t)));
        let wisps = moor_noise(vec2f(p.x/519-drift,p.y/280)+banks*0.11);
        let density = banks.x+0.48*wisps.y;
        rgb += at.b*density*min(vec3f(0.063,0.089,0.106),rgb*0.56+0.012);
    }
    if p.x>2490 && p.x<2760 && p.y>507 && p.y<1020 {
        let chute = moor_spot(p-vec2f(2576,655),vec2f(7,22))+moor_spot(p-vec2f(2723,786),vec2f(12,39))
            +moor_spot(p-vec2f(2681,882),vec2f(16,54))+moor_spot(p-vec2f(2551,563),vec2f(12,20));
        let spray = moor_noise(vec2f(p.x/58,p.y/163-13*cycle));
        let current = p.y-0.344*(p.x-2595)-684;
        let stream = smoothstep(2595,2610,p.x)*(1-smoothstep(2710,2726,p.x))*exp(-current*current/74);
        let froth = moor_noise(vec2f(p.x/93-17*cycle,current/59));
        let pool = moor_spot(p-vec2f(2711,820),vec2f(22,10))+moor_spot(p-vec2f(2672,921),vec2f(16,6))
            +moor_spot(p-vec2f(2575,674),vec2f(12,5));
        let spume = moor_noise(p/vec2f(53,42)+vec2f(-5,9)*cycle);
        rgb += vec3f(0.15,0.29,0.37)*smoothstep(0.19,0.38,rgb.b)*(chute*spray.x+stream*froth.y+pool*(spume.x+0.15));
    }
    let slant = 0.085-0.017*sin(3*t)-0.023*sin(5*t);
    let strike = cycle*24-19.05;
    var flash = 0.0;
    if strike>0 && strike<1.6 {
        flash = exp(-strike*strike*900)+0.62*exp(-(strike-0.17)*(strike-0.17)*1400)+0.85*exp(-(strike-0.36)*(strike-0.36)*620)*(1+0.3*sin(strike*90))+0.3*exp(-max(strike-0.36,0)*4.2)*smoothstep(0.3,0.4,strike)*(1-smoothstep(1.2,1.6,strike));
        let cell = moor_spot((p-vec2f(2310,250))*vec2f(1,1.9),vec2f(1150,1150));
        let sky = smoothstep(0.17,0.42,rgb.b-0.35*rgb.r)*(1-smoothstep(380,560,p.y));
        let vapor = at.b*0.6+sky;
        rgb += flash*(cell*vapor*vec3f(0.19,0.25,0.36)+vec3f(0.011,0.014,0.02)+rgb*vec3f(0.05,0.07,0.1));
    }
    let rain = textureSampleLevel(detail,smp,fract(vec2f(p.x+slant*p.y,p.y)/1536.0-vec2f(0,13*cycle)),0).r;
    let shower = textureSampleLevel(detail,smp,fract(vec2f(p.x+0.115*p.y+17*sin(4*t),p.y)/1830.0-vec2f(0,21*cycle)),0).g;
    let light = 0.44+0.56*smoothstep(0.02,0.24,rgb.b);
    rgb += vec3f(0.74,0.88,1.0)*light*(1+1.6*flash)*(0.117*rain+0.054*shower-0.0019);
    return rgb;
}
