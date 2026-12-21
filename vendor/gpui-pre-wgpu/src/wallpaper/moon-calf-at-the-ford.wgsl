fn atlas(p: vec2f) -> vec2f {
    return (p-vec2f(1300,680))/vec2f(1520,1620);
}

fn pulse(t:f32, center:f32, width:f32) -> f32 {
    return 1.-smoothstep(0.,width,abs(t-center));
}

fn flare(p:vec2f) -> f32 {
    return exp(-dot(p,p));
}

fn ripple(d:vec2f,t:f32,lift:f32) -> vec2f {
    let dy=d.y-0.000098*d.x*d.x;
    let r=length(vec2f(d.x,dy*9.2));
    let time=t-r/68.;
    let phase=6.2831853*(time*.75+.043*sin(1.570796*time))+.038*sin(.068*d.x)+.05*sin(.13*d.x+.5*r);
    let sweep=1.-smoothstep(6.6,7.4,time)+smoothstep(11.,11.8,time);
    let waterline=smoothstep(4.,24.,r)*(1.-smoothstep(220.,520.,r));
    let glint=(.72+.21*sin(.047*d.x+.17*dy)+.14*sin(.38*d.x+.013*r)+.11*sin(1.7*d.x+.9*dy))*(.4+.68*smoothstep(.03,.7,abs(dy*9.2)/max(r,1.)));
    let profile=exp(-33.*(1.-cos(phase)))+.54*exp(-38.*(1.-cos(phase+1.8)))-.23*exp(-6.*(1.-cos(phase-.85)));
    let impact=(pulse(time,8.74,.19)+.65*pulse(time,11.67,.24))*(1.-smoothstep(50.,300.,r));
    let light=waterline*(glint*profile*sweep+impact*.84)*(.50-.00082*r);
    let contact=(1.-lift)*flare(d/vec2f(42.,6.));
    return vec2f(light+contact*.16,waterline*(sin(phase)*sweep+impact));
}

fn reedWind(p:vec2f,a:f32,base:vec3f) -> vec3f {
    let extent=vec2f(1520,1620);
    let coords=(p-vec2f(2560,180))/extent;
    let bend=textureSampleLevel(field,smp,coords,0);
    if bend.r==0. {return base;}
    let phase=3.*bend.a-1.5;
    let breeze=sin(4.*a+phase+.52*sin(2.*a))*.59+.29*sin(7.*a+1.8*phase)+.12*sin(11.*a+phase*3.);
    let lean=vec2f(9.8*breeze,-4.1*breeze+1.1*sin(6.*a+phase));
    let moving=coords+lean*bend.r/extent;
    let ground=textureSampleLevel(detail,smp,coords,0).rgb;
    let stalk=textureSampleLevel(layer,smp,moving,0).rgb-textureSampleLevel(detail,smp,moving,0).rgb;
    return mix(base,ground+stalk,smoothstep(0.,.1,bend.r));
}

fn thaw(p:vec2f,q:vec2f,t:f32,tip:vec2f,land:vec2f,flight:f32) -> f32 {
    let r=p-land;
    let age=t-flight;
    let wet=length(r*vec2f(1.,8.));
    let fall=saturate(t/flight);
    let path=vec2f(land.x, mix(tip.y-.55,land.y,fall*fall));
    let bead=mix(q-tip,p-path,smoothstep(0.,.12,t));
    let glint=flare(bead/vec2f(1.55,2.2+fall*2.7))*smoothstep(-.75,0.,t)*(1.-smoothstep(-.015,.05,age));
    let crest=(wet-69.*age);
    let rings=exp(-crest*crest*.024)+.4*exp(-(crest+19.)*(crest+19.)*.036);
    let spread=smoothstep(-.025,.06,age)*(1.-smoothstep(.18,1.7,age));
    return .57*glint+.28*spread*rings*(.8+.16*sin(.4*r.x));
}

const geometryView=false;

