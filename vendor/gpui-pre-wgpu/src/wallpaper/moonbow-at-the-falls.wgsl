fn fallsNoise(q: vec2f) -> vec4f {
    return textureSampleLevel(layer, smp, fract(q) * (1023.0/1024.0) + 0.5/1024.0, 0) - 0.5;
}

fn fallsData(p: vec2f) -> vec4f {
    return textureSampleLevel(field, smp, (p+vec2f(32,0))/vec2f(2048,1536), 0);
}

fn movingPaint(p: vec2f, v: vec2f, phase: f32, still: f32) -> f32 {
    let a = fract(phase);
    let b = fract(phase+0.5);
    let s = smoothstep(0.0,0.5,abs(a-0.5));
    let sampleA = fallsData(p-v*(a-0.5)).a;
    let sampleB = fallsData(p-v*(b-0.5)).a;
    return (mix(sampleA,sampleB,s)-still)*0.245;
}

fn nightData(p: vec2f) -> vec4f {
    return textureSampleLevel(detail,smp,(p+vec2f(200,724))/vec2f(2216,1744),0);
}

fn flightStroke(q: vec2f, start: vec2f, end: vec2f, r: vec2f) -> f32 {
    let span = end-start;
    let u = saturate(dot(q-start,span)/dot(span,span));
    return length(q-start-span*u)-mix(r.x,r.y,u);
}

fn swift(p: vec2f, seconds: f32, bird: f32) -> f32 {
    let age = seconds-4.45-0.94*bird;
    let dx = -(105.0-16.0*bird)*age-4.8*age*age;
    if abs(p.x-1156.0-dx)>29.0 { return 0.0; }
    let glide = smoothstep(-1.3,-0.36,age)*(1.0-smoothstep(0.25,1.12,age));
    let phase = age*(19.0+bird*2.7)+bird*3.4+0.65*sin(age*3.1);
    let flap = sin(phase)*(1.0-glide*0.91);
    let dy = 9.0-27.0*bird+23.0*sin(1.05*age+bird*0.38)-2.5*age*age+flap*1.14;
    if abs(p.y+350.0-dy)>26.0 { return 0.0; }
    let bank = 0.44*sin(1.48*age-1.0+2.6*bird);
    let size = (0.86-0.23*bird)*(1.0+0.077*age);
    let delta = p-vec2f(1156.0+dx,-350.0+dy);
    let q = vec2f(dot(delta,vec2f(cos(bank),sin(bank))),dot(delta,vec2f(-sin(bank),cos(bank))))/size;
    var sdf = flightStroke(q,vec2f(-3.2,0),vec2f(4.5,2.7),vec2f(1.59,0.84));
    sdf = min(sdf,flightStroke(q,vec2f(3.2,2.1),vec2f(8.7,2.4),vec2f(0.96,0.07)));
    sdf = min(sdf,flightStroke(q,vec2f(3.2,2.1),vec2f(6.7,5.5),vec2f(0.93,0.06)));
    for (var i=0; i<2; i++) {
        let side = f32(i)*2.0-1.0;
        let joint = vec2f(side*(7.5-2.2*flap*flap),-3.2+flap*6.2+side*0.6);
        let tip = joint+vec2f(side*(8.4-2.8*abs(flap))+2.7,1.2+3.8*side+6.6*sin(phase-0.61)*(1.0-0.91*glide));
        sdf = min(sdf,flightStroke(q,vec2f(0,0.6),joint,vec2f(1.5,1.87)));
        sdf = min(sdf,flightStroke(q,joint,tip,vec2f(1.87,0.04)));
    }
    let reveal = smoothstep(-3.6,-2.1,age)*(1.0-smoothstep(2.15,3.55,age));
    return reveal*(1.0-smoothstep(-0.88,0.87,sdf*size));
}

