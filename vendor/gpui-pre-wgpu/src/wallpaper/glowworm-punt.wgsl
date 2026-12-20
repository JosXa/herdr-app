fn colony(p: vec2f, t:f32) -> f32 {
    let c = p.x*.017 + sin(p.y*.022 + p.x*.008)*1.8;
    return .17*sin(3.*t+c)+.11*sin(5.*t-p.x*.035+p.y*.014);
}

fn drip(p:vec2f, origin:vec2f, level:f32, age:f32) -> vec3f {
    let q = p-vec2f(origin.x,level);
    if age < .87 {
        if abs(q.x)>6. {return vec3f(0.);}
        let progress = saturate((age-.19)/.68);
        let travel = (level-origin.y)*(1.-progress*progress);
        let d = vec2f(q.x,abs(q.y)-travel);
        let bead = (1.-smoothstep(.15,1.,length(d/vec2f(2.15,3.8+progress*15.))))*smoothstep(0.,.19,age);
        return vec3f(0.,0.,bead*select(.26,.64,q.y<0.));
    }
    let life = age-.87;
    if life>3.9 || abs(q.y)>53. || abs(q.x)>215. {return vec3f(0.);}
    let delta = q*vec2f(1.,5.3);
    let radius = length(delta);
    let front = radius-54.*life;
    let pulse = smoothstep(-59.,-9.,front)*(1.-smoothstep(0.,10.,front))*(1.-smoothstep(.0,3.9,life));
    let slope = pulse*sin(.323*front-.0019*front*front);
    let splash = (1.-smoothstep(0.,.36,life))*(1.-smoothstep(0.,5.,length(q+vec2f(0.,11.*sin(life*8.)))));
    return vec3f(delta/max(radius,1.)*slope*vec2f(7.,4.),.14*max(slope,0.)+.53*splash);
}

fn frond(p:vec2f,t:f32,base:vec3f) -> vec3f {
    let high = p.y<150.;
    let foot = select(vec2f(187.,272.),vec2f(140.,35.),high);
    let arm = p-foot;
    let flex = smoothstep(0.,select(216.,92.,high),length(arm));
    let branch = select(smoothstep(227.,294.,p.y+.15*(p.x-340.)),2.,high);
    let wind = 3.*t-.008*p.x+branch*1.41;
    let bend = (.016*sin(wind)+.007*sin(5.*t+branch)+.0035*sin(9.*t-.03*p.x))*flex;
    let shift = vec2f(-arm.y,arm.x)*bend+vec2f(.9,.6)*flex*sin(wind+1.6);
    let size = vec2f(3840.,3408.);
    let ground = textureSampleLevel(detail,smp,p/size,0.).rgb;
    let before = textureSampleLevel(detail,smp,(p-shift)/size,0.).rgb;
    let leaf = textureSampleLevel(detail,smp,(p-shift+vec2f(3300.,0.))/size,0.).rgb-before;
    let shade = 1.+.105*flex*sin(wind+.8);
    let border = min(p,vec2f(480.)-p);
    return mix(base,ground+leaf*shade,smoothstep(6.,21.,min(border.x,border.y)));
}

fn lens(p:vec2f,d:vec2f,height:f32,t:f32,roll:f32,wood:vec3f) -> vec3f {
    let eye = normalize(vec3f(.79*d,height+.25));
    let shift = vec2f(roll*10.+.036*sin(t*4.),.049*cos(t*4.)+.032*sin(t*7.));
    let view = normalize(vec3f(shift,-1.));
    let ray = reflect(view,eye);
    let bent = refract(view,eye,.751);
    let grain = textureSampleLevel(detail,smp,(p-vec2f(0.,1216.)+bent.xy*height*7.)/vec2f(3840.,3408.),0.).rgb;
    let uv = .5+vec2f(.47,.46)*ray.xy;
    let sky = textureSampleLevel(field,smp,(vec2f(2800.,1270.)+uv*vec2f(720.,220.))/vec2f(3840.,2160.),0.).rgb;
    let sparkle = pow(saturate(dot(ray,normalize(vec3f(-.58,-.59,.55)))),13.);
    let glimmer = sky*(.87+.28*sin(3.*t+uv.x*17.));
    let caustic = smoothstep(.08,.69,d.y)*height;
    return mix(wood,grain,.27*height)*(.84+.19*caustic)+glimmer*(.36+.56*height)+vec3f(.46,.395,.31)*sparkle;
}

