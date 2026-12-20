fn spin(p:vec2f,a:f32)->vec2f{
    return p*cos(a)+vec2f(-p.y,p.x)*sin(a);
}

fn leather(q:vec2f,turn:f32,mirror:bool)->vec3f{
    let z=sqrt(max(0.,1.-dot(q,q)));
    let n=vec3f(q,z);
    let vertical=spin(n.yz,select(.16,-.16,mirror));
    let rolled=spin(vec2f(q.x,vertical.x),-turn);
    let elevation=spin(vec2f(rolled.y,vertical.y),-.16);
    let local=vec2f(rolled.x,elevation.x);
    let tilt=spin(local.yx,0.154);
    let axis=spin(vec2f(tilt.x,elevation.y),0.208);
    let side=spin(vec2f(tilt.y,axis.y),-0.81);
    let v=vec3f(side.x,axis.x,side.y);
    let tex=textureSampleLevel(detail,smp,vec2f(.5)+local*(.163+.08*(1.-elevation.y)),0.);
    let scratch=tex.g;
    let seam=abs(v.x)-.245-1.68*v.y*v.y;
    let groove=min(min(abs(v.x),abs(v.y)),abs(seam)*inverseSqrt(1.+11.29*v.y*v.y));
    let distance=groove*84.+(tex.r-.5)*1.95;
    let sun=dot(n,vec3f(.405,-.855,.313));
    let sheen=max(0.,dot(n,vec3f(.38,-.846,.374)));
    let key=pow(max(0.,sun),1.48);
    let edge=pow(1.-z,2.);
    let warm=max(0.,q.x-q.y);
    let vein=tex.r-.51;
    let bounce=smoothstep(.15,.83,q.y)*z;
    var paintColor=vec3f(44,23,17)+vec3f(33,14,9)*z+vec3f(106,62,47)*key+vec3f(20,8,2)*q.x+vec3f(18,9,2)*bounce;
    paintColor+=vec3f(15,9,12)*max(0.,-q.y)+vec3f(23,22,18)*pow(sheen,12.);
    paintColor+=vec3f(19,16,19)*edge+vec3f(30,26,17)*edge*warm;
    paintColor*=vec3f(1.04,.98,.89)*(1.+vein*.86-scratch*.8)*(1.-.18*smoothstep(.04,.75,q.y));
    let glint=smoothstep(.61,.86,tex.b)*max(0.,sun);
    paintColor+=glint*vec3f(92,75,60);
    paintColor=mix(paintColor,vec3f(12,13,16)+paintColor*.092,1.-smoothstep(1.1,2.9,distance));
    paintColor+=vec3f(32,23,17)*smoothstep(.85,1.9,distance)*(1.-smoothstep(1.9,2.6,distance))*max(0.,sun)*tex.a;
    paintColor=mix(paintColor,vec3f(18,14,18),.86*smoothstep(.983,1.,length(q)+.004*vein));
    paintColor=mix(paintColor,vec3f(12,15,17),smoothstep(.69,.957,q.y-.035*q.x+.023*vein));
    paintColor=paintColor*mix(vec3f(.935,.95,1.),vec3f(.85,.94,.95),smoothstep(-.45,.8,q.y))+vec3f(0,0,3)*z;
    return paintColor/255.;
}

