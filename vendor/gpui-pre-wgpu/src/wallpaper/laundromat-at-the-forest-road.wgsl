fn gauss(p: vec2f) -> f32 {
    return exp(-dot(p,p));
}

fn washerFrame(p: vec2f, i: f32) -> vec3f {
    let index = u32(i) % 240u;
    let offset = vec2f(f32(index % 16u), f32(index / 16u));
    return textureSampleLevel(layer,smp,(offset*vec2f(192,224)+p)/vec2f(3072,3530),0).rgb;
}

fn shadeRadius(y: f32) -> f32 {
    var ys=array<f32,12>(-60.,23.,25.,27.,37.,42.,50.,60.,72.,85.,97.,110.);
    var rs=array<f32,12>(17.,17.,28.,31.5,32.5,42.,57.,68.,78.5,87.,93.5,98.5);
    var r=17.;
    for (var i=0u;i<11u;i++) {
        if y>=ys[i] && y<=ys[i+1u] {
            r=mix(rs[i],rs[i+1u],(y-ys[i])/(ys[i+1u]-ys[i]));
        }
    }
    return r;
}

fn swingAngles(seconds: f32) -> vec2f {
    let s=fract((seconds-1.31)/8.)*8.;
    var a=.15;
    for (var k=0.;k<3.;k+=1.) {
        let e=s+8.*k;
        a+=1.8*(1.-exp(-e/.6))*exp(-e/2.6);
    }
    let w=6.2831853*15./24.*seconds;
    return vec2f(.07*a*sin(w),.045*a*sin(w+1.1));
}

fn swingFrame(angles: vec2f) -> mat3x3f {
    let cz=cos(angles.x);
    let sz=sin(angles.x);
    let cx=cos(angles.y);
    let sx=sin(angles.y);
    let rz=mat3x3f(cz,sz,0.,-sz,cz,0.,0.,0.,1.);
    let rx=mat3x3f(1.,0.,0.,0.,cx,sx,0.,-sx,cx);
    return rz*rx;
}

fn shadeBody(q: vec3f, inverse: mat3x3f) -> vec3f {
    return inverse*(q-vec3f(0,-380,2000))-vec3f(0,60,0);
}

fn insideShade(b: vec3f) -> bool {
    return b.y>-60. && b.y<110. && length(b.xz)<shadeRadius(b.y);
}

fn shadeHit(s: vec2f, inverse: mat3x3f) -> vec4f {
    let dir=vec3f((s.x-1613.)/2000.,(s.y-800.)/2000.,1.);
    var near=1870.;
    var far=0.;
    for (var i=0;i<36;i++) {
        let z=1870.+f32(i)*7.;
        if insideShade(shadeBody(dir*z,inverse)) {
            far=z;
            break;
        }
        near=z;
    }
    if far==0. {
        return vec4f(0);
    }
    for (var i=0;i<7;i++) {
        let mid=.5*(near+far);
        if insideShade(shadeBody(dir*mid,inverse)) { far=mid; } else { near=mid; }
    }
    var b=shadeBody(dir*far,inverse);
    if b.y>108.5 {
        b.y=110.;
    } else {
        b.z=-abs(b.z);
    }
    let rest=b+vec3f(0,-320,2000);
    return vec4f(1613.+2000.*rest.x/rest.z,800.+2000.*rest.y/rest.z,1.,0.);
}

fn lampLight(q: vec3f, normal: vec3f, frame: mat3x3f) -> f32 {
    let bulb=vec3f(0,-380,2000)+frame*vec3f(0,110,0);
    let ray=q-bulb;
    let d=length(ray);
    let cone=smoothstep(.15,.75,dot(ray/d,frame*vec3f(0,1,0)));
    return cone*max(dot(normal,-ray/d),0.)*250000./(d*d);
}