fn rivulet(p:vec2f,s:f32,roll:f32,wood:vec3f) -> vec3f {
    let age = fract((s+2.6)/12.);
    let slip = smoothstep(.18,.36,age)*.36+smoothstep(.42,.81,age)*.64;
    let y = 1428.+276.*slip;
    let x = 2594.-.638*(y-1428.)+4.*sin(7.*slip)+8.*slip*slip;
    let size = smoothstep(.0,.17,age)*(1.-smoothstep(.82,.99,age));
    let q = p-vec2f(x,y);
    let u = vec2f(dot(q,vec2f(.845,.535)),dot(q,vec2f(-.535,.845)));
    let d = u/(vec2f(4.6,6.8)*(.44+.78*size));
    let r = length(d);
    let track = p.x-2594.+.638*(p.y-1428.)-4.*sin(.02536*(p.y-1428.))-8.*pow(max(0.,(p.y-1428.)/276.),2.);
    let path = (1.-smoothstep(0.,4.,abs(track)))*smoothstep(1427.,1445.,p.y)*(1.-smoothstep(0.,100.,y-p.y))*step(p.y,y);
    let gloss = wood+path*size*vec3f(.09,.053,.033);
    if r>1.16 {return gloss;}
    let light = lens(p,d,sqrt(max(0.,1.-r*r)),s*.261799388,roll,wood*.72);
    return mix(gloss,light,size*(1.-smoothstep(.72,1.16,r)));
}

