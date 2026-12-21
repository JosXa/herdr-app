fn oval(p:vec2f, size:vec2f) -> f32 {
    let d = p / size;
    return exp2(-dot(d,d));
}

fn spark(t:f32, at:f32) -> f32 {
    let d = t-at;
    return exp2(-abs(d)*5.5) + .72*exp2(-abs(d-.29)*12.);
}

fn skyUV(p:vec2f) -> vec2f {
    return (p-vec2f(1100,40))/vec2f(2740,1040);
}

fn limb(x:f32) -> f32 {
    let d = x-3800.;
    return 421.7+d*(.00667+.0000445*d);
}

fn surface(p:vec2f, distance:f32, bolts:vec3f) -> vec3f {
    let x = p.x+distance;
    let q = vec2f(x,p.y+limb(x)-limb(p.x));
    let earth = textureSampleLevel(field,smp,skyUV(q),0);
    let flash = mix(mix(bolts.x,bolts.y,smoothstep(2990.,3140.,x)),bolts.z,smoothstep(3300.,3405.,x));
    return earth.rgb*(1.+earth.a*vec3f(.82,.78,.7)*(flash-.82));
}

fn bead(p:vec2f, root:vec2f, span:f32, u:f32) -> vec3f {
    let fall = smoothstep(.11,.83,u);
    let center = root+vec2f(1.7*sin(13.*fall)+.58*sin(57.*fall),span*(.75*fall+.25*fall*fall));
    let d = p-center;
    let strength = smoothstep(.0,.13,u)*(1.-smoothstep(.85,1.,u));
    let core = oval(d,vec2f(3.4,6.1));
    let glint = oval(d-vec2f(-1.3,3),vec2f(1.45,1.9))+.46*oval(d+vec2f(-1,4),vec2f(1.,1.4));
    let film = oval(d+vec2f(0,16),vec2f(1.4,17))*smoothstep(0.,27.,p.y-root.y);
    return strength*(vec3f(.52,.61,.68)*glint-vec3f(.11,.13,.15)*core+vec3f(.086,.092,.1)*film);
}

fn sprig(rgb:vec3f,p:vec2f,tile:vec2f,delta:vec2f,weight:f32) -> vec3f {
    let atlas = vec2f(2048,1024);
    let back = textureSampleLevel(detail,smp,tile/atlas,0);
    let leaf = textureSampleLevel(detail,smp,(tile+delta)/atlas,0);
    let art = textureSampleLevel(layer,smp,skyUV(p+delta),0).rgb;
    let bg = mix(rgb,back.rgb,smoothstep(.002,.16,back.a));
    let restored = art+(bg-leaf.rgb)*(1.-leaf.a);
    return mix(rgb,mix(bg,restored,smoothstep(0.,.11,leaf.a)),weight);
}

fn det2(u:vec2f,v:vec2f) -> f32 {
    return u.x*v.y-u.y*v.x;
}

fn hinge(p:vec2f, width:vec3f) -> vec4f {
    let depth = vec3f(319.332,-105.192,.25228);
    let x = width.xy-p*width.z;
    let y = depth.xy-p*depth.z;
    let area = det2(x,y);
    let uv = vec2f(det2(p,y),det2(x,p))/select(min(-.001,area),max(.001,area),area>0.);
    let edges = min(uv,1.-uv)*abs(area)/vec2f(length(y),length(x));
    return vec4f(uv,min(edges.x,edges.y),area);
}

fn binding(p:vec2f, panel:f32) -> vec3f {
    return textureSampleLevel(detail,smp,(vec2f(panel,512)+.5+511.*saturate(p))/vec2f(2048,1024),0).rgb;
}

fn brassWire(c:vec3f, distance:f32, radius:f32, shine:f32) -> vec3f {
    let s = distance/radius;
    let color = mix(vec3f(.085,.058,.043),vec3f(.6,.44,.27),shine*exp2(-3.2*(s+.38)*(s+.38)));
    return mix(c,color,1.-smoothstep(radius-1.1,radius+1.1,abs(distance)));
}