fn relight(c: vec3f, p: vec2f, frame: mat3x3f) -> vec3f {
    let label=textureSampleLevel(layer,smp,(vec2f(300,3360)+clamp((p-vec2f(1130,472))/4.,vec2f(.5),vec2f(271.5,164.5)))/vec2f(3072,3530),0);
    if label.r<.004 {
        return c;
    }
    let wallZ=2300.;
    let wall=vec3f((p.x-1613.)*wallZ/2000.,(p.y-800.)*wallZ/2000.,wallZ);
    let tableZ=2000.*275.6/max(p.y-800.,200.);
    let top=vec3f((p.x-1613.)*tableZ/2000.,275.6,tableZ);
    let rest=mat3x3f(1.,0.,0.,0.,1.,0.,0.,0.,1.);
    let wallRatio=(lampLight(wall,vec3f(0,0,-1),frame)+.5)/(lampLight(wall,vec3f(0,0,-1),rest)+.5);
    let tableRatio=(lampLight(top,vec3f(0,-1,0),frame)+.5)/(lampLight(top,vec3f(0,-1,0),rest)+.5);
    let ratio=clamp(mix(wallRatio,tableRatio,label.g),.75,1.35);
    let warmth=saturate((c.r-c.b)*4.+.35);
    return c*mix(1.,ratio,label.r*warmth);
}

fn lamp(p: vec2f, seconds: f32, pixel: vec2f, origin: vec2f) -> vec3f {
    let frame=swingFrame(swingAngles(seconds));
    let inverse=transpose(frame);
    let clean=relight(textureSampleLevel(layer,smp,(vec2f(0,3360)+clamp(p-vec2f(1480,470),vec2f(.5),vec2f(269.5,169.5)))/vec2f(3072,3530),0).rgb,p,frame);
    var sum=vec3f(0);
    var cover=0.;
    for (var i=0;i<4;i++) {
        let jitter=vec2f(f32(i&1),f32(i>>1u))-.5;
        let hit=shadeHit(p+jitter*.5,inverse);
        if hit.z>0. {
            sum+=textureSampleLevel(plate,smp,(hit.xy-origin)*pixel,0).rgb;
            cover+=.25;
        }
    }
    return mix(clean,sum/max(cover*4.,1.),cover);
}

fn vapor(p: vec2f) -> f32 {
    return textureSampleLevel(detail,smp,(clamp(p,vec2f(0.5),vec2f(111.5,143.5))+vec2f(200,0))/1024.,0).a;
}

fn ripple(p: vec2f, t: f32) -> vec2f {
    let grid=p/vec2f(99,28);
    let seed=textureLoad(detail,vec2i(floor(grid))+vec2i(320,210),0).b;
    let age=fract(seed*17.+t*(31.+floor(19.*seed)));
    let delta=fract(grid)-vec2f(.4+.2*seed,.4+.2*fract(seed*19.));
    let d=length(delta);
    let wave=(d-.37*sqrt(age))*31.;
    let peak=exp(-wave*wave)*(1.-age)*smoothstep(0.,.07,age);
    return vec2f(peak*wave,peak);
}

fn bough(p: vec2f, phase: f32) -> vec2f {
    let mask=textureSampleLevel(detail,smp,vec2f((p.x-280.)*.5,p.y+600.)/1024.,0).a;
    let lag=p.x*.004+p.y*.002;
    let breeze=sin(phase*5.-lag)+.47*sin(phase*11.-lag*1.6)+.19*sin(phase*19.+p.x*.028);
    let gust=smoothstep(.22,.96,cos(phase*3.-lag*.27));
    return mask*smoothstep(327.,1080.,p.x)*vec2f(.88*breeze+1.56*gust,3.8*sin(phase*5.-lag-.6)-7.*gust+1.6*sin(phase*14.+lag));
}