fn cavefish(p:vec2f,s:f32,id:f32,water:vec3f) -> vec3f {
    let age = s-11.01-id*.115;
    let dive = smoothstep(0.,1.32,age);
    let burst = smoothstep(-.04,.25,age)*(1.-smoothstep(.32,1.58,age));
    let flight = age*(58.+id*6.)+dive*(132.+id*26.);
    let lane = (id-1.)*47.;
    let depth = smoothstep(-6.3+id*.53,-2.5,age)*(1.-smoothstep(.64,3.8-id*.25,age));
    let center = vec2f(2980.+abs(lane)*2.1-flight,1578.+lane+.16*flight+dive*(68.+lane)+12.*sin(1.38*age+id));
    let size = 1.-abs(id-1.)*.245;
    let q = (p-center)/size;
    if abs(q.x)>128. || abs(q.y)>128. || depth<=0. {return water;}
    let beat = 7.1*age+id*2.7+10.*dive+.46*sin(age*2.1);
    let yaw = -.16+cos(1.38*age+id)*.21-burst*(.31+id*.19)+.043*sin(beat);
    let axis = vec2f(cos(yaw),sin(yaw));
    let x = dot(q,axis);
    if x < -73. || x > 105. {return water;}
    let u = (x+72.)/144.;
    let sway = (2.+u*u*(9.+burst*7.))*sin(beat-u*5.7);
    let y = dot(q,vec2f(-axis.y,axis.x))-sway;
    if abs(y)>30. {return water;}
    let bank = .55+.38*sin(1.65*age+id)+burst*1.35+.32*sin(beat-4.*u);
    let sn = sin(bank);
    let cs = cos(bank);
    let belly = sqrt(max(0.,4.*u*(1.-u)))*(1.36-u);
    let girth = max(belly,.18*smoothstep(.64,.92,u));
    let ry = 16.8*girth+.01;
    let rz = 10.1*girth+.01;
    let width = length(vec2f(ry*cs,rz*sn));
    let fuzz = 1.75+1.9*(1.-depth);
    let body = (1.-smoothstep(width-fuzz,width+fuzz,abs(y)))*(1.-smoothstep(68.,73.,x));
    let base = y*cs*sn*(ry*ry-rz*rz)/(width*width);
    let z = base+ry*rz*sqrt(max(0.,width*width-y*y))/(width*width);
    let meridian = vec2f(cs*y+sn*z,-sn*y+cs*z);
    let grad = meridian/vec2f(ry*ry,rz*rz);
    let normal = normalize(vec3f((u-.34)*.049,cs*grad.x-sn*grad.y,sn*grad.x+cs*grad.y));
    let caustic = sin(p.x*.054+s*2.+1.8*sin(p.y*.09-s*1.3));
    let rim = pow(saturate(1.-normal.z),3.);
    let light = saturate(dot(normal,vec3f(-.19,-.84,.5)));
    let brush = textureSampleLevel(field,smp,(vec2f(3010.+id*44.,1680.)+vec2f(x,meridian.x)*1.41)/vec2f(3840.,2160.),0.).r;
    let scale = .27+.59*brush+.14*cos(x*1.42+1.6*sin(meridian.x*1.65))*cos(meridian.x*1.65);
    let stripe = exp(-.32*meridian.x*meridian.x)*smoothstep(.13,.25,u);
    let gill = exp(-.48*pow(abs(x+41.+meridian.x*meridian.x*.043),2.))*(1.-smoothstep(8.,13.,abs(meridian.x)));
    let jaw = exp(-1.3*pow(abs(meridian.x-2.-.16*(x+72.)),2.))*(1.-smoothstep(-69.,-58.,x));
    let flash = pow(saturate(dot(normal,vec3f(-.04,-.59,.806))),17.)*(.54+.46*caustic);
    let dappling = .76+.24*sin(.18*p.x+.32*p.y+sin(.15*p.y+s*2.7)*1.6-s*1.6);
    let reflected = textureSampleLevel(layer,smp,vec2f(p.x,105.+.48*(p.y-1400.))/vec2f(3840.,944.),0.).rgb;
    let ambient = saturate(reflected.g*3.4+.22);
    let skin = (.014+.163*light+.042*rim+.068*stripe+.035*scale+.33*flash)*(.74+.26*caustic)*dappling*(1.-.36*gill-.51*jaw)*(.71+.55*ambient)*(.73+.52*brush);
    let hue = reflected/max(.025,reflected.g);
    let tint = mix(vec3f(.085,.88,.84),clamp(hue,vec3f(.05,.4,.47),vec3f(.41,1.,1.1)),.6)+vec3f(.19,.035,.038)*smoothstep(.19,1.,meridian.x/ry);
    let tail = (x-61.)/41.;
    let spread = abs(y)/(.19+.81*abs(cs));
    let web = smoothstep(-.04,.15,tail)*(1.-smoothstep(.95,1.04,tail))*(1.-smoothstep(2.+20.*tail,4.+20.*tail,spread))*smoothstep(43.*(tail-.69)-1.,43.*(tail-.69)+1.,spread);
    let rays = .51+.23*sin(49.*atan2(spread,x-52.))+.26*brush;
    let back = -y*sign(cs)/(.19+.81*abs(cs));
    let spine = x-.82*back;
    let dorsal = smoothstep(-16.,-12.,spine)*(1.-smoothstep(24.,28.,spine))*smoothstep(7.,11.,back)*(1.-smoothstep(12.-.38*spine,15.-.38*spine,back-7.))*abs(cs);
    let tip = (x+38.)/31.;
    let span = y-5.*cs+6.*sn-tip*(11.+6.*sin(beat*.5));
    let paddle = smoothstep(0.,.24,tip)*(1.-smoothstep(.78,1.06,tip+.005*span*span))*(1.-smoothstep(4.*tip,7.*tip+1.,abs(span)))*smoothstep(-.5,.3,cs);
    let fins = web*rays*.113+dorsal*(1.-body)*(.063+.022*sin(spine*2.1))+paddle*(.085+.036*sin(span*2.7));
    let scattering = depth*(.55+.45*size)*(1.-.94*smoothstep(.047,.45,water.g));
    return water+scattering*tint*(body*skin+fins*(.48+.38*ambient));
}

fn echoLight(p:vec2f,s:f32) -> vec2f {
    let atlas = clamp(p*.25,vec2f(.5),vec2f(959.5,303.5));
    let spill = textureSampleLevel(field,smp,(atlas+vec2f(0.,1816.))/vec2f(3840.,2160.),0.);
    let age = s-14.65-5.8*spill.r;
    let pulse = smoothstep(-.86,.13,age)*(1.-smoothstep(.15,2.38,age));
    return pulse*vec2f(saturate(9.*spill.a),dot(spill.gba,vec3f(.13,.089,.055)));
}

