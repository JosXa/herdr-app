const clay = false;

fn section(x: f32, row: f32) -> vec2f {
    let data = textureSampleLevel(detail,smp,vec2f(x,row+.5)/vec2f(3840.,1016.),0.);
    return (data.rb*256.+data.ga)*(255./32.);
}

fn material(p: vec2f, part: f32) -> vec4f {
    return textureSampleLevel(field,smp,(p+vec2f(0.,1000.*part-580.))/vec2f(3840.,4000.),0.);
}

fn sculpture(p: vec2f) -> vec4f {
    return textureSampleLevel(detail,smp,(p-vec2f(0.,564.))/vec2f(3840.,1016.),0.);
}

fn cloud(p: vec2f) -> vec4f {
    return textureSampleLevel(layer,smp,fract(p),0.);
}

fn loft(y: f32, limits: vec2f, beam: f32, center: vec2f, turn: vec2f) -> vec4f {
    let r = max(.5,(limits.y-limits.x)*.5);
    let mid = (limits.x+limits.y)*.5;
    let extent = vec2f(r,beam)*turn;
    let radius = length(extent);
    let dy = y-center.x-dot(vec2f(mid-center.x,center.y),turn);
    let k = clamp(dy/radius,-1.,1.);
    let u = (extent*k+vec2f(-extent.y,extent.x)*sqrt(max(0.,1.-k*k)))/radius;
    let local = u*vec2f(r,beam)+vec2f(mid,center.y);
    let depth = dot(local-vec2f(center.x,0.),vec2f(-turn.y,turn.x));
    return vec4f(local.x,depth,u.y,radius-abs(dy));
}

fn glaze(p: vec2f,z: f32,n: f32,tint: vec3f) -> vec3f {
    let l = .48+.38*n+.18*clamp(z/280.,-1.,1.);
    let grid = abs(fract(vec2f(p.x/42.,p.y/23.)+.5)-.5);
    let edge = smoothstep(.005,.055,min(grid.x,grid.y));
    return tint*l*(.7+.3*edge);
}

fn feather(p: vec2f,wind: f32,t: f32) -> f32 {
    let v = (p+vec2f(wind,8.*sin(t*6.283185+p.x*.008)))/vec2f(720.,290.);
    let q = cloud(v*.78+vec2f(0.,t)).r;
    let w = textureSampleLevel(layer,smp,v+vec2f(.015,.085)*(q-.5),0.).a;
    let e = min(v,1.-v);
    return w*smoothstep(.0,.24,min(e.x,e.y));
}

fn fleece(p:vec2f,index:f32)->vec4f {
    let cell = vec2f(fract(index/8.)*8.,floor(index/8.));
    let coord = (p+vec2f(36.,44.))*1.5+cell*vec2f(108.,81.);
    return textureSampleLevel(field,smp,(coord+vec2f(0.,2000.))/vec2f(3840.,4000.),0.);
}

fn grazing(grass:vec3f,d:vec2f,phase:f32,a:f32,light:f32)->vec3f {
    if abs(d.x)>34. || d.y < -41. || d.y>8. {return grass;}
    let raise = smoothstep(.29,.98,cos(phase+.24*sin(phase)));
    let chew = .5+.5*sin(17.*a+phase);
    let pose = 29.*raise+1.9*chew;
    let sheep = mix(fleece(d,floor(pose)),fleece(d,ceil(pose)),fract(pose));
    let atFoot = (d-vec2f(-2.,-.3))/vec2f(20.,2.8);
    let atHead = (d-vec2f(20.,.1))/vec2f(6.,2.);
    let shadow = .66*exp(-dot(atFoot,atFoot))+.4*(1.-raise)*exp(-dot(atHead,atHead));
    return grass*(1.-shadow)*(1.-sheep.a)+sheep.rgb*light;
}

fn breeze(x: f32,a: f32) -> f32 {
    let wave = 3.*a+.005*x;
    return .67*sin(wave)+.31*sin(7.*a+.013*x)+.13*sin(11.*a+.019*x);
}

fn hideY(y:f32,hull:vec2f,girth:f32)->f32 {
    let depth = hull.y-hull.x;
    let u = (y-hull.x)/(depth+girth);
    let ease = smoothstep(.13,1.,u);
    return y-girth*(.46*u+.54*ease);
}