fn globe(c:vec3f, p:vec2f, a:f32, moon:bool) -> vec3f {
    let radial = dot(p,p);
    if radial>1.16 {return c;}
    let normal = vec3f(p,sqrt(max(0.,1.-radial)));
    let n = vec3f(dot(normal.xy,vec2f(.918,.396)),dot(normal.xy,vec2f(-.396,.918)),normal.z);
    let longitude = fract(.5+atan2(n.x,n.z)*.15915494+a);
    let latitude = .5+asin(clamp(n.y,-1.,1.))*.31830989;
    let map = textureSampleLevel(detail,smp,(vec2f(1024.5,.5)+vec2f(1023,511)*vec2f(longitude,latitude))/vec2f(2048,1024),0).rgb;
    let diffuse = saturate(dot(normal,vec3f(-.62,-.38,.69)));
    let edge = pow(1.-normal.z,3.);
    let sheen = oval(p+vec2f(.4,.3),vec2f(.12,.07));
    let enamel = select(mix(vec3f(dot(map,vec3f(.3,.55,.15))),map,.72),vec3f(.42,.32,.22)*(.8+.9*map.r),moon);
    let lit = enamel*(.34+diffuse*.86)+edge*(1.-normal.y)*vec3f(.09,.085,.11)+vec3f(.2,.15,.09)*sheen;
    let aa = select(.03,.11,moon);
    return mix(c,lit,1.-smoothstep(1.-aa,1.+aa,radial));
}

fn orrery(c:vec3f,p:vec2f,t:f32) -> vec3f {
    let lift = smoothstep(2.,6.1,t)*(1.-smoothstep(17.6,22.,t));
    if lift<=0. {return c;}
    let angle = lift*1.72;
    let closed = vec3f(261.127,39.565,-.12078);
    let cover = closed*cos(angle)+vec3f(0,-306,-.067)*sin(angle);
    let leaf = hinge(p,closed);
    let lid = hinge(p,cover);
    let rise = smoothstep(5.1,8.4,t)*(1.-smoothstep(15.,18.5,t));
    let turn = .83*(t-8.);
    let base = vec2f(261.,-25.);
    let shadow = p-base;
    let exposed = smoothstep(0.,.04,lift);
    var paintColor = c;
    if leaf.z > -1.5 {
        let paper = binding(vec2f(leaf.x,1.-leaf.y),0.);
        let shade = .42+.5*smoothstep(.0,.68,lift*leaf.x);
        let ao = oval(shadow-vec2f(20,1),vec2f(87,23));
        let umbra = oval(shadow-vec2f(48,6),vec2f(70,20));
        let foot = length(shadow/vec2f(57.,17.));
        let page = paper*shade*(1.-rise*(.42*ao+.3*umbra));
        let stand = brassWire(page*.45,foot-.82,.13,.42);
        paintColor = mix(c,mix(page,stand,rise*(1.-smoothstep(.93,1.07,foot))),smoothstep(-1.8,.9,leaf.z));
    }
    if lid.z > -3.2 && abs(lid.w)>20. {
        let inner = lid.w>0.;
        let uv = select(lid.xy,vec2f(lid.y,1.-lid.x),inner);
        let face = binding(uv,select(1024.,512.,inner));
        let shade = select(1.-.48*sin(angle),.55+.45*lid.x,inner);
        let rim = mix(vec3f(.12,.085,.062),vec3f(.4,.28,.17),smoothstep(-2.,0.,lid.z));
        let color = mix(rim,face*shade,smoothstep(-.6,1.4,lid.z));
        paintColor = mix(paintColor,color,smoothstep(-3.2,-.9,lid.z));
    }
    if rise>0. && abs(shadow.x)<164. && shadow.y<18. && shadow.y> -246. {
        let q = (shadow+vec2f(0,122.*rise))/max(.001,rise);
        let arm = vec2f(131.*cos(turn),38.*sin(turn)-20.*cos(turn));
        let moon = q-arm;
        var m = paintColor;
        if q.y>56. && q.y<125. {
            let thickness = 5.+9.*smoothstep(95.,121.,q.y)+6.*oval(vec2f(0,q.y-91.),vec2f(1,5));
            m = brassWire(m,q.x,thickness,.95);
        }
        let r = vec2f(.918*q.x+.396*q.y,-.396*q.x+.918*q.y);
        let meridian = length(r*vec2f(1.34,1.))-89.;
        let track = vec2f(q.x,(q.y+.15267*q.x)*3.44737);
        let distance = (length(track)-131.)*mix(.29,1.,pow(abs(track.x)/max(.1,length(track)),6.));
        let glint = .68+.28*cos(.043*q.x+.028*q.y);
        m = brassWire(m,meridian,3.8,glint);
        if abs(r.y)<97. {m = brassWire(m,r.x,3.4,.8);}
        if track.y<=0. {m = brassWire(m,distance,1.5,.77);}
        if sin(turn)<0. {m = globe(m,moon/17.,.19,true);}
        m = globe(m,q/72.,.08+.063*(t-7.),false);
        if r.x>0. {m = brassWire(m,meridian,3.8,glint);}
        if track.y>0. {m = brassWire(m,distance,1.6,glint);}
        if sin(turn)>=0. {m = globe(m,moon/17.,.19,true);}
        paintColor = mix(paintColor,m,smoothstep(0.,.06,rise));
    }
    return mix(c,paintColor,exposed);
}

