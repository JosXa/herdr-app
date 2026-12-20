const tau = 6.28318530718;
const clay = false;

fn spin(v: vec2f, a: f32) -> vec2f {
    let c = cos(a);
    let s = sin(a);
    return vec2f(c*v.x-s*v.y,s*v.x+c*v.y);
}

fn bell(x:f32) -> f32 {
    return exp(-x*x);
}

fn reel(q:vec2f, angle:f32, back:vec3f, tile:vec2f) -> vec3f {
    let ray = vec2f(.11,-.23);
    let lamp = normalize(vec3f(-.83,-.59,.48));
    let p = q*vec2f(1.0,1.022);
    let radius = length(p);
    let local = spin(p,-angle);
    let wear = textureSampleLevel(detail,smp,local*.044+.5,0).a-.5;
    let spoke = round(atan2(local.y,local.x)*6/tau)*tau/6+angle;
    let spokeAxis = vec2f(cos(spoke),sin(spoke));
    let hole = p-10.0*spokeAxis;
    let d = length(hole);
    let b = dot(hole,ray);
    let z = clamp((sqrt(max(0.,b*b-dot(ray,ray)*(dot(hole,hole)-5.3)))-b)/dot(ray,ray),0.,6.);
    let wall = normalize(vec3f(-hole-ray*z,.015));
    let inset = max(0.,dot(wall,lamp))*(1.-smoothstep(0.,6.,z))*(1.-smoothstep(4.5,6.,z));
    let cavity = .18+.65*inset-.13*smoothstep(2.,6.,z);
    let bevel = smoothstep(13.45,15.25,radius)-smoothstep(5.3,6.6,12.-radius);
    let normal = normalize(vec3f(bevel*p/max(.1,radius)-hole/max(.1,d)*(1.-smoothstep(2.6,3.8,d)),.66));
    let fresnel = max(0.,dot(normal,lamp));
    let glint = pow(max(0.,dot(normal,normalize(lamp+vec3f(0,0,1)))),11.);
    var face = .51+.71*fresnel+.36*glint+.17*wear;
    face *= 1.-.25*bell((radius-13.35)*2.);
    face *= .85+.15*smoothstep(-14.,3.,p.y);
    face = mix(cavity,face,smoothstep(1.85,2.75,d));
    let tooth = max(abs(dot(p,vec2f(-spokeAxis.y,spokeAxis.x)))-1.04,radius-6.1);
    let hub = min(radius-3.85,tooth);
    let axle = .23+.49*bell(hub*1.7)*(.55-.45*dot(p,lamp.xy)/max(radius,.1))+.35*bell((radius-2.25)*2.)+.15*bell(radius);
    face = mix(mix(axle,.08,smoothstep(-.4,.51,hub)),face,smoothstep(5.45,6.52,radius));
    if clay { return mix(vec3f(.13,.16,.18),vec3f(.87,.86,.81)*face,1.-smoothstep(14.8,15.1,radius)); }
    let painted = textureSampleLevel(layer,smp,(tile+vec2f(24.)+local)/1024.,0).rgb;
    let relief = mix(.55+.4*inset,.8+.3*fresnel+.18*glint,smoothstep(1.85,2.75,d));
    let core = mix(1.+.12*bell(hub*1.7),relief,smoothstep(5.45,6.52,radius));
    let shadow = smoothstep(14.3,17.1,length(p-vec2f(.78,.97)));
    return mix(back*(.72+.28*shadow),painted*core*1.14,1.-smoothstep(14.6,15.5,radius));
}

fn ripple(w:vec2f, t:f32, rate:f32) -> vec2f {
    let cell=floor(w);
    let h=fract(sin(dot(cell,vec2f(127.1,311.7)))*43758.55);
    let life=fract(t*rate+h);
    let d=fract(w)-.5-(vec2f(fract(h*17.3),fract(h*41.9))-.5)*.36;
    let r=length(d);
    let x=(r-life*.46)*31.;
    let amp=(1.-life)*(1.-life)*smoothstep(0.,.04,life);
    return d/max(r,.001)*sin(x)*bell(x*.42)*amp;
}

fn flash(t:f32, start:f32) -> f32 {
    let dt=t-start;
    return .57*bell(dt*12.)+bell((dt-.21)*14.)+.47*bell((dt-.36)*4.)+.17*bell((dt-.56)*1.6);
}