fn landscape(uv: vec2f,seconds: f32) -> vec3f {
    let size = select(vec2f(3319.025,2160.),vec2f(3840.,1616.),textureDimensions(plate).x==3840u);
    let world = (uv-.5)*size+vec2f(1920.,1080.);
    var color = textureSampleLevel(plate,smp,uv,0.).rgb;
    if clay {color = vec3f(.057,.082,.11);}
    if world.y<420. || world.y>1665. || world.x>3645. {return color;}
    let t = fract(seconds/24.);
    let a = 6.283185307*t;
    let pulse = .5+.5*sin(a*2.-.65+.37*sin(a*2.)+.19*sin(a));
    let x = world.x-26.*sin(a+.8);
    let tail = 1.-smoothstep(230.,1450.,x);
    let lift = 23.*sin(a-.9)+9.*(pulse-.5)+(x-2040.)*.014*sin(a-.04)+tail*43.*sin(2.*a+x*.0016);
    let p = vec2f(x,world.y+lift);
    let angle = select(.181*sin(a-.35)+.022*sin(2.*a+.3),.64*sin(a),clay)+tail*.15*sin(2.*a-1.);
    let rot = vec2f(cos(angle),sin(angle));
    let hull = section(x,0.);
    let dims = section(x,1.);
    let ribs = smoothstep(862.,2230.,x)*(1.-smoothstep(2550.,3540.,x));
    let brow = smoothstep(2530.,3230.,x)*(1.-smoothstep(3190.,3567.,x));
    let shoulder = smoothstep(1040.,1760.,x)*(1.-smoothstep(1760.,2270.,x));
    let crown = 148.*ribs+106.*brow+28.*shoulder;
    let girth = crown+94.*ribs+64.*brow+31.*shoulder;
    let beam = dims.x+133.*ribs+101.*brow+39.*shoulder;
    let volume = hull+vec2f(0.,girth);
    let pivot = dims.y+.5*girth;
    let level = p.y+crown;
    let jaw = smoothstep(2390.,2870.,x)*(1.-smoothstep(3210.,3550.,x));
    let swell = jaw*(pulse-.42)*14.*smoothstep(1080.,1265.,p.y);
    let spine = vec2f(pivot,0.);
    var hit = loft(level-swell,volume,beam,spine,rot);
    let bump = (sculpture(vec2f(x,hideY(hit.x,hull,girth))).r-.5)*60.;
    hit = loft(level-swell-bump*rot.y,volume,beam,spine,rot);
    let r = smoothstep(0.,1.,hit.w+.5);
    let lamp = .11*sin(5.*a)+.071*sin(13.*a+1.)+.052*sin(21.*a);
    let blade = section(x,2.);
    let reach = 1.-smoothstep(870.,1896.,x);
    let flap = sin(a*2.-2.4+.0014*(x-1100.))+.38*sin(a+.45);
    let extension = 219.+reach*211.+(beam-dims.x)*.97;
    let arm = vec2f(1070.,extension);
    let finAngle = angle+reach*.22*flap;
    let finTurn = vec2f(cos(finAngle),sin(finAngle));
    let flange = max(1.,blade.y-blade.x)*.34;
    if x>893. && x<1896. && p.y>735. {
        let far = loft(p.y+reach*46.-22.*reach*sin(2.*a-.4),blade,flange,vec2f(1070.,-extension),rot);
        if far.w>0. {
            let back = material(vec2f(x,far.x),1.);
            let shadow = select(mix(vec3f(.104,.183,.239),back.rgb*vec3f(.61,.71,.79),.37),glaze(vec2f(x,far.x),far.y,far.z,vec3f(.52,.64,.71)),clay);
            color = mix(color,shadow,back.a*select(.52,1.,clay)*smoothstep(0.,select(19.,2.,clay),far.w));
        }
    }
    if r>0. && x>0. && x<3567. {
        let q = vec2f(x,hideY(hit.x,hull,girth));
        let width = hull.y-hull.x;
        let inward = sign(.5*(hull.x+hull.y)-q.y);
        let horizon = select(hull.y,hull.x,inward>0.);
        let arc = (hit.z-.075)*width*.094;
        let pad = min(1.6,.19*width);
        let offset = mix(arc,abs(q.y-horizon),smoothstep(.19,.39,hit.z));
        let hidden = 1.-smoothstep(-3.,3.,offset);
        var skin = vec2f(x,horizon+inward*max(pad,offset));
        let eye = q-vec2f(2916.,1057.);
        if abs(eye.x)<48. && abs(eye.y)<55. {
            let u = (eye.x+.6)*.034;
            let top = 6.1*u*u-.87*u;
            let open = smoothstep(.48,.97,cos(a-1.39));
            let close = 1.-open+.91*smoothstep(.975,.999,cos(a-1.24));
            let depth = max(0.,17.5-17.5*u*u)*close;
            let line = top+.82*depth;
            let upper = .82*depth*smoothstep(-30.,1.,eye.y-line);
            let lower = -.18*depth*smoothstep(-39.,-8.,line-eye.y);
            skin.y -= select(lower,upper,eye.y<line+.5);
        }
        let tex = material(skin,0.);
        var albedo = tex.rgb;
        if x>2070. && x<2325. && skin.y>926. && skin.y<1010. {
            let left = x<2200.;
            let foot = select(vec2f(2265.,981.),vec2f(2128.,994.),left);
            var soles = foot.y+girth*(foot.y-hull.x)/(hull.y-hull.x);
            for(var i=0;i<5;i++){
                soles += 1.45*(foot.y-hideY(soles,hull,girth));
            }
            let arcFoot = clamp((2.*soles-volume.x-volume.y)/(volume.y-volume.x),-1.,1.);
            let altitude = pivot+(soles-pivot)*rot.x+beam*sqrt(1.-arcFoot*arcFoot)*rot.y;
            let d = vec2f(x-foot.x,level-altitude);
            albedo = grazing(albedo,d*select(vec2f(.95,.95),vec2f(-1.,1.),left),select(a-1.6,2.*a+.9,left),a,select(.91,1.08,!left));
        }
        if hidden>.0 {
            let underside = material(vec2f(x,horizon+inward*offset),3.);
            albedo = mix(albedo,underside.rgb,hidden);
        }
        let normal = normalize(vec2f((hit.x-pivot)*beam,hit.z*pow((volume.y-volume.x)*.5,2.)));
        let daylight = dot(normal,vec2f(-rot.x,-rot.y));
        let mass = min(1.,girth/160.);
        let shade = smoothstep(0.,.95,-daylight);
        albedo *= 1.+mass*(.108*hit.z-.26*shade+.07*daylight);
        albedo *= 1.+.28*(daylight+normal.x)+lamp*smoothstep(152.,18.,length((q-vec2f(2440.,938.))*vec2f(1.,3.)));
        if clay {albedo = glaze(vec2f(x,hit.x-crown),hit.y+bump,daylight+.014*bump,vec3f(.67,.83,.91));}
        let alpha = mix(tex.a,material(vec2f(x,horizon+inward*max(pad,abs(q.y-horizon))),0.).a,hidden);
        let opacity = mix(alpha,smoothstep(.0,.68,alpha),mass*smoothstep(1130.,1240.,q.y));
        color = mix(color,albedo,r*select(opacity,1.,clay));
    }
    if x>1570. && x<2078. && p.y<1030. {
        let ridge = section(x,3.);
        let peak = loft(level,ridge,44.+.1*girth,vec2f(pivot,20.),rot);
        if peak.w>0. {
            let loc = vec2f(x,peak.x);
            let g = material(loc,1.);
            let crag = select(g.rgb*(1.-angle*.25),glaze(loc,peak.y,peak.z,vec3f(.61,.75,.77)),clay);
            color = mix(color,crag,g.a*smoothstep(0.,1.,peak.w));
        }
    }
    if x>427. && x<3004. && level<hull.x+136. && (x<1570. || x>2077.) {
        let house = smoothstep(2355.,2365.,x)*(1.-smoothstep(2479.,2488.,x));
        let base = 44.+13.*sin(x*.057)+24.*smoothstep(2280.,2370.,x)*(1.-smoothstep(2510.,2590.,x));
        let front = 76.;
        let wall = 32.+44.*saturate((x-2361.)/42.);
        let drum = sqrt(max(0.,1.-pow(clamp(abs(x-2439.)/45.,0.,1.),2.)));
        let roofY = 903.-28.*drum;
        let ridgeY = 875.+25.*pow(saturate((2398.-x)/39.),2.);
        let roofStart = pivot+(ridgeY-pivot)*rot.x+32.*rot.y;
        let roofEnd = pivot+(roofY-pivot)*rot.x+front*rot.y;
        let roof = saturate((level-roofStart)/max(1.,roofEnd-roofStart));
        let barn = mix(32.,front,roof);
        let wallMix = smoothstep(roofEnd-1.,roofEnd+2.,level);
        let cabinDepth = mix(barn,wall,wallMix);
        let tree = 12.*sqrt(max(0.,1.-pow(abs(sin(x*.116)),2.)))*smoothstep(hull.x-90.,hull.x,level);
        let z = mix(base+tree,cabinDepth,house);
        let v = (level-pivot-z*rot.y)/rot.x+pivot;
        let local = vec2f(x,v);
        if v>700. && v<hull.x+25. {
            let crown = smoothstep(2.,112.,hull.x-v)*(1.-smoothstep(2310.,2360.,x)*(1.-smoothstep(2485.,2530.,x)));
            let g = material(local+vec2f(4.8*crown*breeze(x,a),0.),1.);
            var light = lamp*smoothstep(127.,24.,length((local-vec2f(2439.,915.))*vec2f(1.,1.4)));
            if x>2428. && x<2449. && v>900. && v<923. {
                let walk = 2438.+28.*sin(a-2.8);
                let pane = local-vec2f(walk,910.+.54*sin(13.*a));
                let silhouette = min(length(pane)-2.5,length((pane-vec2f(0.,10.))*vec2f(1.,.52))-4.6);
                light -= .52*(1.-smoothstep(-1.,2.8,silhouette))*smoothstep(.35,.8,g.r);
            }
            let tone = mix(vec3f(.46,.69,.65),vec3f(.91,.73,.47),house);
            let wood = select(g.rgb*(1.+light),glaze(local,z,.33+house*(.48-.3*roof-.38*wallMix),tone),clay);
            color = mix(color,wood,g.a);
        }
        if x>2250. && x<2514. && v<865. && v>714. && !clay {
            let h = 863.-v;
            let smoke = local+vec2f(8.*sin(.056*h-3.*a)+10.*breeze(2472.,a-.009*h),5.*sin(.046*h-3.*a))*smoothstep(0.,43.,h);
            let opacity = sculpture(smoke).b;
            let dust = material(smoke,3.).a;
            let curl = cloud(smoke/105.+vec2f(t,4.*t)).r;
            color += vec3f(.93,1.,1.02)*dust*opacity*smoothstep(864.,858.,v)*(.67+.66*curl);
        }
    }
    if x>891. && x<1897. && p.y>800. {
        let shift = -reach*flap*26.;
        let fin = loft(p.y-shift,blade,flange,arm,finTurn);
        if fin.w>0. {
            let loc = vec2f(x,fin.x);
            let g = material(loc,1.);
            let n = (blade.x+blade.y-2.*loc.y)/max(1.,blade.y-blade.x);
            let light = 1.-.17*finTurn.y-.11*(1.-smoothstep(-.08,.04,fin.z));
            let shell = select(g.rgb*light,glaze(loc,fin.y,n-.36*finTurn.y,vec3f(.68,.81,.89)),clay);
            color = mix(color,shell,g.a*smoothstep(0.,1.,fin.w));
        }
    }
    if p.y>805. && p.y<1620. && x>945. && x<2770. && !clay {
        let bank = select(select(1094.,1139.,x>2420.),select(1049.,1007.,x>1160.),x<1520.);
        let lip = select(bank,select(1241.,1182.,x>2660.),x>2540.);
        var source = lip+girth*(lip-hull.x)/(hull.y-hull.x);
        for(var i=0;i<4;i++) {
            source += 1.45*(lip-hideY(source,hull,girth));
        }
        let normalized = clamp((2.*source-volume.x-volume.y)/max(1.,volume.y-volume.x),-1.,1.);
        let z = beam*sqrt(1.-normalized*normalized);
        let fall = source-lip-crown+(source-pivot)*(rot.x-1.)+z*rot.y;
        let drop = p.y-lip-fall;
        let blown = smoothstep(0.,310.,drop);
        let age = .33*sqrt(max(0.,drop/310.));
        let trail = 26.*(sin(a+.8)-sin(a+.8-age));
        let local = vec2f(x+trail+blown*9.*sin(2.*a-drop*.004),p.y-fall*(1.-.76*blown));
        let fx = sculpture(local);
        let water = material(local,2.);
        if water.a+fx.g>0. {
            let whirl = cloud(local/128.+vec2f(t,-2.*t)).r-.5;
            let phase = fract(38.*t+local.x*.004);
            let other = fract(phase+.5);
            let flow = vec2f(1.7*whirl,19.+24.*age/.33)*smoothstep(0.,39.,drop);
            let c0 = material(local-flow*(phase-.5),2.).rgb;
            let c1 = material(local-flow*(other-.5),2.).rgb;
            let stream = mix(c1,c0,smoothstep(.0,.5,min(phase,1.-phase)));
            let spray = cloud(local/365.-vec2f(-t,5.*t));
            let drops = cloud(vec2f(local.x+whirl*6.,local.y)/490.-vec2f(0.,6.*t));
            let froth = water.a*((drops.g-.39)*.089+drops.b*.13)+fx.g*(.14*spray.b+.033*whirl+.87*fx.a);
            color += max(water.a,.83*fx.g)*stream+vec3f(.92,.97,1.)*froth;
        }
    }
    if world.y>1080. && world.y<1620. && !clay {
        let wind = 91.*sin(a-.2);
        var fog = feather(world-vec2f(828.,1240.),wind,t);
        fog += feather(vec2f(3150.-world.x,world.y-1175.),wind*.7,2.*t)*.64;
        fog += feather(world-vec2f(1850.,1300.),wind*.56,t)*.65;
        color = mix(color,vec3f(.38,.47,.54),.24*fog);
    }
    return color;
}