fn shed(c: vec3f, p: vec2f, tip: vec2f, t: f32, rate: f32, offset: f32, pixel: vec2f, uv: vec2f, shift: vec2f) -> vec3f {
    let age=fract(t*rate+offset);
    let elapsed=age*24./rate;
    let release=bough(tip,6.2831853*(t-age/rate));
    let old=(p+shift-tip)/vec2f(5.5,9.);
    let hole=1.-smoothstep(.76,1.25,length(old));
    let recover=smoothstep(.19,.97,age);
    let glass=textureSampleLevel(plate,smp,uv+(shift+vec2f(10.,0))*pixel,0).rgb;
    let delta=p-tip-release-vec2f(elapsed*13.,elapsed*elapsed*1100.);
    let drop=delta/vec2f(2.4,5.+elapsed*22.);
    let glint=gauss(drop-vec2f(.28,.66))+.5*gauss(drop*vec2f(1.7,1.)+vec2f(.7,.47));
    return mix(c,glass,hole*(1.-recover))+vec3f(.33,.25,.16)*glint*(1.-smoothstep(.24,.42,elapsed));
}

fn leafMask(p: vec2f) -> f32 {
    return textureSampleLevel(detail,smp,vec2f(p.x-1660.,clamp(p.y-1008.,1.,62.)+230.)/1024.,0).a;
}