fn paint(uv:vec2f,seconds:f32) -> vec3f {
    let size = vec2f(textureDimensions(plate));
    let wide = size.x>3500.;
    let scale = select(2160./1968.,1.,wide);
    let p = (uv-.5)*size*scale+vec2f(1920.,1080.);
    let s = fract(seconds/24.)*24.;
    let t = s*.261799388;
    let rising = s>13.78 && s<22.84;
    let phosphor = vec3f(.14,.92,.97);
    var rain = vec3f(0.);
    if p.y>678. {
        if abs(p.x-2192.)<216. {
            rain = drip(p,vec2f(2192.,763.),1376.,fract((s+1.6)/12.)*12.);
        }
        if abs(p.x-2958.)<216. {
            rain = drip(p,vec2f(2958.,721.),1577.,fract((s+5.9)/8.)*8.);
        }
        if abs(p.x-1474.)<216. {
            rain = drip(p,vec2f(1474.,1026.),1421.,fract((s+3.1)/12.)*12.);
        }
        if abs(p.x-973.)<216. {
            let runoff = fract((s+9.2)/6.)*6.;
            if p.y<1170. && runoff<.645 {
                rain = drip(p,vec2f(973.,877.),1161.,runoff*1.35);
            } else if p.y<1170. && runoff<.92 {
                let hit = (runoff-.645)/.275;
                let spray = vec2f(abs(p.x-973.)-hit*12.,p.y-1161.+11.*sin(hit*3.141593));
                rain.z = .55*(1.-hit)*(1.-smoothstep(.2,2.9,length(spray)));
            } else if p.y>1198. && p.y<1345. {
                let dy = p.y-1209.;
                let edge = 970.-56.*(1.-exp(-.022*max(0.,dy)));
                let wet = (p.x-edge)/7.;
                let flow = (dy-140.*(runoff-1.1))/22.;
                rain.z = .42*exp(-wet*wet-flow*flow)*smoothstep(1198.,1212.,p.y)*(1.-smoothstep(1320.,1345.,p.y));
            } else if p.y>=1345. {
                rain = drip(p,vec2f(920.,1345.),1377.,max(0.,runoff-1.44));
            }
        }
    }
    var color = vec3f(0.);
    if p.y<1216. {
        let f = textureSampleLevel(field,smp,p/vec2f(3840.,2160.),0.);
        color = textureSampleLevel(plate,smp,uv,0.).rgb;
        if f.b>0. {
            let coord = (p+vec2f(0.,976.))/vec2f(3840.,3408.);
            let strand = textureSampleLevel(detail,smp,coord,0.);
            let drift = (1.35*sin(t*4.+p.x*.017)+.55*sin(t*7.-p.x*.041))*strand.a;
            let moved = textureSampleLevel(detail,smp,coord-vec2f(drift/3840.,0.),0.).rgb;
            let rock = textureSampleLevel(detail,smp,coord+vec2f(0.,1216./3408.),0.);
            color = color*(1.-rock.a)+rock.rgb+moved;
        }
        if p.x>500. && p.x<980. && p.y>700. && p.y<1180. {
            color = frond(p-vec2f(500.,700.),t,color);
        }
        let phase = (f.rg-vec2f(128./255.))*2.;
        let a = 4.*t+.85*sin(3.*t+p.x*.018);
        let local = dot(phase,vec2f(cos(a),sin(a)));
        let blue = smoothstep(.005,.095,min(color.g,color.b)-color.r*.76);
        color *= 1.+blue*(colony(p,t)+.41*local+.1*sin(8.*t+p.x*.036+p.y*.013))*(1.-smoothstep(1150.,1216.,p.y));
        if rising {
            let glow = echoLight(p,s);
            let gain = blue*glow.x*(.94+.28*local);
            color += (1.-smoothstep(1140.,1216.,p.y))*(1.-saturate(color))*(gain*color+phosphor*glow.y*(.46+.76*blue));
        }
        if p.x>735. && p.x<1030. && p.y>730. && (p.x>924. || p.y<890.) {
            let sheen = sin(t*17.-p.y*.12+sin(p.x*.8)*4.);
            color *= 1.+f.a*.25*sheen*smoothstep(710.,770.,p.y)*(1.-smoothstep(1100.,1180.,p.y))*smoothstep(.035,.2,color.r-color.b);
        }
    } else {
        let waterSize = vec2f(3840.,944.);
        let lake = p-vec2f(0.,1216.);
        let shore = textureSampleLevel(layer,smp,lake/waterSize,0.).a;
        let z = max(0.,lake.y);
        let depth = smoothstep(0.,480.,z);
        let v = z/(1.+z*.00175);
        let wave = sin(v*.25+sin(p.x*.021+t*2.)*1.6-9.*t+p.x*.007);
        let cross = sin(v*.48+12.*t-p.x*.029+1.7*wave);
        let long = sin(5.*t-v*.111+p.x*.012+sin(p.x*.006));
        let offset = vec2f(2.35*long+1.1*wave+.68*cross,1.8*wave+1.7*long+.4*cross);
        let samplePoint = lake+shore*(offset*(.32+depth)+rain.xy);
        color = textureSampleLevel(layer,smp,samplePoint/waterSize,0.).rgb;
        let source = vec2f(samplePoint.x,max(210.,1150.-samplePoint.y*1.56));
        let cool = smoothstep(.004,.085,color.g-color.r);
        color *= 1.+shore*(cool*colony(source,t)+(.09*wave+.08*cross+.055*long)*(.52+cool));
        if rising && shore>0. {
            let glow = echoLight(source,s);
            color += shore*cool*(1.-saturate(color))*(.89*color*glow.x+.49*phosphor*glow.y);
        }
        if s>4.5 && s<15.2 && p.x>2330. && p.x<3620. && p.y>1310. && p.y<1940. {
            let under = p-.53*offset-.76*rain.xy;
            for (var i=0; i<3; i++) {
                color = cavefish(under,s,f32(i),color);
            }
        }
        rain.z *= shore;
    }
    if p.x>980. && p.x<2120. && p.y>975. && p.y<1440. {
        let d = (p-vec2f(1500.,1257.))/vec2f(505.,163.);
        let veil = 1.-smoothstep(.05,1.,dot(d,d));
        let motion = vec2f(94.*cos(t),23.*sin(t*2.));
        let fog = textureSampleLevel(field,smp,(p*.52+motion+vec2f(0.,990.))/vec2f(3840.,2160.),0.);
        color += vec3f(.038,.05,.046)*veil*(fog.r+fog.g-1.);
    }
    color += rain.z*select(vec3f(.27,.86,.89),vec3f(1.,.76,.39),p.x<1200.);
    if p.y>1280. {
        let roll = .0047*sin(t*3.+.4)+.0023*sin(t*5.-.7);
        let heave = 5.6*sin(t*4.-.3)+2.4*sin(t*7.+.9);
        let sway = 11.*sin(t*2.+.8)+4.*sin(3.*t);
        let q = p-vec2f(1920.,1760.);
        let plank = p-vec2f(sway,heave)-vec2f(-q.y,q.x)*sin(roll)+q*(cos(roll)-1.);
        let hull = textureSampleLevel(detail,smp,(plank-vec2f(0.,1216.))/vec2f(3840.,3408.),0.);
        let glint = .14*sin(.026*plank.x+roll*390.+.026*plank.y)+.11*sin(t*5.+.118*plank.x-.07*plank.y);
        let wet = smoothstep(.07,.53,max(hull.r,hull.g));
        var wood = hull.rgb*(1.+wet*glint);
        if plank.x>2240. && plank.x<2630. && plank.y>1410. && plank.y<1960. {
            let bead = textureSampleLevel(field,smp,plank/vec2f(3840.,2160.),0.);
            if bead.b>0. && plank.x<2599. && plank.y>1431. {
                wood = mix(wood,lens(plank,(bead.rg*255.-128.)/112.,bead.a,t,roll,wood),bead.b);
            }
            if plank.x>2380. && plank.y<1730. {
                wood = rivulet(plank,s,roll,wood);
            }
        }
        if rising && hull.a>0. {
            let sky = vec2f(plank.x,clamp(1090.-(plank.y-1430.)*1.17,300.,1090.));
            let gloss = echoLight(sky,s);
            wood += phosphor*(1.-wood)*smoothstep(.035,.55,wood.b)*(.17*gloss.x+.53*gloss.y);
        }
        color = mix(color,wood,hull.a);
    }
    return saturate(color);
}