fn silk(p:vec2f,axis:vec2f,side:f32,k:f32,flap:f32,bank:f32,pitch:f32,wake:f32,substrate:vec3f) -> vec4f {
    let angle=bank+side*flap;
    let span=side*cos(angle);
    let u=p.x*sign(span)/max(.009,abs(span));
    let z=side*u*sin(angle);
    let v=(p.y+z*sin(pitch))/cos(pitch);
    let depth=z*cos(pitch)+v*sin(pitch);
    let local=vec2f(u,v);
    let st=local*vec2f(4.,2.5)+vec2f(8.5,108.5);
    if any(st<vec2f(1.)) || any(st>vec2f(239.,255.)) {return vec4f(substrate,-400.);}
    let pixel=(st+vec2f(1280.,1102.+256.*k))/vec2f(1520.,1620.);
    let feather=vec2f(.00061,.00008)/max(.18,abs(span));
    let sample=.5*textureSampleLevel(layer,smp,pixel,0)+.25*(textureSampleLevel(layer,smp,pixel+feather,0)+textureSampleLevel(layer,smp,pixel-feather,0));
    let rest=vec2f(1810.,936.)+mat2x2f(vec2f(.87758256,.47942554),vec2f(-.47942554,.87758256))*vec2f(u*side,v);
    let brush=textureSampleLevel(layer,smp,atlas(rest),0).rgb;
    let normal=vec3f(-sin(angle)*axis-cos(angle)*sin(pitch)*vec2f(-axis.y,axis.x),cos(angle)*cos(pitch));
    let facing=abs(normal.z);
    let ice=vec3f(.63,.82,.92);
    let lit=abs(dot(normal,vec3f(.53,-.71,.463)));
    let reverse=smoothstep(.01,.38,-normal.z);
    let under=textureSampleLevel(layer,smp,atlas(rest+vec2f(18.,-43.)),0).rgb;
    let pigment=mix(brush,under,reverse*.65);
    let grain=clamp(brush.g-under.g,-.14,.18);
    let frost=sample.b*.19+sample.g*.27+(.105+.17*grain)*(1.-sample.r);
    let enamel=mix(pigment,vec3f(pigment.g)*vec3f(.76,.97,1.14),.52+.31*reverse);
    let glow=vec3f(.23,.48,.59)*flare(vec2f(u,v)/vec2f(17.,21.));
    var paintColor=mix(brush,enamel*(.81+.21*lit)+ice*(.026+.037*lit+frost+grain*.34)+glow*.52,wake);
    let glass=mix(.91,.67,sample.r*facing)*(1.-.09*k);
    let alpha=sample.a*mix(1.,glass,wake)*smoothstep(.005,.05,abs(span));
    if geometryView {
        let line=min(abs(fract(u*.13)-.5),abs(fract(v*.13)-.5));
        paintColor=select(vec3f(.91,.52,.21),vec3f(.27,.73,.92),normal.z>0.)*(.54+.46*lit)*(.45+.55*smoothstep(.01,.08,line));
    }
    return vec4f(mix(substrate,paintColor,alpha),select(-400.,depth,sample.a>.1));
}