fn moonlitSky(uv: vec2f, p: vec2f, pixels: vec2f, source: vec3f, t: f32) -> vec3f {
    var m = nightData(p);
    var color = source;
    let a = 6.2831853*t;
    if m.a>0.0 {
        let group = select(select(1.7,3.8,p.y < -410.0),0.0,p.y > -270.0);
        let breeze = sin(5.0*a+group)+0.38*sin(9.0*a-group);
        let sway = m.a*m.a*(3.0-2.0*m.a)*vec2f(0.73*breeze,1.56*breeze+0.38*sin(7.0*a+group));
        let under = textureSampleLevel(detail,smp,(p+vec2f(200,1596))/vec2f(2216,1744),0);
        let twig = textureSampleLevel(detail,smp,(p+sway+vec2f(200,1596))/vec2f(2216,1744),0).a;
        let ink = textureSampleLevel(plate,smp,uv+sway/pixels,0).rgb;
        color = mix(mix(source,under.rgb,under.a),ink,twig);
        m.g *= 1.0-twig;
    }
    if m.b>0.0 {
        let glint = fract((p.x-p.y*0.58)/239.0+3.0*t);
        let shine = exp2(-245.0*(glint-0.5)*(glint-0.5));
        color += vec3f(0.82,0.93,1.0)*m.b*(shine*0.93-0.23);
    }
    if m.g>0.0 {
        let wave = fallsNoise(p/713.0+vec2f(t,0.0));
        let phase = fract(3.0*t+0.0015*p.y);
        let second = fract(phase+0.5);
        let drift = vec2f(112,-17);
        let q = p+wave.gb*22.0;
        let one = nightData(q+drift*(phase-0.5)).r;
        let two = nightData(q+drift*(second-0.5)).r;
        let moving = mix(one,two,smoothstep(0.0,0.5,abs(phase-0.5)));
        color += vec3f(0.94,1.0,1.08)*m.g*((moving-m.r)*0.43+wave.g*0.092);
    }
    let moon = length(p-vec2f(1156,-350));
    if moon<176.0 {
        let veil = fallsNoise(p/550.0+vec2f(t,0.0));
        let cover = smoothstep(-0.15,0.4,veil.g+0.12*sin(a+1.6));
        color *= 1.0-0.18*cover*(1.0-smoothstep(42.0,176.0,moon));
    }
    if t<0.38 && p.x>675.0 && p.x<1510.0 && p.y< -265.0 && p.y> -466.0 {
        let silhouettes = max(swift(p,t*24.0,0.0),swift(p,t*24.0,1.0));
        let air = smoothstep(0.065,0.24,color.g);
        color = mix(color,min(color,vec3f(0.061,0.071,0.094)),silhouettes*air*0.93);
    }
    return saturate(color);
}

fn dropOnStone(p: vec2f, center: vec2f, age: f32) -> f32 {
    let d = length((p-center)*vec2f(1,3.8));
    let r = d-55.0*age;
    return sin(r*0.49)*exp2(-r*r*0.011)*smoothstep(0.0,0.08,age)*(1.0-smoothstep(0.19,1.0,age));
}

fn turn(v: vec2f, angle: f32) -> vec2f {
    let c = cos(angle);
    let s = sin(angle);
    return vec2f(c*v.x-s*v.y,s*v.x+c*v.y);
}