fn sway(c:vec3f,p:vec2f,pivot:vec2f,source:vec2f,tile:vec2f,size:vec2f,a:f32,k:f32) -> vec3f {
    let q=p-source;
    if any(q<vec2f(0.)) || any(q>=size) { return c; }
    let phase=pivot.y*.013+pivot.x*.004;
    let gust=.51+.29*sin(a*2.-phase*.2)+.18*cos(a*3.);
    let turn=k*(gust*sin(5.*a-phase)+.25*sin(8.*a+phase)+.12*sin(13.*a+2.*phase));
    let point=spin(p-pivot,-turn)+pivot-source;
    let leaf=textureSampleLevel(layer,smp,(tile+clamp(point,vec2f(1.),size-1.))/1024.,0);
    return mix(c,leaf.rgb*(1.+turn*.82),leaf.a);
}

fn paint(uv:vec2f, seconds:f32) -> vec3f {
    let wide = textureDimensions(plate).x == 3840u;
    let span = select(vec2f(3024,1968)*1.09754, vec2f(3840,1616),wide);
    let p = uv*span+select(vec2f(260.5,-271.95),vec2f(0.),wide);
    let t = fract(seconds/24.);
    let a = tau*t;
    let m = textureSampleLevel(field,smp,uv,0);
    var drift = vec2f(0.);
    if all(abs(p-vec2f(2100,630))<vec2f(290,116)) {
        let b = a*7.+.29*sin(3.*a)-.13*sin(2.*a);
        let inhale = pow(.5-.5*cos(b+.24*sin(b)),1.44);
        drift += vec2f((2160.-p.x)*.011,3.94)*m.b*inhale;
        let ear = p-vec2f(1999,552);
        let flick = 1.13*bell((t*24.-5.27)*9.)-.36*bell((t*24.-5.42)*8.)+.77*bell((t*24.-17.9)*7.)+.6*bell((t*24.-18.21)*9.);
        drift += vec2f(-5.3,1.6)*flick*(1.-smoothstep(2.,49.,length(ear*vec2f(1.09,.86))));
        drift += vec2f(2.9,-1.7)*bell((t*24.-12.68)*6.)*(1.-smoothstep(6.,43.,length(p-vec2f(1849,609))));
    }
    let fire = sin(17.*a+sin(7.*a))*.45+sin(39.*a)*.24+sin(61.*a+.6*sin(27.*a))*.13+sin(6.*a)*.47;
    if all(abs(p-vec2f(1535,376))<vec2f(25,18)) {
        let f = p-vec2f(1535,376);
        drift += vec2f(2.6*sin(21.*a+.7*sin(15.*a)),3.6*fire)*(1.-smoothstep(2.,16.,length(f)));
    }
    var c = textureSampleLevel(plate,smp,uv+drift/span,0).rgb;
    if all(abs(p-vec2f(1470,760))<vec2f(126,149)) {
        let edge=smoothstep(1371.,1410.,p.x-.33*(p.y-701.))*(1.-smoothstep(865.,890.,p.y));
        let beat=sin(30.*a-.45);
        let lean=.044*sin(6.*a)+.014*sin(15.*a+.4);
        var q=spin(p-vec2f(1443,865),lean*edge)+vec2f(1443,865);
        q.y+=edge*(1.-smoothstep(690.,764.,p.y))*(1.9*beat+1.6*sin(15.*a));
        let lift=edge*smoothstep(1435.,1482.,q.x)*(.071*sin(6.*a-.57)+.021*beat);
        q=spin(q-vec2f(1452,704),lift)+vec2f(1452,704);
        let musician=textureSampleLevel(layer,smp,(q-vec2f(816,90))/1024.,0);
        c=mix(c,musician.rgb,musician.a);
    }
    if p.x<1004. && p.y<870. && p.x>720. {
        c=sway(c,p,vec2f(981,186),vec2f(804,110),vec2f(520,0),vec2f(200,135),a,.045);
        c=sway(c,p,vec2f(844,393),vec2f(720,340),vec2f(730,0),vec2f(145,160),a,.063);
        c=sway(c,p,vec2f(861,751),vec2f(754,718),vec2f(880,0),vec2f(124,150),a,.058);
        c=sway(c,p,vec2f(905,475),vec2f(810,446),vec2f(520,175),vec2f(150,170),a,.038);
        c=sway(c,p,vec2f(946,615),vec2f(838,573),vec2f(680,175),vec2f(155,160),a,.047);
    }
    if p.x>1450. && p.x<1890. && p.y>533. && p.y<1076. {
        c=sway(c,p,vec2f(1506,550),vec2f(1450,533),vec2f(850,175),vec2f(106,130),a,.072);
        c=sway(c,p,vec2f(1800,1001),vec2f(1780,970),vec2f(520,350),vec2f(110,105),a,.092);
        c=sway(c,p,vec2f(1755,930),vec2f(1735,887),vec2f(650,350),vec2f(113,108),a,.064);
    }
    if all(abs(p-vec2f(2377,1009))<vec2f(160,118)) {
        c=sway(c,p,vec2f(2325,1092),vec2f(2218,970),vec2f(0,525),vec2f(125,148),a,.041);
        c=sway(c,p,vec2f(2445,994),vec2f(2425,893),vec2f(135,525),vec2f(110,104),a,.064);
        c=sway(c,p,vec2f(2433,1085),vec2f(2420,1030),vec2f(255,525),vec2f(101,96),a,.072);
    }
    c *= 1.+m.a*fire*vec3f(.104,.122,.138);
    let flashL = flash(24.*t,3.06)+flash(24.*t,18.64);
    let flashR = flash(24.*t,3.43)*.64+flash(24.*t,11.38);
    if m.r>0. {
        let rainfall = vec2f(p.x+p.y*.19,p.y)/512.;
        let far = textureSampleLevel(detail,smp,fract(rainfall-vec2f(.0,12.*t)),0).r;
        let near = textureSampleLevel(detail,smp,fract(rainfall*vec2f(.83,.9)-vec2f(0.,19.*t)),0).g;
        let r = (p-vec2f(3190,442))/vec2f(374,196);
        let bolt = mix(flashL,flashR,smoothstep(3232.,3254.,p.x));
        let light = (.076*flashL+.064*flashR)*exp(-dot(r,r));
        let fork = max(0.,m.g-.049)*smoothstep(3040.,3090.,p.x)*(1.-smoothstep(3340.,3370.,p.x));
        c += m.r*(vec3f(.095,.12,.17)*(far+near)+light*vec3f(1.,.79,1.03)+fork*bolt*vec3f(.84,.72,.69)*step(p.y,545.));
        if p.y>545. && p.x>2600. {
            let mist = textureSampleLevel(detail,smp,fract(p/vec2f(660.,257.)+vec2f(t,.035*sin(3.*a))),0).b;
            c += m.g*(mist-.39)*vec3f(.057,.092,.146);
        }
        if m.r<.55 && p.x<2400. {
            let pane = floor(vec2f(p.x/74.,p.y/260.));
            let seed = fract(sin(dot(pane,vec2f(19.53,43.73)))*764.21);
            let life = fract(t*(2.+floor(seed*3.))+seed*17.);
            let height = 28.+174.*smoothstep(.15,.92,life)+4.*sin(25.*life);
            let bead = vec2f(p.x-74.*pane.x-8.-56.*seed-.82*sin(p.y*.135),p.y-260.*pane.y-height);
            let water = length(bead*vec2f(.5,.31));
            let trail = bell(bead.x)*smoothstep(-52.,0.,bead.y)*(1.-step(0.,bead.y));
            c += m.r*smoothstep(.03,.16,life)*(1.-smoothstep(.86,1.,life))*(.086*trail-.19*bell(water)+.55*bell(length(bead-vec2f(-.41,1.69))));
        }
    }
    if all(abs(p-vec2f(3190,1090))<vec2f(590,100)) {
        let wet = textureSampleLevel(layer,smp,(vec2f(400,900)+(p-vec2f(2600,990))*.5)/1024.,0).a;
        if wet>.004 {
            let top = 1004.+.127*(p.x-2650.);
            let depth = p.y-top;
            let w = vec2f(p.x,depth*4.6)/23.;
            let g = ripple(w,t,37.)+ripple(w*1.31+vec2f(.43,.71),t,29.)+.7*ripple(w*.83+vec2f(.19,.27),t,41.);
            let mirror = vec2f(p.x+g.x*7.,top-4.-depth*2.4+g.y*9.);
            let reflected = textureSampleLevel(plate,smp,(mirror-select(vec2f(260.5,-271.95),vec2f(0.),wide))/span,0).rgb;
            let image = vec2f(p.x+g.x*6.,503.-depth*3.4+g.y*8.);
            let fork = max(0.,textureSampleLevel(field,smp,(image-select(vec2f(260.5,-271.95),vec2f(0.),wide))/span,0).g-.049);
            let streak = 1.6*fork*mix(flashL,flashR,smoothstep(3232.,3254.,image.x))*smoothstep(1.,5.,depth)*smoothstep(3040.,3090.,p.x)*(1.-smoothstep(3340.,3370.,p.x));
            let fres = .42+.4*smoothstep(0.,26.,depth);
            let sheen = max(0.,-g.y)*.2+max(0.,g.x)*.08;
            let lit = (.07*flashL+.09*flashR)*bell((p.x-3190.)/420.);
            let pool = reflected*vec3f(.86,.9,1.)*fres+vec3f(.33,.36,.52)*sheen+vec3f(.95,.82,1.)*(.55*streak+lit);
            c = mix(c*(1.-.2*wet),pool+c*.28,wet*.72);
        }
    }
    if all(abs(p-vec2f(1478,1105))<vec2f(90,122)) {
        let h = 1222.-p.y;
        let v = vec2f(p.x/193.,p.y/254.);
        let turbulence = textureSampleLevel(layer,smp,fract(v+vec2f(0.,t*4.))*.4995,0).ba-.5;
        let curl = textureSampleLevel(layer,smp,fract(v*1.87+vec2f(0.,t*6.))*.4995,0).ba-.5;
        let x = p.x-1478.+sin(h*.047-a*7.)*(2.+.057*h)+h*.061+sin(a*4.-h*.022)*(.09*h)+turbulence.x*(23.+.21*h)+curl.y*9.;
        let vapor = bell((x+12.+turbulence.y*38.)/(5.+.064*h))+.78*bell((x-14.+curl.x*16.)/(4.+.033*h))+.42*bell(x/33.);
        let fade = smoothstep(0.,15.,h)*(1.-smoothstep(77.,221.,h))*(1.-smoothstep(60.,89.,abs(p.x-1478.)));
        c += vec3f(.096,.081,.082)*vapor*fade*(.88+turbulence.y+curl.x);
    }
    if all(abs(p-vec2f(1895,1136))<vec2f(266,47)) {
        let q = p-vec2f(1895,1136);
        let disc = q*vec2f(1.,5.25);
        let r = length(disc);
        let turn = spin(disc,-13.*a);
        let ink = textureSampleLevel(layer,smp,turn/340.+.25,0).r-.5;
        let grooves = textureSampleLevel(layer,smp,turn/1044.+.25,0).g-.47;
        let pin = smoothstep(0.,1.4,max(abs(q.x)-6.,q.y-1.6));
        let pickup = 1.-smoothstep(114.,117.,q.x);
        c += vec3f(.325,.265,.182)*ink*pin*(1.-smoothstep(78.,84.,r));
        c *= 1.+pickup*grooves*1.02*smoothstep(86.,97.,r)*(1.-smoothstep(212.,237.,r));
    }
    if all(abs(p-vec2f(1963,879))<vec2f(53,19)) {
        let right = p.x>1963.;
        let q=p-vec2f(select(1930.,1997.,right),879.);
        if length(q)<18.85 { c = reel(q,a*select(8.,11.,right)+select(.12,.83,right),c,vec2f(select(0.,60.,right),700.)); }
    }
    if all(abs(p-vec2f(2257,868))<vec2f(110,24)) {
        let side = step(2257.,p.x);
        let q=p-vec2f(2200.+115.*side,888.);
        let rhythm = a*30.-side*.51;
        let beat = pow(.5+.5*cos(rhythm+.48*sin(rhythm)),1.8);
        let swing = -.22+.29*beat+.21*sin(a*9.+side*.78)+.13*sin(a*17.+.5)+.07*sin(57.*a+side);
        let needle = spin(q,-swing);
        let end = smoothstep(-39.,-37.,needle.y)*(1.-smoothstep(-5.,-2.,needle.y));
        c *= 1.-.18*end*bell((needle.x-1.48)*.84);
        c = mix(c,vec3f(.115,.071,.073),end*(1.-smoothstep(.24,1.26,abs(needle.x))));
    }
    return saturate(c);
}