fn paint(uv:vec2f, seconds:f32) -> vec3f {
    let wide = textureDimensions(plate).x == 3840u;
    let dims = select(vec2f(3024,1968)*90./82.,vec2f(3840,1616),wide);
    let offset = select(vec2f(237.*90./82.,-272.),vec2f(0.),wide);
    let p = uv*dims+offset;
    let cycle = fract(seconds/24.);
    let a = 6.283185307*cycle;
    let t = cycle*24.;
    var c = textureSampleLevel(plate,smp,uv,0).rgb;
    if p.x>1300. && p.y>100. && p.y<995. {
        let glass = textureSampleLevel(layer,smp,skyUV(p),0);
        let h = p.y-limb(p.x);
        let source = textureSampleLevel(field,smp,skyUV(p),0);
        if h > -9. {
            let bolts = vec3f(1.66*spark(t,4.6)+1.2*spark(t,16.9)+.6*spark(t,17.74),
                1.5*spark(t,10.26)+1.38*spark(t,20.78),1.52*spark(t,1.94)+1.21*spark(t,11.38));
            let span = mix(151.,247.,smoothstep(0.,410.,h))*(1.-smoothstep(3510.,3840.,p.x));
            let u = fract(cycle+.5);
            let d = span*(u-.5);
            let lead = surface(p,d,bolts);
            let tail = surface(p,d-select(-span,span,u>.5),bolts);
            let handoff = .093*sin(.006*p.x+.007*h)+.036*sin(.022*h-.008*p.x);
            let blend = smoothstep(-.108,.108,select(u,u-1.,u>.5)+handoff);
            let travel = mix(lead,tail,select(1.-blend,blend,u>.5));
            let through = glass.rgb-source.rgb;
            let density = min(vec3f(1.),glass.rgb/max(source.rgb,vec3f(.012)));
            let painted = travel*density+max(through,vec3f(0.));
            c = mix(c,painted,glass.a*smoothstep(-9.,15.,h));
        }
        if h < -10. && p.x>1850. {
            let glow = glass.a*smoothstep(1850.,2170.,p.x)*(1.-smoothstep(-72.,-10.,h));
            let fold = sin(p.x*.011+2.*a)+.41*sin(.026*p.x+3.*a+.9);
            let shift = vec2f(36.*sin(a+.003*p.x)+11.*fold,14.*fold+6.*sin(a-.007*p.x));
            let arc = textureSampleLevel(field,smp,skyUV(p+shift*glow),0).rgb;
            let ray = .26*sin(.018*p.x+3.*a)+.11*sin(.062*p.x+5.*a)+.25*sin(.005*p.x-a);
            c += glow*(arc-source.rgb+max(arc-vec3f(.046,.079,.114),vec3f(0.))*(ray+.19));
        }
    }
    if p.x>1550. && p.y>80. && p.y<920. {
        if p.x<2300. {
            c += bead(p,vec2f(1966,207),310.,fract(cycle+.14))*vec3f(1.,.72,.44);
            c += bead(p,vec2f(1630,284),198.,fract(cycle+.68))*.63;
            c += bead(p,vec2f(2247,144),246.,fract(cycle+.47))*.83;
        } else if p.x>3180. {
            c += bead(p,vec2f(3378,385),339.,fract(cycle+.26));
            c += bead(p,vec2f(3568,493),229.,fract(2.*cycle+.79))*.72;
            c += bead(p,vec2f(3289,302),265.,fract(cycle+.84))*.63;
        }
    }
    if p.x>1100. && p.x<1470. && p.y>210. && p.y<900. {
        let sway = .66*sin(5.*a+.4*sin(2.*a))+.23*sin(9.*a+1.6)+.14*sin(16.*a);
        if p.x>1260. && p.y<430. {
            let q = p-vec2f(1398,227);
            let hang = smoothstep(0.,70.,q.y);
            let lower = smoothstep(72.,122.,q.y);
            let swing = .086*sway+.025*lower*sin(7.*a-1.6);
            var delta = vec2f(q.y,-q.x)*swing*hang;
            delta.y += .041*sin(11.*a+.9)*max(p.x-1395.,0.)*hang;
            delta.x += 2.2*lower*sin(9.*a-.9);
            c = sprig(c,p,p-vec2f(920,130),delta,hang);
        }
        if p.x<1250. && p.y>730. {
            let q = p-vec2f(1110,819);
            let tip = smoothstep(0.,50.,q.x);
            let rock = .044*sin(7.*a-.5)+.019*sin(13.*a+1.5)-.021*sway;
            let delta = vec2f(-q.y,q.x)*rock*tip+vec2f(.71,.91)*tip*sin(16.*a+.041*q.y);
            c = sprig(c,p,p-vec2f(370,585),delta,tip);
        }
    }
    if p.x>1310. && p.x<1610. && p.y>920. && p.y<1260. {
        let flex = (smoothstep(4.8,6.4,t)-smoothstep(7.,9.1,t))+.36*(smoothstep(9.,9.66,t)-smoothstep(9.7,10.76,t))+.62*(smoothstep(17.,18.1,t)-smoothstep(18.9,21.6,t));
        let local = p-vec2f(1310,920);
        let bend = flex*(1.-smoothstep(1070.,1248.,p.y));
        let delta = vec2f(.066*(1230.-p.y),.066*(p.x-1450.)-2.)*bend;
        let orig = textureSampleLevel(detail,smp,local/vec2f(2048,1024),0);
        let sock = textureSampleLevel(detail,smp,(local+delta)/vec2f(2048,1024),0).a;
        let yarn = textureSampleLevel(plate,smp,uv+delta/dims,0).rgb;
        let behind = mix(c,orig.rgb,smoothstep(.001,.08,orig.a));
        c = mix(c,mix(behind,yarn,sock),smoothstep(.0,.08,bend));
    }
    if p.x>730. && p.x<1930. && p.y>420. {
        let flame = .108*sin(9.*a+sin(7.*a))+.052*sin(23.*a)+.029*sin(41.*a+.8)+.065*sin(5.*a);
        let light = oval(p-vec2f(1209,991),vec2f(68,60));
        let spill = oval(p-vec2f(1214,1015),vec2f(280,144));
        c *= 1.+vec3f(.89,1.,.79)*flame*(light+.54*spill);
        c += vec3f(.14,.08,.019)*spill*flame;
    }
    if p.x>2490. && p.x<3130. && p.y>854. && p.y<1310. {
        c = orrery(c,p-vec2f(2574,1252),t);
    }
    return saturate(c);
}
