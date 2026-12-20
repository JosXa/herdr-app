fn spin(v: vec2f,a: f32) -> vec2f {
    let c=cos(a);
    let s=sin(a);
    return vec2f(c*v.x-s*v.y,s*v.x+c*v.y);
}
fn chimePart(p: vec2f,index: f32) -> vec4f {
    let a=textureSampleLevel(layer,smp,(p+vec2f(0.,index*1152.))/vec2f(720.,5336.),0.);
    return select(vec4f(0.),a,all(p>vec2f(1.)) && all(p<vec2f(719.,1151.)));
}
fn lantern(pos: vec2f,t: f32,origin: vec2f,phase: f32,size: f32,pond: f32) -> vec3f {
    let d=pos-origin;
    if abs(d.x)>128. || d.y< -105. || d.y>220. {return vec3f(0.);}
    let a=t+phase;
    let drift=vec2f(58.*sin(2.*a)+22.*sin(5.*a+.6)+7.*cos(11.*a),30.*sin(3.*a+.8)+13.*sin(7.*a)+6.*cos(9.*a));
    let pulse=.5+.5*cos(t*floor(5.+phase)+phase*4.+1.2*sin(3.*a));
    let glow=pulse*pulse*(.66+.3*cos(2.*a));
    let v=(d-drift)/size;
    let r=dot(v,v);
    var brightness=.78*exp2(-r*.31)+.17*exp2(-r*.018)+.038*exp2(-r*.0026);
    if pond>0. && abs(pos.y-pond)<82. {
        let mirror=vec2f(v.x+sin(t*12.+pos.y*.91)*3.,(pos.y-pond+drift.y)*.26);
        brightness+=.19*exp2(-dot(mirror,mirror)*.068)*smoothstep(-.4,.7,sin(pos.y*1.6-13.*t));
    }
    return vec3f(.94,1.,.43)*brightness*glow;
}
fn rigFrame(index: i32,row: i32) -> vec2f {
    let data=textureLoad(detail,vec2i(index%720,index/720+row*4),0);
    return (data.xz*256.+data.yw)*(4./257.)-2.;
}
fn rig(frame:f32,row:i32)->vec2f {
    return mix(rigFrame(i32(frame),row),rigFrame((i32(frame)+1)%2880,row),fract(frame));
}
fn paint(uv: vec2f, seconds: f32) -> vec3f {
    let t=fract(seconds/24.)*6.28318530718;
    let wide=textureDimensions(plate).x>3300u;
    let extent=select(vec2f(3024.,1968.)*2160./1968.,vec2f(3840.,1616.),wide);
    let pos=uv*extent+select(vec2f(237.*2160./1968.,0.),vec2f(0.,38.),wide);
    let masks=textureSampleLevel(field,smp,pos/vec2f(3840.,2160.),0.);
    let wind=sin(3.*t)+.43*sin(5.*t+.9)+.23*sin(8.*t-1.6);
    var offset=vec2f(0.);
    let indoors=pos.x<390. || pos.y>1720.;
    if masks.r>.001 && !indoors {
        offset=masks.r*vec2f(8.*sin(t+.0013*pos.x)+3.*sin(2.*t-.003*pos.y),1.6*sin(t-.004*pos.x));
    }
    var sparkle=0.;
    if masks.g>.001 {
        let rip=sin(pos.y*.33+pos.x*.023-t*10.)+.47*sin(pos.y*.87-.037*pos.x-16.*t);
        sparkle=masks.g*rip;
    }
    var rgb=textureSampleLevel(plate,smp,uv+offset/extent,0.).rgb;
    rgb+=vec3f(.89,.94,1.)*sparkle*.15*smoothstep(.21,.62,rgb.g);
    let reeds=pos.x>3310. && pos.y>1368. && pos.y<1720.;
    if reeds || (pos.x>520. && pos.x<1200. && pos.y>130. && pos.y<1570.) {
        let origin=select(vec2f(500.,100.),vec2f(3300.,1350.),reeds);
        let v=pos-origin;
        let scale=select(1968./2160.,1.,wide);
        let start=round(origin*scale)-select(vec2f(237.,0.),vec2f(0.,38.),wide);
        let tile=uv*vec2f(textureDimensions(plate))-start+vec2f(0.,select(3456.,4936.,reeds));
        var shift=vec2f(0.);
        if reeds {
            let baseX=select(select(263.,358.,v.y<228. || v.x>288.),535.,v.x>373.);
            let gust=sin(3.*t+.006*baseX)+.46*sin(6.*t-.013*baseX)+.24*sin(9.*t-.006*v.y);
            shift=vec2f(6.7,-2.8)*gust*smoothstep(0.,157.,baseX-v.x);
        } else {
            let leaf=sin(3.*t-.006*pos.y)+.4*sin(7.*t+.008*pos.x)+.16*sin(13.*t-.022*pos.y);
            let pin=select(smoothstep(106.,246.,v.x),smoothstep(157.,263.,v.y),v.y<296.);
            let root=select(pin,smoothstep(0.,85.,v.y-257.),v.x>330. && v.y<500.);
            shift=vec2f(3.2*leaf,1.6*sin(5.*t+.014*pos.x+.006*pos.y))*root;
        }
        let old=textureSampleLevel(layer,smp,tile/vec2f(720.,5336.),0.);
        let fresh=textureSampleLevel(layer,smp,(tile+shift*scale)/vec2f(720.,5336.),0.);
        rgb+=fresh.rgb-old.rgb;
    }
    if indoors && masks.r>.001 {
        let phase=.006*pos.y-.004*pos.x;
        let shade=vec2f(4.1*wind+2.7*sin(6.*t+phase),2.6*sin(3.*t+phase)+1.2*sin(8.*t+phase));
        let luma=textureSampleLevel(field,smp,(pos+shade)/vec2f(3840.,2160.),0.).a;
        rgb+=vec3f(1.,1.,.87)*(luma-masks.a)*masks.r*.46*smoothstep(.01,.08,luma);
    }
    if all(abs(pos-vec2f(2549.,1158.))<vec2f(29.,19.)) {
        let walk=smoothstep(1.33,2.1,t);
        let local=pos-vec2f(2500.+100.*walk,1154.+1.15*sin(22.*walk));
        let head=length(local/vec2f(5.,6.4));
        let shoulders=length((local-vec2f(-1.,19.))/vec2f(11.,14.));
        let shadow=1.-smoothstep(.42,1.52,min(head,shoulders));
        rgb*=1.+smoothstep(.22,.5,rgb.r)*(.026*sin(7.*t)+.015*sin(19.*t)-.53*shadow);
    }
    if pos.y>1050. && pos.y<1700. {
        rgb+=lantern(pos,t,vec2f(1104.,1282.),.3,1.12,1405.);
        rgb+=lantern(pos,t,vec2f(1279.,1228.),3.8,.87,0.);
        rgb+=lantern(pos,t,vec2f(1740.,1303.),2.2,1.18,1421.);
        rgb+=lantern(pos,t,vec2f(2208.,1201.),1.4,.78,0.);
        rgb+=lantern(pos,t,vec2f(2732.,1174.),4.6,.72,0.);
        rgb+=lantern(pos,t,vec2f(2982.,1281.),2.8,.94,1400.);
        rgb+=lantern(pos,t,vec2f(3115.,1389.),.94,1.38,0.);
        rgb+=lantern(pos,t,vec2f(3250.,1468.),5.3,1.55,0.);
    }
    let p=pos-vec2f(1500.,0.);
    if p.x<10. || p.x>1040. || p.y<294. || p.y>1330. {return rgb;}
    let hinge=vec2f(277.,298.);
    let frame=fract(seconds/24.)*2880.;
    let angles=rig(frame,0);
    let twist=rig(frame,1);
    let air=rig(frame,2);
    let swing=angles.y;
    let yaw=twist.x*.62;
    let q=hinge+spin(p-hinge,swing);
    let pivot=vec2f(277.,349.);
    let pendulum=angles.x-swing;
    let line=spin(q-pivot,pendulum);
    let rod=vec2f(289.5,627.)+spin(line-vec2f(0.,278.),-.216);
    let thread=pivot+spin(line,-.042);
    let cord=mix(thread,rod,smoothstep(606.,618.,thread.y));
    if p.y>600. {
        let hole=vec2f(347.,821.);
        let flick=twist.y*.75-.34-angles.x+.216;
        let v=spin(cord-hole,flick);
        let axis=vec2f(.6,.8);
        let side=vec2f(.8,-.6);
        let along=dot(v,axis);
        let across=dot(v,side);
        var s=along;
        var paperUV=hole;
        var turn=0.;
        for(var i=0;i<3;i++){
            let u=clamp(s/416.,0.,1.1);
            turn=air.x*(.5+u)+.16*sin(10.*t-3.2*u)*u;
            let bend=u*u*(23.*sin(7.*t-2.3*u)+12.*sin(12.*t-3.5*u));
            let center=-43.*sin(u*3.14159);
            let width=(across*(1.-bend/1050.)-center-bend*.38)/(cos(turn)+across*sin(turn)/1050.);
            let z=bend+width*sin(turn);
            s=along*(1.-z/1050.);
            paperUV=hole+axis*s+side*(center+width);
        }
        let slip=textureSampleLevel(detail,smp,max(paperUV,vec2f(0.,15.))/vec2f(720.,1152.),0.);
        let knot=exp2(-dot(paperUV-hole-vec2f(-4.,-13.),paperUV-hole-vec2f(-4.,-13.))*.009);
        rgb=mix(rgb,slip.rgb*(1.+.15*sin(turn)-.25*knot),slip.a);
    }
    let clapper=chimePart(cord,2.);
    if p.y<690. {
        let center=vec2f(280.4,499.6);
        let normal=(q-center)/vec2f(198.8,183.2);
        let z=sqrt(max(0.,1.-dot(normal,normal)));
        let rim=smoothstep(576.,613.,q.y);
        let turn=yaw*min(1.,z*2.35)*smoothstep(353.,405.,q.y)*(1.-rim);
        let ray=spin(vec2f(normal.x,z),turn);
        let local=vec2f(normal.y,ray.y);
        let surface=vec2f(center.x+ray.x*198.8,q.y);
        let glass=chimePart(q,0.);
        let pigment=chimePart(surface,0.).rgb;
        let enamel=chimePart(surface,1.).a;
        let world=spin(q-center,-swing);
        let moon=chimePart(center+world,1.).rgb;
        let sight=normalize(vec3f(normal,z+.001));
        let incoming=refract(vec3f(0.,0.,-1.),sight,.67);
        let sky=textureSampleLevel(plate,smp,uv+(offset+incoming.xy*48.)/extent,0.).rgb;
        let clear=.29*z*(1.-rim)*(1.-enamel)*smoothstep(346.,385.,q.y)*(1.-smoothstep(.12,.25,pigment.g));
        let delta=abs(q.y-632.);
        let band=abs(length((q-vec2f(282.,632.))/vec2f(125.,24.))-1.);
        let focus=exp2(-band*band*180.)*smoothstep(351.,406.,q.x);
        let gap=max(0.,.386-pendulum);
        let contact=exp2(-gap*36.)*exp2(-delta*.095)*smoothstep(366.,398.,q.x);
        let caustic=vec3f(.35,.47,.65)*focus*(.06+.21*contact);
        rgb=mix(rgb,mix(pigment,sky,clear)+moon+caustic,glass.a);
        let lip=1.-smoothstep(.018,.19,band);
        let cover=max(enamel,lip*smoothstep(625.,635.,q.y)*.68);
        let shaft=clapper.rgb*(1.-.18*contact)+caustic*.62;
        rgb=mix(rgb,shaft,clapper.a*(1.-cover));
    } else {
        rgb=mix(rgb,clapper.rgb,clapper.a);
    }
    return clamp(rgb,vec3f(0.),vec3f(1.));
}