fn court(p:vec2f,under:vec3f,a:f32)->vec3f{
    let uv=(p-vec2f(980,1290))/vec2f(360,400);
    let repaired=textureSampleLevel(layer,smp,uv*vec2f(360,400)/vec2f(1760,1260),0.);
    var color=mix(under,repaired.rgb,repaired.a);
    let travel=37.*sin(a)+12.*sin(2.*a)+5.*sin(4.*a);
    let d=p-vec2f(1164.5+travel,1416.4+.033*travel);
    let damp=textureSampleLevel(detail,smp,uv*.89+.04,0.);
    let shadow=vec2f((d.x+21.)/86.,(d.y-75.)/13.);
    color*=1.-.53*exp(-dot(shadow,shadow));
    if d.y>70. {
        let line=textureSampleLevel(detail,smp,vec2f(uv.x*.049+.35,uv.y),0.).a-.5;
        let swell=sin(d.y*.41-12.*a+sin(p.x*.054+4.*a))*.85+sin(d.y*.713-17.*a+p.x*.03)*.65;
        let depth=smoothstep(80.,218.,d.y);
        let spread=(damp.a-.5)*2.6+line*(6.+depth*17.);
        let q=vec2f((d.x+1.8+spread+depth*swell)/81.,(134.-d.y+(swell+spread*.64)*depth)/65.);
        let r=length(q);
        if r<1.09 {
            let refl=leather(q,travel/84.,true);
            let wet=smoothstep(.08,.27,damp.b+line*.46);
            let opacity=(.78+.22*wet)*(.98-.23*depth)+line*.35;
            let ink=vec3f(.006,.006,.003)+refl*vec3f(.93,.8,.5);
            let retain=clamp(.19+2.6*(color.r-.23)+.09*sin(p.y*1.9),.012,.98);
            color=mix(color,ink+color*retain,saturate(opacity)*(1.-smoothstep(.958,1.043,r)));
        }
    }
    let contact=vec2f((d.x+6.)/47.,(d.y-75.)/7.);
    color=mix(color,vec3f(.025,.034,.049),.953*exp(-dot(contact,contact)));
    let q=d/vec2f(84.1,81.7);
    let radius=length(q);
    if radius<1.022 && d.y<77. {
        let silhouette=(1.-smoothstep(.99,1.011,radius+.004*(damp.r-.5)))*(1.-smoothstep(73.,77.,d.y));
        color=mix(color,leather(q,travel/84.,false),silhouette);
    }
    return color;
}

fn breeze(a:f32)->f32{
    return (.63+.36*sin(a+.7))*sin(3.*a+.46*sin(2.*a))+.23*sin(7.*a-.4)+.11*sin(11.*a);
}

fn netMotion(x:f32,y:f32,a:f32)->vec2f{
    let length=smoothstep(776.,941.,y);
    let bow=breeze(a-.19*length);
    let free=smoothstep(868.,937.,y);
    let trailing=2.8*sin(9.*a+x*.108-2.*length)+1.2*sin(13.*a+x*.061);
    return vec2f(length*(11.*bow+free*trailing),-length*bow*bow*1.35);
}

fn mooring(along:f32,a:f32)->f32{
    let phase=along*.00175;
    return 21.*sin(phase)*sin(3.*a+.6*sin(a))+4.5*sin(3.*phase)*sin(9.*a+1.3)+1.6*sin(5.*phase)*sin(15.*a+.4);
}