fn headlight(p: vec2f, uv: vec2f, pixels: vec2f, t: f32, incoming: vec3f) -> vec3f {
    let time = 24.0*t;
    let a = 6.2831853*t;
    let lookUp = smoothstep(1.0,3.8,time)-smoothstep(6.7,9.3,time);
    let lookDown = smoothstep(12.0,13.8,time)-smoothstep(15.7,18.3,time);
    let tilt = -0.283*lookUp+0.201*lookDown+0.021*sin(a*4.0);
    let elevation = -0.076+tilt*1.72+0.058*sin(a*2.0);
    let yaw = 0.235+0.123*sin(a*2.0)+0.4*lookDown;
    let c = cos(yaw);
    let s = sin(yaw);
    let cycle = 5.0*t+0.048*sin(2.0*a)+0.031*sin(3.0*a);
    let breath = cos(6.2831853*cycle);
    let shift = vec2f(-0.27,-0.69)*(breath-1.0);
    let pivot = vec2f(116,579);
    let hinge = pivot+shift;
    let mount = hinge+turn(vec2f(143.0,563.5)-pivot,tilt);
    let local = turn(p-mount,-elevation);
    let ray = local-vec2f(9.4*c,0);
    var color = incoming;
    if p.x>90.0 && p.x<179.0 && p.y>534.0 && p.y<612.0 {
        let q = pivot+turn(p-hinge,-tilt);
        let faceMask = textureSampleLevel(detail,smp,(clamp(q,vec2f(81,521),vec2f(179,619))+vec2f(-80,352))/vec2f(2216,1744),0).a;
        let portrait = textureSampleLevel(plate,smp,uv+(q-p)/pixels,0).rgb;
        let blank = textureSampleLevel(plate,smp,uv+vec2f(82,-25)/pixels,0).rgb;
        let collar = 574.0+0.43*(p.x-110.0)+0.74*max(0.0,p.x-124.0)+0.55*max(0.0,p.x-133.0);
        let opening = 1.0-smoothstep(collar-1.0,collar+0.5,p.y);
        let clean = smoothstep(100.0,107.0,p.x)*(1.0-smoothstep(162.0,178.0,p.x))*smoothstep(540.0,550.0,p.y)*(1.0-smoothstep(599.0,606.0,p.y));
        let neck = textureSampleLevel(plate,smp,uv+(vec2f(130.0,586.0)-p+0.32*(p-vec2f(134.0,593.0)))/pixels,0).rgb;
        let throat = smoothstep(576.0,584.0,p.y)*(1.0-smoothstep(136.0,138.0,p.x))*smoothstep(111.0,120.0,p.x);
        let beard = smoothstep(593.0,597.0,q.y)*(1.0-smoothstep(136.0,140.0,q.x));
        let jaw = mix(portrait,min(portrait,neck*0.78),beard);
        color = mix(color,mix(mix(color,mix(blank,neck,throat),clean),jaw,faceMask),opening);
    }
    if abs(local.y)<6.0 && local.x > -5.0 && local.x<14.0 {
        let h = sqrt(max(0.0,4.2*4.2-local.y*local.y));
        let axial = (local.x+s*h)/c;
        let normal = vec3f(-s*h,local.y,c*h)/4.2;
        let face = vec2f(ray.x/s,ray.y);
        let edge = length(face);
        let bevel = smoothstep(6.3,6.8,axial);
        let surface = vec2f(142.0+axial*0.81,563.6+local.y-axial*0.075);
        let pigment = textureSampleLevel(plate,smp,uv+(surface-p)/pixels,0).rgb;
        let body = vec3f(0.084,0.048,0.071)+vec3f(0.074,0.087,0.1)*max(0.0,dot(normal,vec3f(-0.2,-0.97,0.07)));
        let shell = mix(body,pigment,0.81)+vec3f(0.054,0.006,0.006)*bevel;
        let lens = mix(vec3f(0.83,0.73,0.72),shell,smoothstep(1.2,4.4,edge));
        let shape = max(abs(local.y)-4.2,max(-2.0*c-s*h-local.x,ray.x-s*h));
        color = mix(color,mix(shell,lens,smoothstep(8.15,10.45,axial)),1.0-smoothstep(-1.22,1.34,shape));
    }
    let radius2 = dot(ray,ray);
    if radius2<2200.0 {
        let hotspot = textureSampleLevel(plate,smp,uv+(vec2f(152.4,562.9)+ray-p)/pixels,0).rgb;
        let fringe = length(ray*vec2f(1.0,0.9));
        let spill = smoothstep(-6.0,-0.5,ray.x)*(1.0-smoothstep(2.0,14.0,fringe));
        color = mix(color,hotspot,spill*0.87);
        color += vec3f(1,0.28,0.18)*0.064*exp2(-radius2/124.0);
        color += vec3f(1,0.84,0.69)*exp2(-radius2/6.4)*(0.116+0.15*s);
    }
    if ray.x>0.0 && ray.x<722.0 {
        let distance = ray.x/c;
        let width = 6.4+0.184*distance;
        let ordinate = ray.y/width;
        if abs(ordinate)<1.9 {
            let depth = distance*s;
            let extent = width*sqrt(max(0.0,1.0-ordinate*ordinate))/c;
            var density = 0.0;
            for (var k=0; k<4; k++) {
                let z = depth+extent*(0.5*f32(k)-0.75);
                let samplePoint = p+vec2f(0.48,-0.84)*z;
                let fog = fallsNoise(samplePoint/1280.0+vec2f(t,t));
                density += max(0.0,0.24+0.63*fog.g+0.18*fog.b);
            }
            let scatter = exp2(-2.95*ordinate*ordinate)+0.36*exp2(-1.32*ordinate*ordinate);
            let flecks = fallsNoise(p/238.0+vec2f(t*5.0,t*3.0)).a;
            let shaft = (0.25+0.75*density)*scatter+smoothstep(0.38,0.5,flecks)*exp2(-2.1*ordinate*ordinate)*1.3;
            let tint = mix(vec3f(1.0,0.58,0.36),vec3f(0.88,0.85,0.86),smoothstep(18.0,274.0,distance));
            color += tint*shaft*0.083/(1.0+distance*0.0065)*(1.0-smoothstep(300.0,615.0,distance))*smoothstep(1.0,19.0,distance);
        }
    }
    if p.x>132.0 && p.x<304.0 && p.y>467.0 && p.y<653.0 {
        let mouth = hinge+turn(vec2f(143,584)-pivot,tilt);
        let q = turn(p-mouth,-tilt);
        let distance = max(0.0,q.x);
        let age = fract(cycle-distance*0.0033);
        let puff = smoothstep(0.0,0.07,age)*(1.0-smoothstep(0.16,0.36,age));
        let swirl = fallsNoise(p/87.0+vec2f(-t*14.0,t*6.0));
        let width = 2.8+distance*0.226;
        let rise = (q.y-0.042*distance+0.0035*distance*distance)/width+swirl.g*1.6;
        let vapor = puff*exp2(-1.75*rise*rise)*smoothstep(1.0,14.0,q.x)*(1.0-smoothstep(29.0,101.0,distance))*max(0.0,0.72+swirl.b*1.58);
        let lit = exp2(-ray.y*ray.y/153.0);
        color += vapor*(vec3f(0.085,0.097,0.124)+vec3f(0.19,0.078,0.024)*lit);
    }
    if p.y>700.0 && p.y<880.0 && p.x<320.0 {
        let warm = smoothstep(0.025,0.19,incoming.r-incoming.b);
        let offset = (p.x-189.0+tilt*165.0)/52.0;
        color += vec3f(1,0.48,0.24)*warm*(0.245*lookDown*exp2(-offset*offset)-0.115*lookUp);
    }
    return color;
}