fn paint(uv: vec2f, seconds: f32) -> vec3f {
    let size=vec2f(textureDimensions(plate));
    let scale=select(1.09756,1.,size.x>3500.);
    let p=uv*size*scale+select(vec2f(260.55,-272.01),vec2f(0),size.x>3500.);
    let t=fract(seconds/24.);
    let phase=6.2831853*t;
    let m=textureSampleLevel(field,smp,p/vec2f(3840,1616),0);
    var shift=vec2f(0);
    var extra=vec3f(0);
    if p.y<319. && p.x>328. && p.x<1560. {
        shift-=bough(p,phase);
    }
    if all(abs(p-vec2f(3010,877))<vec2f(270,144)) {
        let head=p-vec2f(2981,846);
        let nod=.035*sin(phase*3.+1.2)+.18*smoothstep(.43,.88,-cos(phase))-.049*sin(phase*2.);
        let weight=smoothstep(-32.,35.,head.x)*(1.-smoothstep(76.,127.,abs(p.y-877.)))*(1.-smoothstep(122.,178.,head.x));
        let q=vec2f(cos(nod)*head.x+sin(nod)*head.y,cos(nod)*head.y-sin(nod)*head.x);
        shift+=(q-head)*weight;
        let ear=q-vec2f(47,-26);
        let flick=.44*pow(max(0.,cos(phase*3.+1.4)),44.)-.21*pow(max(0.,cos(phase*3.+1.05)),64.);
        shift+=vec2f(ear.y,-ear.x)*flick*(1.-smoothstep(29.,49.,length(ear)))*smoothstep(-2.,12.,-ear.y);
        shift.y+=2.9*sin(phase*6.)*gauss((p-vec2f(2899,819))/vec2f(76,51));
        if p.x>3040. && p.y>842. {
            let age=fract(t*6.+.42);
            let source=vec2f(2981,846)+vec2f(cos(nod)*99.-sin(nod)*55.,sin(nod)*99.+cos(nod)*55.);
            let jet=p-source-vec2f(7.+119.*age,6.+age*(96.-121.*age));
            let soot=textureSampleLevel(detail,smp,(jet/vec2f(9,7)+vec2f(220.+age*4.,328.))/1024.,0).b;
            let cloud=gauss((jet-vec2f(0,jet.x*(.52-age)))/vec2f(8.+57.*age,3.+27.*age));
            let trail=gauss((jet+vec2f(56.*age,19.*age))/vec2f(6.+34.*age,3.+13.*age));
            extra+=vec3f(.072,.083,.095)*(cloud+trail*.58)*smoothstep(.0,.11,age)*(1.-smoothstep(.14,.79,age))*(soot+.35);
        }
    }
    if m.a>.001 {
        let fog=textureSampleLevel(detail,smp,(p/vec2f(210,64)+vec2f(4.*sin(phase),.5*cos(2.*phase)))/1024.,0).b;
        extra+=m.a*vec3f(.061,.08,.105)*(fog-.41);
    }
    if m.r>.001 && p.y>940. {
        let rings=ripple(p,t)+ripple(p+vec2f(38,113),t);
        let shimmer=textureSampleLevel(detail,smp,fract(p/vec2f(14572,1475)+vec2f(.03*sin(phase),t)),0).b-.49;
        shift.y+=m.r*(rings.x*6.+shimmer*4.);
        extra+=m.r*rings.y*vec3f(.081,.069,.055);
    }
    var c=textureSampleLevel(plate,smp,uv+shift/(scale*size),0).rgb;
    if abs(p.x-1080.)<26. && p.y>252. && p.y<500. {
        c=shed(c,p,vec2f(1080,280),t,11.,.31,1./(scale*size),uv,shift);
    }
    if abs(p.x-1276.)<26. && p.y>173. && p.y<418. {
        c=shed(c,p,vec2f(1276,200),t,8.,.85,1./(scale*size),uv,shift);
    }
    if all(abs(p-vec2f(1759,1031))<vec2f(52,37)) {
        let draft=smoothstep(.62,1.,cos(phase*3.-1.93));
        let rise=draft*(19.+5.*sin(phase*23.)+3.*sin(phase*31.));
        let x=saturate((p.x-1718.)/83.);
        let lift=rise*x*x;
        let back=vec2f(0,lift);
        let page=textureSampleLevel(plate,smp,uv+back/(scale*size),0).rgb;
        let plane=leafMask(p+back);
        let shadow=leafMask(p)*smoothstep(0.,8.,lift);
        let lip=plane*(1.-leafMask(p+back+vec2f(0,1.5)));
        c=mix(c*(1.-shadow*.35),page*(1.+lift*.005),plane)+lip*vec3f(.16,.12,.08)*smoothstep(0.,3.,lift);
    }
    let door=p-vec2f(1203,872);
    if all(abs(door)<vec2f(88,105)) {
        let radius=length(door/vec2f(76,91));
        let local=door+vec2f(96,112);
        let surf=textureSampleLevel(detail,smp,local/1024.,0);
        let time=t*1440.+7.*sin(phase*3.)+3.*sin(phase*7.);
        let drum=mix(washerFrame(local,floor(time)),washerFrame(local,floor(time)+1.),fract(time));
        let rim=1.-smoothstep(.74,1.015,radius);
        let wash=drum*(.84+.14*rim)+vec3f(.012,.014,.016)+vec3f(1,.72,.49)*surf.a*.42+(surf.b-.49)*.069;
        c=mix(c,wash,1.-smoothstep(.962,1.026,radius));
    }
    let cup=p-vec2f(1808,837);
    if all(abs(cup-vec2f(56,72))<vec2f(56,72)) {
        let h=saturate((137.-cup.y)/115.);
        let flow=phase*8.-h*8.;
        let drift=vec2f(13.*sin(flow)+9.*sin(phase*3.-h*3.),8.*sin(flow+.8));
        let plume=vapor(cup+drift*h);
        c+=vec3f(.19,.109,.063)*(plume*(1.+.25*sin(flow))-vapor(cup));
    }
    if all(abs(p-vec2f(1674,804))<vec2f(544,332)) {
        c=relight(c,p,swingFrame(swingAngles(t*24.)));
    }
    if all(abs(p-vec2f(1615,555))<vec2f(135,76)) && p.y>=486. {
        c=lamp(p,t*24.,1./(scale*size),select(vec2f(260.55,-272.01),vec2f(0),size.x>3500.));
    }
    let lit=m.b;
    let distant=textureSampleLevel(detail,smp,fract(p/1024.-vec2f(t,22.*t)),0).r;
    let near=textureSampleLevel(detail,smp,fract(p/1420.-vec2f(t,24.*t)),0).g;
    let drops=distant*.063+near*.111;
    extra+=drops*mix(vec3f(.72,.86,1),vec3f(2.4,1.73,1.12),lit);
    if m.g>.001 {
        let stream=textureSampleLevel(detail,smp,fract(vec2f((floor(p.x/4.)+.5)/1024.,sqrt(max(p.y-298.,0.))*.009-4.*t)),0).b;
        let bead=smoothstep(.61,.86,stream);
        extra+=m.g*vec3f(1.,.75,.51)*(.04+.51*bead)*(.63+lit);
    }
    return c+extra;
}