fn flight(p:vec2f,q:vec2f,t:f32,color:vec3f,reflectivity:f32) -> vec3f {
    let wake=smoothstep(.8,2.4,t)*(1.-smoothstep(20.85,22.2,t));
    if wake==0. && !geometryView {return color;}
    let airborne=smoothstep(1.95,2.65,t)*(1.-smoothstep(20.4,21.07,t));
    let coord=vec2f(1340.5,1110.5+min(478.,t*20.));
    let extent=vec2f(1520.,1620.);
    let high=textureSampleLevel(field,smp,coord/extent,0).gb;
    let low=textureSampleLevel(field,smp,(coord+vec2f(1,0))/extent,0).gb;
    let pose=textureSampleLevel(field,smp,(coord+vec2f(2,0))/extent,0).rgb*255.;
    let center=vec2f(1700.,700.)+255.*(high*256.+low)/64.;
    let z=pose.b*2.-200.;
    let heading=mix(.5,pose.r/29.-1.-select(0.,6.2831853,t>18.),smoothstep(1.98,2.32,t)*(1.-smoothstep(20.7,21.04,t)));
    let bank=(pose.g-128.)/84.;
    let beat=t*12.56637+1.33*sin(t*1.1)+.46*sin(2.9*t);
    let flutter=airborne*vec2f(3.8*sin(beat*.5),-5.*sin(beat-.4));
    let scale=820./(820.-z);
    let reflected=p.y>1281.;
    var point=mix(q,p,airborne);
    var result=color;
    if reflected {
        if reflectivity<.05 {return result;}
        point=vec2f(p.x+3.1*sin(.47*p.y+3.4*t)+1.2*sin(1.2*p.y-t),1281.-(p.y-1281.)*1.39+2.6*sin(.27*p.y+1.3*t));
    }
    let home=q-vec2f(1810.,936.);
    if all(abs(home)<vec2f(89.)) {
        let bed=textureSampleLevel(detail,smp,(vec2f(1390.,1210.)+home)/extent,0);
        result=mix(result,bed.rgb,bed.a*wake);
        result+=vec3f(.056,.139,.173)*wake*flare((home-vec2f(0.,22.))/vec2f(26.,20.))*(.62+.23*sin(2.8*t));
    }
    let d=(point-center-flutter)/scale;
    if max(abs(d.x),abs(d.y))>96. {return result;}
    let axis=vec2f(cos(heading),sin(heading));
    let local=vec2f(dot(d,axis),dot(d,vec2f(-axis.y,axis.x)));
    let cold=vec3f(.50,.79,.96);
    let light=flare(d/vec2f(40.))*wake;
    let occlusion=(1.-smoothstep(-52.,-6.,z))*smoothstep(.162,.314,color.g);
    var illuminated=result+cold*light*(.061+.018*sin(beat));
    let pitch=airborne*(.34+.26*sin(t*1.36));
    let thorax=local/vec2f(2.85,14.7*cos(pitch));
    let shell=sqrt(max(0.,1.-dot(thorax,thorax)));
    let fleck=textureSampleLevel(layer,smp,atlas(vec2f(1833.,974.)+local),0).rgb;
    let body=fleck*.67+cold*(.025+.21*shell+.046*cos(1.8*local.y));
    let antenna=abs(abs(local.x)-1.2-.22*max(0.,-local.y-9.)-.014*pow(max(0.,-local.y-9.),2.));
    let feeler=(1.-smoothstep(.18,.88,antenna))*smoothstep(8.,13.,-local.y)*(1.-smoothstep(21.,24.,-local.y));
    let skin=wake*max(.62*feeler,smoothstep(0.,.66,shell));
    let bodyDepth=local.y*tan(pitch)+shell*2.85;
    let shadow=flare((local-vec2f(-6,7))/vec2f(32.,18.))*.33*wake*(1.-airborne);
    illuminated*=1.-shadow;
    var sceneColor=illuminated;
    var nearest=-400.;
    for (var i=0;i<4;i++) {
        let side=select(-1.,1.,(i<2)==(bank<0.));
        let hind=f32(1-i%2);
        let swing=mix(.44*wake,.38+.86*sin(beat-.38*hind)+.09*sin(2.*beat),airborne);
        let wing=silk(local,axis,side,hind,swing,bank,pitch,wake,sceneColor);
        sceneColor=wing.rgb;
        nearest=max(nearest,wing.a);
    }
    sceneColor=mix(sceneColor,body,skin*select(.38,1.,bodyDepth>=nearest));
    if reflected {
        return mix(result,sceneColor,wake*reflectivity*.55*(.73+.24*sin(.63*p.y+2.*t)));
    }
    return mix(result,sceneColor,wake*(1.-occlusion));
}

fn pendant(p:vec2f,root:vec2f,tip:vec2f,width:f32,a:f32) -> vec2f {
    let b=(p.y-root.y)/(tip.y-root.y);
    let along=saturate(b);
    let dx=p.x-mix(root.x,tip.x,along);
    let weight=smoothstep(.03,1.,b)*(1.-smoothstep(1.,1.+18./(tip.y-root.y),b))*(1.-smoothstep(width*.43,width,abs(dx)));
    let lag=root.x*.013-along*.64;
    let theta=.063*sin(4.*a+1.6+.52*sin(2.*a)+lag*.25)+.032*sin(7.*a+lag)+.022*sin(10.*a+lag*1.6);
    let radius=tip-root;
    return weight*vec2f(-theta*radius.y,theta*radius.x+.5*theta*theta*radius.y);
}