fn paint(uv:vec2f, seconds:f32)->vec3f{
    let a=fract(seconds/24.)*6.28318530718;
    let wide=textureDimensions(plate).x>3400u;
    let scale=select(vec2f(3319,2160),vec2f(3840,1616),wide);
    let p=uv*scale+select(vec2f(260.5,0),vec2f(0,272),wide);
    var color=textureSampleLevel(plate,smp,uv,0.).rgb;
    if p.x>980. && p.x<1340. && p.y>1290. && p.y<1690. {
        color=court(p,color,a);
    }
    if p.x>1240. && p.x<1460. && p.y>775. && p.y<956. {
        let loc=p-vec2f(1230,755);
        let delta=netMotion(p.x,p.y,a);
        let shift=netMotion(p.x-delta.x,p.y,a);
        let knot=textureSampleLevel(layer,smp,(loc-shift+vec2f(670,0))/vec2f(1760,1260),0.);
        let hole=textureSampleLevel(layer,smp,(loc+vec2f(420,0))/vec2f(1760,1260),0.);
        let backing=mix(color,hole.rgb,hole.a);
        color=mix(color,mix(backing,knot.rgb,knot.a),smoothstep(776.,792.,p.y));
    }
    var coverage=0.;
    if p.x>2120. && p.x<3270. && p.y>860. && p.y<1120. {
        let foot=1118.-76.*smoothstep(2860.,3150.,p.x);
        let stalk=smoothstep(0.,158.,foot-p.y)*smoothstep(2120.,2290.,p.x)*(1.-smoothstep(3240.,3270.,p.x))*smoothstep(860.,891.,p.y);
        let gust=breeze(a-.39-.00044*(p.x-2100.));
        let bend=stalk*(8.4*gust+2.*sin(p.x*.047+6.*a)+1.4*sin(9.*a-.018*p.x));
        let loc=p-vec2f(2080.+bend,120);
        let reeds=textureSampleLevel(layer,smp,loc/vec2f(1760,1260),0.).rgb;
        coverage=smoothstep(0.,.1,stalk);
        color=mix(color,reeds,coverage);
    }
    if p.y>550. && p.y<1310. {
        let f=textureSampleLevel(field,smp,(p-vec2f(0,550))/vec2f(3840,760),0.);
        if f.r>.001 {
            let drift=sin(3.*a+p.y*.021)*5.;
            let spray=textureSampleLevel(detail,smp,fract(vec2f((p.x+drift)*.006,p.y*.00097-2.*a/6.2831853)),0.).a;
            let lace=textureSampleLevel(detail,smp,fract(vec2f(p.x*.0024,p.y*.0004-a/6.2831853)),0.).r;
            color+=vec3f(.56,.71,1.)*f.r*(.31*(spray-.49)+.71*(lace-.49))*smoothstep(.08,.51,color.b);
        }
        if f.g>.001 {
            let wave=sin(p.y*.35+sin(p.x*.024+3.*a)-9.*a)+sin(p.y*.93+p.x*.018-13.*a)*.68;
            let surface=textureSampleLevel(plate,smp,uv+vec2f(wave*2.,wave*.58)/scale,0.).rgb;
            color=mix(color,surface,f.g*.83);
        }
        if f.b>.005 {
            let id=round(f.a*255.);
            let t=id+round(2.+5.*fract(id*.331))*a;
            let pulse=sin(t+.8*sin(2.*a+id))*.46+sin(2.*t)*.18;
            let shift=vec2f(8.*sin(t+id)+4.*cos(2.*a+id),6.*cos(t-id)+5.*sin(3.*a-id));
            if f.g<.04 && p.y<1120. {
                let loc=p-vec2f(2080,420);
                let old=textureSampleLevel(layer,smp,(loc+vec2f(0,300))/vec2f(1760,1260),0.);
                let gleam=textureSampleLevel(layer,smp,(loc+shift)/vec2f(1760,1260),0.).rgb;
                let base=textureSampleLevel(plate,smp,uv,0.).rgb;
                color+=(old.rgb-base)*f.b*old.a*(1.-coverage)+f.b*gleam*(1.+pulse);
            }else{
                color*=1.+pulse*f.b*smoothstep(.01,.19,color.r-color.b);
            }
        }
    }
    if abs(p.x-1359.8)<93. && p.y>934. && p.y<1340. {
        let u=fract(5.*a/6.2831853+.4);
        let tip=netMotion(1359.8,939.,a-u*1.25663706);
        let h=939.+tip.y+5904.*u*u;
        let dx=p.x-1359.8-tip.x+u*5.;
        let drop=vec2f(dx*.89,(p.y-h)/(.99+u*22.));
        color+=vec3f(.65,.535,.32)*exp(-dot(drop,drop))*(1.-smoothstep(1307.,1312.,p.y));
        let bead=(p-vec2f(1359.8,939.)-netMotion(1359.8,939.,a))/vec2f(1.25,2.);
        color+=vec3f(.65,.535,.32)*exp(-dot(bead,bead))*smoothstep(.87,1.,u);
        let life=saturate((u-.25)*3.2);
        let dist=length(vec2f(p.x-1358.55-tip.x,(p.y-1308.)*5.2));
        let front=dist-72.*life;
        let ring=(exp(-front*front*.15)-.75*exp(-.15*(front+3.)*(front+3.)));
        color+=vec3f(.26,.205,.135)*ring*smoothstep(0.,.04,life)*(1.-life);
    }
    if p.x>3120. && p.x<3560. && p.y>690. && p.y<1660. {
        if p.x>3376. && p.x<3487. && p.y>889. && p.y<1014. {
            let edge=smoothstep(3376.,3383.,p.x)*(1.-smoothstep(3473.,3487.,p.x));
            let drop=smoothstep(895.,993.,p.y)*(1.-smoothstep(997.,1014.,p.y));
            let opening=smoothstep(3423.,3435.,p.x);
            let billow=breeze(a-.94-.12*drop);
            let sway=3.8*billow+mix(-2.2,2.4,opening)*abs(billow)+.7*sin(6.*a+p.x*.123);
            let lift=2.4*billow*billow+1.25*sin(5.*a+p.x*.17);
            let loc=p-vec2f(3360,870);
            let moved=loc+vec2f(-sway,lift)*edge*drop;
            let back=textureSampleLevel(layer,smp,(loc+vec2f(950,0))/vec2f(1760,1260),0.);
            let cloth=textureSampleLevel(layer,smp,(moved+vec2f(1100,0))/vec2f(1760,1260),0.);
            let lit=cloth.rgb*(1.+.054*drop*edge*billow*sin(.22*p.x+2.*a));
            color=mix(mix(color,back.rgb,back.a),lit,cloth.a);
        }
        let flicker=.047*sin(7.*a+.9*sin(2.*a))+.025*sin(19.*a)+.022*sin(27.*a);
        let falloff=length((p-vec2f(3328,898))/vec2f(205,204));
        let lamp=(1.-smoothstep(.1,1.,falloff));
        let pool=(1.-smoothstep(14.,107.,abs(p.x-3331.)))*smoothstep(1145.,1195.,p.y)*(1.-smoothstep(1470.,1650.,p.y));
        color*=1.+smoothstep(.02,.24,color.r-color.b)*(lamp*flicker+pool*(flicker+.055*sin(p.y*.34-8.*a)));
    }
    if p.x<432. && p.y>1640. && p.y<1938. {
        let axis=vec2f(.9292,-.3696);
        let normal=vec2f(.3696,.9292);
        let along=max(0.,dot(vec2f(435,1702)-p,axis));
        let sway=mooring(along,a);
        let slope=mooring(along+6.,a)-sway;
        let twist=7.*min(1.,along/468.)*sin(3.*a+.6*sin(a)-.9);
        let rest=p-normal*sway+axis*twist;
        let back=textureSampleLevel(layer,smp,(p+vec2f(480,-640))/vec2f(1760,1260),0.);
        let cloth=textureSampleLevel(layer,smp,(rest+vec2f(0,-640))/vec2f(1760,1260),0.);
        let inside=step(1650.,p.y)*step(p.y,1899.);
        let held=step(1650.,rest.y)*step(rest.y,1899.);
        color=mix(color,back.rgb,back.a*inside);
        color=mix(color,cloth.rgb*(1.-.4*slope),cloth.a*held);
        for(var i=0;i<3;i++){
            let f=f32(i);
            let at=128.+106.*f;
            let u=fract(a*(2.+f)/6.2831853+.37*f);
            let fall=max(0.,u-.62);
            let lip=vec2f(435,1702)-axis*at+normal*(16.+mooring(at,a-fall*2.))+vec2f(0,1.5);
            let swell=smoothstep(0.,.62,u)*(1.-step(.62,u));
            let bead=(p-lip-vec2f(0,2.2*swell+1900.*fall*fall))/vec2f(1.1+.5*swell,1.4+.9*swell+46.*fall);
            color+=vec3f(.46,.52,.55)*exp(-dot(bead,bead))*(swell+step(.62,u)*(1.-smoothstep(.62,.8,u)));
        }
    }
    return color;
}