fn paint(uv: vec2f, seconds: f32) -> vec3f {
    let size = vec2f(textureDimensions(plate));
    let source = textureSampleLevel(plate,smp,uv,0).rgb;
    let wide = size.x > 3300.0;
    let scale = select(45.0/41.0,1.0,wide);
    let p = uv*size*scale - select(vec2f(789.46,722),vec2f(1050,450),wide);
    let t = fract(seconds/24.0);
    if p.x>2015.0 { return source; }
    if p.y<35.0 {
        if p.x<90.0 { return source; }
        return moonlitSky(uv,p,size*scale,source,t);
    }
    if p.x<0.0 { return source; }
    let m = fallsData(p);
    let x = p.x;
    let y = p.y;
    var color = source;
    if x<328.0 && y>697.0 && y<890.0 {
        let glint = smoothstep(0.025,0.19,source.r-source.b)*smoothstep(0.07,0.42,source.r);
        let ripple = dropOnStone(p,vec2f(176,842),fract(t*13.0))
            +dropOnStone(p,vec2f(212,790),fract(t*11.0+0.3))
            +dropOnStone(p,vec2f(194,729),fract(t*9.0+0.72))
            +dropOnStone(p,vec2f(222,831),fract(t*8.0+0.12));
        color += vec3f(1,0.55,0.32)*glint*(0.29*ripple+0.31*fallsNoise(p/vec2f(277,120)+vec2f(t*3.0,t)).a);
    }
    let dx = x-879.0;
    let arc = y-362.0-0.000246*dx*dx;
    let spectrum = smoothstep(354.0,782.0,x)*(1.0-smoothstep(1780.0,1930.0,x));
    let nearBow = abs(arc)<132.0 && spectrum>0.0;
    if m.r>0.0 {
        let gravity = sqrt(max(30.0,y-57.0));
        let bend = select(select(0.06,1.0,x>329.0),0.56,x>1235.0);
        let travel = vec2f(-29.0*bend,5.65*gravity);
        let along = x + 10.27*bend*gravity;
        let depth = gravity*31.0;
        let small = fallsNoise(vec2f(along/590.0,depth/1240.0-3.0*t)+vec2f(0.0,x*0.00014));
        let surge = fallsNoise(vec2f(along/1120.0,depth/2150.0-2.0*t)+small.gb*0.016);
        let jets = fallsNoise(vec2f(along/428.0+surge.r*0.008,depth/635.0-6.0*t)).r;
        let texture = movingPaint(p,travel,34.0*t+along*0.0043,m.a);
        let foaming = (0.121*surge.r+0.098*small.r+0.058*jets);
        let light = smoothstep(0.11,0.45,source.g);
        color += vec3f(0.94,1.0,1.09)*m.r*(texture+foaming*(0.47+0.71*light));
    }
    if m.g>0.0 || nearBow {
        let wind = fallsNoise(p/1280.0+vec2f(t,t));
        let cloud = fallsNoise(p/820.0+vec2f(t,2.0*t)+wind.bg*0.099);
        let wisp = fallsNoise(p/460.0+vec2f(2.0*t,3.0*t)+cloud.gb*0.064);
        let spray = wind.g*0.59+cloud.b*0.42+wisp.g*0.29;
        if m.g>0.0 {
            let plume = smoothstep(536.0,625.0,y)*(1.0-smoothstep(824.0,1017.0,y))*smoothstep(480.0,590.0,x)*(1.0-smoothstep(1170.0,1260.0,x));
            let rolling = fallsNoise(p/vec2f(785,517)+vec2f(t,3.0*t)+wind.gb*0.046).g;
            let mist = 0.102*wind.g+0.034*cloud.b+0.016*wisp.g+0.045*rolling*plume;
            color += m.g*vec3f(0.97,1.0,1.12)*mist;
        }
        if nearBow {
            let d = (vec3f(arc)+vec3f(21,3,-23))/35.0;
            let bands = exp2(-d*d);
            let density = fallsNoise(p/2130.0+vec2f(t,t)).b;
            color += spectrum*bands*(0.016+0.118*density+0.108*spray);
        }
    }
    if m.b>0.0 {
        let motion = vec2f(52.0,13.0);
        let foam = fallsNoise(vec2f(x/647.0-3.0*t,(y-0.25*x)/277.0)).a;
        let rapids = movingPaint(p,motion,37.0*t+y*0.008,m.a);
        color += m.b*vec3f(0.91,1.0,1.11)*(rapids+foam*0.073);
    }
    if x>24.0 && x<885.0 && y>65.0 && y<975.0 {
        color = headlight(p,uv,size*scale,t,color);
    }
    return saturate(color);
}