fn joinMist(a:f32,b:f32,k:f32)->f32 {
    let w = max(k-abs(a-b),0.);
    return min(a,b)-.25*w*w/k;
}

fn pod(p:vec3f,r:vec3f)->f32 {
    let q = p/r;
    return (length(q)-1.)*length(q)/max(.0001,length(q/r));
}

fn calf(p:vec3f,stroke:f32)->f32 {
    let nose = pod(p-vec3f(62.,-5.,0.),vec3f(80.,35.,41.));
    let chest = pod(p-vec3f(21.,0.,0.),vec3f(85.,42.,43.));
    var skin = joinMist(nose,chest,12.);
    let peduncle = vec3f(p.x+58.,p.y-.125*(p.x+50.),p.z);
    skin = joinMist(skin,pod(peduncle,vec3f(94.,28.,26.)),12.);
    skin = joinMist(skin,pod(p-vec3f(-122.,-10.,0.),vec3f(44.,11.,10.)),6.);
    let fluke = abs(p.z);
    let blades = vec3f(p.x+155.+.41*fluke,p.y+9.+.006*fluke*fluke,fluke-27.);
    skin = joinMist(skin,pod(blades,vec3f(19.,5.3,36.)),6.);
    let fin = abs(p.z)-33.;
    let wing = vec3f(p.x+13.,p.y-36.+.42*(p.x+13.)-stroke*fin,fin+.49*(p.x-12.));
    skin = joinMist(skin,pod(wing,vec3f(63.,7.,14.)),7.);
    let dorsal = vec3f(p.x+44.-.62*(p.y+37.),p.y+37.,p.z);
    return joinMist(skin,pod(dorsal,vec3f(13.,15.,5.)),8.);
}