fn paint(uv:vec2f,seconds:f32) -> vec3f {
    let t=seconds-24.*floor(seconds/24.);
    let a=t*.261799388;
    let wide=textureDimensions(plate).x>3500u;
    let size=select(vec2f(3319,2160),vec2f(3840,1616),wide);
    let p=uv*size+select(vec2f(260.5,0),vec2f(0,272),wide);
    if p.x>470. && p.x<970. && p.y>460. && p.y<1000. {
        var pull=vec2f(0.);
        if p.y<735. {
            pull+=pendant(p,vec2f(503,509),vec2f(509,701),26.,a)*.58;
            pull+=pendant(p,vec2f(773,479),vec2f(781,573),22.,a);
            pull+=pendant(p,vec2f(814,488),vec2f(808,568),14.,a);
            pull+=pendant(p,vec2f(872,510),vec2f(865,586),18.,a);
            pull+=pendant(p,vec2f(921,527),vec2f(925,604),26.,a);
        }
        if p.y>696. {
            pull+=pendant(p,vec2f(718,701),vec2f(718,789),20.,a);
            pull+=pendant(p,vec2f(665,746),vec2f(667,910),19.,a)*.62;
            pull+=pendant(p,vec2f(643,773),vec2f(644,868),16.,a);
            pull+=pendant(p,vec2f(709,870),vec2f(718,974),18.,a);
        }
        return textureSampleLevel(plate,smp,uv+pull/size,0).rgb;
    }
    if p.y<460. && p.x>2260. && p.x<3530. {
        let d=p-vec2f(3072.,156.);
        let exposure=smoothstep(2260.,2540.,p.x)*(1.-smoothstep(3240.,3530.,p.x))*smoothstep(14.,88.,p.y)*(1.-smoothstep(330.,460.,p.y));
        let wind=vec2f(28.*sin(a+.003*p.y)+8.*sin(2.*a+.003*p.x),5.*sin(a-.004*p.x));
        let drift=wind*vec2f(1.,smoothstep(0.,20.,uv.y*size.y))*exposure*smoothstep(55.,122.,length(d));
        let sky=textureSampleLevel(plate,smp,uv+drift/size,0).rgb;
        if !wide && dot(d,d)<23040. {
            let vapor=textureSampleLevel(plate,smp,(vec2f(2820.,275.)+d*.82+wind*2.7-vec2f(260.5,0))/size,0).rgb;
            let shade=smoothstep(.128,.244,vapor.g)*flare(d/vec2f(86.,71.));
            return mix(sky,vapor,.52*shade*(1.-smoothstep(124.,151.,length(d))));
        }
        return sky;
    }
    if abs(p.x-637.)<210. && abs(p.y-1416.)<230. {
        let d=p-vec2f(637.,1416.);
        let tip=smoothstep(0.,36.,-d.y)*(1.-smoothstep(38.,64.,-d.y))*(1.-smoothstep(6.,21.,abs(d.x)));
        let fire=.43*sin(35.*a)+.3*sin(63.*a+sin(19.*a))+.27*sin(11.*a+1.2);
        let lean=2.6*sin(13.*a+sin(6.*a))+1.2*sin(39.*a);
        let col=textureSampleLevel(plate,smp,uv+tip*vec2f(lean,5.*fire)/size,0).rgb;
        return col*(1.+.23*fire*flare(d/vec2f(103.,124.))*smoothstep(.05,.23,col.r));
    }
    let base=textureSampleLevel(plate,smp,uv,0).rgb;
    if p.x>2560. && p.y>1280. && p.y<1800. && (p.x>2820. || p.y>1780.) {
        return reedWind(p,a,base);
    }
    if p.x>2480. && p.x<3030. && p.y>1990. {
        let depth=smoothstep(2000.,2054.,p.y-.16*(p.x-2650.))*smoothstep(2480.,2550.,p.x)*(1.-smoothstep(2930.,3030.,p.x));
        let wave=vec2f(2.6*sin(.25*p.y+5.*a+.009*p.x)+1.2*sin(.59*p.y-7.*a),.37*sin(.19*p.y+4.*a));
        return textureSampleLevel(plate,smp,uv+depth*wave/size,0).rgb;
    }
    if any(p<vec2f(1300,680)) || any(p>vec2f(2820,1780)) {return base;}
    let f=textureSampleLevel(field,smp,atlas(p),0);
    let inhale=sin(a*5.+.29*sin(2.*a))+.19*sin(10.*a-.7);
    let lift=smoothstep(6.35,8.07,t)*(1.-smoothstep(10.,11.72,t));
    let nod=sin(9.*a+.5*sin(a*3.));
    let pivot=vec2f(2147,1281);
    let d=p-pivot;
    let tilt=.009*nod+.006*inhale-.046*lift-.014*pulse(t,17.4,1.15);
    let raise=vec2f(8.*lift+2.7*nod,-32.*lift+.95*nod+.8);
    let turn=vec2f(sin(tilt),cos(tilt)-1.);
    let v=d-raise;
    let motion=vec2f(turn.x*v.y,-turn.x*v.x)+turn.y*v-raise;
    let breath=vec2f(-1.7,(947.-p.y)*.028+2.1)*inhale;
    var q=p+motion*f.b+breath*f.g;
    let tail=flare((p-vec2f(1452.,1013.))/vec2f(41.,78.));
    q.x+=tail*(4.*sin(4.*a)+6.*pulse(t,15.,1.4));
    let ear=q-vec2f(2225,1166);
    q.y+=smoothstep(0.,65.,ear.x)*(1.-smoothstep(66.,96.,ear.x))*(1.-smoothstep(8.,30.,abs(ear.y)))*(6.*pulse(t,9.5,.4)-2.*pulse(t,9.89,.33)+4.*pulse(t,20.8,.34));
    let eye=q-vec2f(2138.8,1200.4);
    let blink=pulse(t,4.7,.32)+pulse(t,9.12,.37)+pulse(t,17.15,.31);
    q.y+=(eye.y-eye.x*.59)*blink*4.8*flare(vec2f(eye.x/10.,(eye.y-eye.x*.59)/6.));
    let animal=textureSampleLevel(layer,smp,atlas(q),0);
    let moonlight=.19*inhale+.08*sin(7.*a+.009*p.x)+.18*pulse(t,12.5,1.4);
    let cyan=vec3f(.42,.91,1.);
    var color=mix(base,animal.rgb,animal.a);
    if p.y>1080. {
        let behind=textureSampleLevel(detail,smp,atlas(p),0).rgb;
        var lake=behind;
        if p.y>1220. && f.r>0. {
            var wave=vec2f(0.);
            if abs(d.y)<95. && abs(d.x)<530. {wave=ripple(d,t,lift);}
            let h=p.y*.34+.56*sin(p.x*.026+3.*a);
            let drift=vec2f(1.65*sin(h+7.*a)+1.15*sin(2.15*h-5.*a),.58*sin(h*.39-4.*a+p.x*.018));
            let mirror=vec2f(d.x,-d.y)-raise;
            let reflected=(vec2f(turn.x*mirror.y,-turn.x*mirror.x)+turn.y*mirror-raise)*vec2f(1.,-1.);
            let amp=smoothstep(1250.,1300.,p.y)*(1.-smoothstep(1610.,1750.,p.y));
            let reflection=smoothstep(1840.,2070.,p.x)*(1.-smoothstep(2510.,2600.,p.x))*smoothstep(-9.,0.,d.y);
            let water=p+f.r*(drift*amp+vec2f(.8,1.14)*wave.y+reflected*reflection*(1.-smoothstep(1570.,1730.,p.y)));
            let below=textureSampleLevel(detail,smp,atlas(water),0);
            lake=mix(behind,below.rgb,f.r);
            if water.y<1284. && d.y> -10. && abs(d.x)<165. {
                lake=mix(lake,textureSampleLevel(detail,smp,atlas(vec2f(p.x,1256.+.56*d.y+wave.y)),0).rgb,reflection*(1.-smoothstep(1280.,1284.,water.y))*(1.-smoothstep(60.,165.,abs(d.x))));
            }
            lake+=cyan*wave.x*f.r;
        }
        color=mix(mix(base,lake,smoothstep(1080.,1120.,p.y)),animal.rgb,animal.a);
        if abs(d.x)<25. && abs(d.y)<45. {
            let falling=smoothstep(8.42,8.74,t);
            let drop=vec2f(8.,-30.+31.*falling*falling);
            let bead=flare((d-drop)/vec2f(1.65,2.4+falling*1.6));
            color+=cyan*.64*bead*smoothstep(8.1,8.43,t)*(1.-smoothstep(8.72,8.8,t));
        }
    }
    color+=cyan*f.a*moonlight*smoothstep(.15,.6,color.b);
    if p.x>2230. && p.x<2610. && p.y>1080. && p.y<1330. {
        color+=cyan*(thaw(p,q,t-2.4,vec2f(2383.5,1197.),vec2f(2382.8,1292.),.48)
                    +thaw(p,q,t-15.3,vec2f(2476.5,1120.),vec2f(2473.7,1280.),.62));
    }
    let edge=min(min(p.x-1300.,2820.-p.x),min(p.y-680.,1780.-p.y));
    var result=mix(base,color,smoothstep(0.,50.,edge));
    if p.x>1680. && p.x<2520. && p.y>680. && p.y<1780. {
        result=flight(p,q,t,result,f.r);
    }
    if p.x>2560. && p.y>1280. {result=reedWind(p,a,result);}
    return result;
}