fn paint(uv:vec2f,seconds:f32)->vec3f {
    let t = fract(seconds/24.);
    let size = select(vec2f(3319.025,2160.),vec2f(3840.,1616.),textureDimensions(plate).x==3840u);
    let world = (uv-.5)*size+vec2f(1920.,1080.);
    let life = smoothstep(.08,.27,t)*(1.-smoothstep(.76,.94,t));
    if life<=0. || world.y<1010. || world.y>1860. {
        return landscape(uv,seconds);
    }
    let a = 6.2831853*t;
    let center = vec2f(943.+2490.*t,1480.-163.*life+54.*sin(2.*a-.65)+21.*sin(5.*a)+105.*smoothstep(.25,.55,t));
    let zoom = 1.23+.24*sin(a-1.6);
    let d = (world-center)/zoom;
    if d.x < -354. || d.x>195. || abs(d.y)>208. {
        return landscape(uv,seconds);
    }
    let pitch = .21*cos(2.*a-.65)+.13*cos(5.*a)+.15*(smoothstep(.74,.87,t)-smoothstep(.25,.09,t));
    let axis = vec2f(cos(pitch),sin(pitch));
    let along = dot(axis,d);
    let tail = 1.-smoothstep(-166.,17.,along);
    let beat = 5.*a+along*.016;
    let y = dot(vec2f(-axis.y,axis.x),d)-tail*tail*39.*sin(beat);
    let roll = .23+.34*sin(2.*a+.64)+tail*(.50+.21*sin(beat));
    let turn = vec2f(cos(roll),sin(roll));
    let ray = vec3f(0.,turn.y,-turn.x);
    let origin = vec3f(along,y*turn.x,y*turn.y);
    let stroke = .37*sin(4.*a-.8);
    let vapor = cloud(vec2f(along-84.*t,y+65.*t)/145.);
    let mist = smoothstep(.0,.54,life-.76*vapor.r+.18);
    var depth = -99.;
    var closest = 128.;
    var dist = 128.;
    if along>-220. && along<160. && abs(y)<121. {
        for(var i=0;i<36;i++) {
            dist = calf(origin+ray*depth,stroke);
            closest = min(closest,dist);
            if dist<.32 || depth>100. {break;}
            depth += max(.32,.68*dist);
        }
    }
    var offset = vec2f(0.);
    var pigment = vec3f(0.);
    var shade = 0.;
    let silver = vec3f(.47,.77,.88);
    if dist<1.6 {
        let s = origin+ray*depth;
        let e = vec3f(.75,0.,0.);
        let n = normalize(vec3f(calf(s+e,stroke)-calf(s-e,stroke),calf(s+e.yxz,stroke)-calf(s-e.yxz,stroke),calf(s+e.zyx,stroke)-calf(s-e.zyx,stroke)));
        let facing = saturate(dot(n,-ray));
        let fresnel = pow(1.-facing,2.);
        let light = saturate(dot(n,normalize(vec3f(-.32,-.85,.48))));
        let edge = (1.-smoothstep(.25,1.6,dist))*mist*life;
        let screen = vec2f(n.x,n.y*turn.x+n.z*turn.y);
        offset = (axis*screen.x+vec2f(-axis.y,axis.x)*screen.y)*edge*(3.+7.*facing);
        let water = cloud((s.xy+vec2f(.42,-.8)*s.z)/95.+vec2f(t,-t));
        let veins = 1.-smoothstep(.003,.052,abs(water.r-.49));
        let stars = cloud(s.xy/380.+s.z*.001).b;
        let jaw = s.y+4.+.002*(s.x-72.)*(s.x-72.);
        let throat = smoothstep(19.,76.,s.x)*smoothstep(0.,4.,jaw);
        let pleats = throat*pow(.5+.5*cos(jaw*.94-.09*s.x),5.);
        let eye = length(s.xy-vec2f(61.,3.));
        let gaze = 1.-smoothstep(.65,2.2,eye);
        let luminosity = .044+.089*light+.21*fresnel+.055*veins+.071*pleats+.13*stars;
        shade = edge*(.34+.3*facing+.36*(1.-smoothstep(2.,5.,eye)));
        pigment = edge*(silver*luminosity+vec3f(.04,.054,.056)*throat+vec3f(.61,.47,.25)*gaze);
        if clay {
            return mix(landscape(uv,seconds),glaze(s.xy,-depth,light,vec3f(.55,.78,.85)),edge);
        }
        let waterX = world.x-26.*sin(a+.8);
        let curtain = sculpture(vec2f(waterX,world.y+23.*sin(a-.9))).g;
        let falls = material(vec2f(waterX,world.y+23.*sin(a-.9)),2.).a;
        let runoff = cloud((world+vec2f(7.*water.r,-seconds*121.))/296.);
        let impact = edge*max(falls,.19*curtain)*smoothstep(.0,.68,-screen.y);
        let sheet = edge*falls*smoothstep(-.4,.4,runoff.g-.55);
        pigment += silver*(impact*(.067+.28*runoff.b)+.075*sheet);
        shade *= 1.-sheet*.6;
    }
    if clay {return landscape(uv,seconds);}
    var color = landscape(uv+offset/size,seconds);
    let wakes = smoothstep(30.,174.,-along)*(1.-smoothstep(205.,325.,-along));
    let ribbon = 1.-smoothstep(2.,48.,abs(y+9.+27.*(vapor.r-.5)));
    let wake = wakes*ribbon*(1.-smoothstep(153.,205.,abs(d.y)));
    let aura = max(0.,1.-closest/15.);
    let plume = (wake*.55+aura*aura*.39)*(1.+2.*(1.-life));
    let glitter = cloud((d+vec2f(315.*t,105.*t)+vapor.r*9.)/518.).b;
    color = color*(1.-shade)+pigment;
    return color+silver*life*plume*(.047*vapor.r+.54*glitter);
}
