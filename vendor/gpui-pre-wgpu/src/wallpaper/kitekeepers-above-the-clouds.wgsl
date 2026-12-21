fn yarn(x:f32,y:f32)->vec4f {
    return textureSampleLevel(layer,smp,(vec2f(x,y)+.5)/vec2f(1024,1280),0);
}

fn unpackLine(a:vec4f)->f32 {
    return dot(a.xy,vec2f(256,1))*(255./64.);
}

fn vertex(q:vec2i)->vec3f {
    let a=textureLoad(field,q,0);
    let f=round(a.b*255.);
    return vec3f(round(a.xy*255.)-128.+vec2f(floor(f/16.)/16.,fract(f/16.)),a.a);
}

fn surface(p:vec2f,index:u32,face:u32)->vec3f {
    let cell=vec2f(f32(index%12u),f32(index/12u+12u*face));
    let q=cell*vec2f(184,104)+(p+80.)*.2;
    let i=vec2i(q);
    let f=fract(q);
    return mix(mix(vertex(i),vertex(i+vec2i(1,0)),f.x),mix(vertex(i+vec2i(0,1)),vertex(i+vec2i(1,1)),f.x),f.y);
}

fn sheet(p:vec2f,clock:f32,face:u32)->vec4f {
    let a=u32(clock)%144u;
    let delta=mix(surface(p,a,face),surface(p,(a+1u)%144u,face),fract(clock));
    let uv=p+delta.xy+.5;
    if uv.y>398. || uv.x>727. {return vec4f(0.);}
    let ink=textureSampleLevel(layer,smp,uv/vec2f(1024,1280),0);
    let light=.987+.282*(delta.z-.645);
    let sky=vec3f(.119,.201,.322);
    let paper=select(sky+(ink.rgb-sky)*light, mix(sky,ink.rgb,.62),face==1u);
    return vec4f(paper,ink.a);
}

fn stream(bg:vec3f,p:vec2f,t:f32,frame:f32,id:f32)->vec3f {
    let extent=830.-114.*id;
    let x=p.x-310.;
    if x<0. || x>=extent {return bg;}
    let k=floor(frame);
    let row=600.+300.*id;
    let data=mix(yarn(x,row+k),yarn(x,row+select(k+1.,0.,k>=287.)),fract(frame));
    let w=data.b*85.;
    let dy=p.y-unpackLine(data);
    let edge=.5*w-abs(dy);
    if edge< -1. {return bg;}
    let v=dy/max(w,1.)+.5;
    let tex=yarn(x,460.+64.*id+clamp(v,0.,1.)*63.).rgb;
    let glint=pow(.5+.5*cos(.021*x-4.*t+id*3.),4.);
    let silk=tex*(.86+.30*data.a);
    let hem=vec3f(.096,.092,.088)*(.53+glint)*(1.-smoothstep(.2,1.55,edge));
    let fade=(1.-smoothstep(extent-116.,extent,x))*smoothstep(0.,5.,x);
    let shade=.76+.24*smoothstep(12.,97.,x);
    return mix(bg,bg+(silk+hem-bg)*shade,smoothstep(-1.1,1.1,edge)*fade);
}

fn wind(p:vec2f,t:f32,m:vec4f)->vec2f {
    var d=vec2f(0.);
    if m.r>0. {
        let depth=smoothstep(1180.,1860.,p.y);
        let wave=t+.0058*p.y-.0011*p.x;
        d+=m.r*vec2f((9.+35.*depth)*sin(wave)+5.*sin(2.*t-.008*p.x), (1.7+6.*depth)*cos(wave-.004*p.x));
    }
    if m.g>0. && p.y>830. && p.y<1175. {
        let billow=sin(.028*p.x-5.*t)+.56*sin(.062*p.x-8.*t)+.8*sin(t*3.-.01*p.x);
        d+=m.g*vec2f(3.7*billow,1.3*billow);
    } else if m.g>0. && p.y>=1175. {
        let sway=(2.6*sin(.026*p.x+.016*p.y-6.*t)+1.2*sin(.051*p.x-9.*t)+1.6*sin(3.*t-.007*p.x));
        d+=m.g*vec2f(sway,.31*sway);
    }
    if p.y>1490. && p.x<640. {
        let bell=(1.-smoothstep(100.,235.,length((p-vec2f(165,1685))*vec2f(1.13,.97))))*smoothstep(1490.,1610.,p.y);
        let cluster=1.-smoothstep(87.,177.,length((p-vec2f(419,1794))*vec2f(.8,1.)));
        let bend=bell*(9.*sin(t*3.-.012*p.x)+4.*sin(7.*t+.016*p.y))+cluster*(6.*sin(t*4.-.014*p.x)+3.*sin(6.*t+.014*p.y));
        d+=(1.-m.a)*vec2f(bend,.36*bend);
    }
    if p.y>1540. && p.x>3300. {
        let a=1.-smoothstep(62.,135.,length((p-vec2f(3706,1684))*vec2f(1.15,.84)));
        let b=1.-smoothstep(59.,127.,length((p-vec2f(3612,1765))*vec2f(1.1,.94)));
        let c=1.-smoothstep(48.,88.,length(p-vec2f(3452,1976)));
        let gust=sin(t*3.-1.)+.46*sin(t*7.-.008*p.y);
        let bend=a*9.*gust+b*6.*(gust+.38*cos(t*5.))+c*5.*sin(4.*t);
        d+=(1.-m.a)*vec2f(bend,.16*bend);
    }
    return d;
}

fn wool(q:vec2f)->vec3f {
    return textureSampleLevel(layer,smp,(vec2f(760.,0.)+fract(q)*255.+.5)/vec2f(1024,1280),0).rgb;
}

fn smoke(p:vec2f,cycle:f32)->f32 {
    let t=cycle*6.28318530718;
    let rel=p-vec2f(1015.,970.);
    let travel=max(0.,.79*rel.x-.61*rel.y);
    let r=travel/430.;
    let q=vec2f(r*1.6-cycle*3.,.004*rel.y+.078*sin(2.*t-6.*r));
    let turbulence=wool(q);
    let stream=wool(q*2.+turbulence.rg*.18-vec2f(cycle,0.));
    let width=10.+.157*travel;
    let curve=rel.y+13.+travel*(.86-.48*r)+width*(.32*sin(t*3.-11.*r)+.26*sin(5.*t-20.*r)+.91*(turbulence.g-.5));
    let crosswind=(rel.x-5.-travel*.52)/19.;
    let d=mix(crosswind,curve/width,smoothstep(0.,67.,travel));
    let wisps=smoothstep(.22,.91,.47*turbulence.r+.34*stream.b+.19*stream.g);
    let opacity=(.16+.42*wisps)*(1.-smoothstep(.17,1.,r));
    return opacity*exp(-1.28*d*d)*smoothstep(-2.,15.,-rel.y)*(1.-smoothstep(185.,255.,-rel.y))*smoothstep(-57.,-25.,rel.x);
}

fn cat(p:vec2f,frame:f32)->f32 {
    let cell=vec2f(frame-24.*floor(frame/24.),floor(frame/24.));
    return textureSampleLevel(detail,smp,(cell*vec2f(128,90)+p)/vec2f(3840,2160),0).b;
}

fn starData(n:u32)->vec4f {
    return round(textureLoad(field,vec2i(i32(n%2208u),2957+i32(n/2208u)),0)*255.);
}

fn migration(p:vec2f,clock:f32)->f32 {
    let cell=vec2u(p/16.);
    let group=vec4u(starData(u32(clock)*3200u+cell.x+cell.y*80u));
    let first=1024000u+2u*(group.x+256u*group.y+65536u*group.z);
    var radiance=0.;
    for (var k=0u;k<group.w;k++) {
        let loc=starData(first+2u*k);
        let motion=starData(first+2u*k+1u);
        let d=p-(loc.xz+256.*loc.yw)/32.-fract(clock)*(motion.xy-128.)*.2;
        let r=dot(d,d);
        if r<36. {
            let glow=mix(motion.z,motion.w,fract(clock))/255.;
            radiance+=glow*(exp(-r/(1.+2.1*glow))+.095*exp(-.094*r));
        }
    }
    return radiance*inverseSqrt(1.+1.15*radiance*radiance);
}

fn winch(p:vec2f,cycle:f32,col:vec3f)->vec3f {
    let angle=(yarn(cycle*288.,1190.).r*255.-128.)/(16.*29.);
    let hub=vec2f(1549.5,1331.);
    let radius=vec2f(13.3,36.);
    let arm=(p-hub)/radius;
    let r=length(arm);
    let atlas=p-vec2f(1150.5,96.5);
    let rest=yarn(atlas.x,atlas.y);
    if r<.93 {
        let rot=mat2x2f(cos(angle),-sin(angle),sin(angle),cos(angle));
        let at=atlas+radius*(rot*arm-arm);
        let mask=smoothstep(.35,.52,r)*(1.-smoothstep(.79,.93,r))*rest.a;
        return col+mask*(yarn(at.x,at.y).rgb-rest.rgb);
    }
    let v=(p.y-1333.+.017*(p.x-1572.))/29.;
    if abs(v)>=.96 {return col;}
    let theta=asin(v);
    let axial=p.x-1571.+12.*(1.-cos(theta));
    if axial<0. || axial>63. {return col;}
    let source=theta-angle;
    let at=atlas+vec2f(12.*(cos(source)-cos(theta)),29.*(sin(source)-v));
    let mask=smoothstep(0.,3.,min(axial,63.-axial))*(1.-smoothstep(.79,.96,abs(v)));
    return col+.9*mask*(yarn(at.x,at.y).rgb-rest.rgb);
}

fn paint(uv:vec2f,seconds:f32)->vec3f {
    let cycle=fract(seconds/24.);
    let t=cycle*6.28318530718;
    let wide=textureDimensions(plate).x==3840u;
    let size=select(vec2f(3319,2160),vec2f(3840,1616),wide);
    let p=uv*size+select(vec2f(260.5,0),vec2f(0,272),wide);
    let m=textureSampleLevel(detail,smp,p/vec2f(3840,2160),0);
    let taper=smoothstep(vec2f(0.),vec2f(72.),min(uv,1.-uv)*size);
    var col=textureSampleLevel(plate,smp,uv-taper*wind(p,t,m)/size,0).rgb;
    if p.y>1100. && m.b>0. {
        let fire=.61*sin(t*4.)+.24*sin(t*9.+p.x*.02)+.15*sin(t*17.);
        col+=vec3f(.129,.089,.044)*m.b*fire;
        if p.x>1329. && p.x<1419. && p.y>1239. && p.y<1311. && cycle>.16 && cycle<.78 {
            let frame=cycle*288.;
            let at=p-vec2f(1320.,1238.);
            let shadow=mix(cat(at,floor(frame)),cat(at,floor(frame)+1.),fract(frame));
            let pane=smoothstep(.28,.65,col.r)*smoothstep(.18,.63,m.b);
            col=mix(col,vec3f(.185,.144,.151)+.104*col,shadow*pane*.96);
        }
    }
    if p.x>958. && p.x<1560. && p.y>713. && p.y<971. {
        let behind=select(1.,1.-m.a,p.y>830.);
        col=mix(col,vec3f(.532,.574,.66),smoke(p,cycle)*behind);
    }
    if m.a>0. && p.y<800. {
        col+=vec3f(.092,.099,.119)*m.a*sin(t*5.+p.x*.21+p.y*.13);
    }
    let night=cycle*24.-3.;
    if night>0. && night<16. && p.x>=1088. && p.x<2368. && p.y>=272. && p.y<912. {
        let fade=smoothstep(0.,1.,night)*smoothstep(0.,1.,16.-night);
        let stars=migration(p-vec2f(1088.,272.),night*20.);
        if m.g>0. && p.y<775. {
            let sky=clamp(p-vec2f(1150.,312.),vec2f(.5),vec2f(1059.5,460.5));
            let cleaned=textureSampleLevel(field,smp,(sky+vec2f(0.,2496.))/vec2f(textureDimensions(field)),0).rgb;
            col=mix(col,cleaned,fade*m.g);
        }
        col+=fade*vec3f(1.,1.,.966)*stars;
    }
    if p.x>1534. && p.x<1636. && p.y>1294. && p.y<1368. {
        return winch(p,cycle,col);
    }
    if p.x<1647. || p.x>3400. || p.y<480. || p.y>1330. {return col;}
    let lift=39.*sin(t*2.)+13.*sin(t*3.+1.2)+8.*sin(t-.7);
    let shift=vec2f(.53*lift+7.*sin(t*3.-.4),lift);
    let knot=vec2f(2444.,882.)+shift;
    if p.x>1647. && p.x<knot.x+1. {
        let u=saturate((p.x-1648.)/(knot.x-1648.));
        let y=800.+unpackLine(yarn(796.*u,450.))+u*(shift.y-2.4)+(2.4*sin(3.*t-5.*u)-.12*lift)*sin(u*3.14159265);
        let d=abs(p.y-y)*inverseSqrt(1.+.06+1.56*u*u*u*u);
        if d<30. {
            let a=(u-.11-.035*sin(t*3.))*36.;
            let b=(u-.758-.052*sin(t*2.-.65))*19.;
            let spec=exp(-a*a)+exp(-b*b);
            col+=vec3f(.11,.092,.068)*spec*exp(-.009*d*d);
            let aa=max(1.,size.x/scene.bounds.z);
            col=mix(col,vec3f(.85,.843,.83)+spec*.43,.69/aa*exp(-1.84*d*d/(aa*aa)));
        }
    }
    let q=p-shift-vec2f(2150.,500.);
    if q.x>308. && q.x<1142. && q.y>245. && q.y<598. {
        let follow=smoothstep(0.,330.,q.x-310.);
        let tail=q+follow*vec2f(7.*sin(t*3.-q.x*.009),lift*.62);
        col=stream(col,tail,t,cycle*288.,1.);
        col=stream(col,tail,t,cycle*288.,0.);
    }
    if q.x> -56. && q.x<809. && q.y>10. && q.y<406. {
        let front=sheet(q,cycle*144.,0u);
        let back=sheet(q,cycle*144.,1u);
        col=mix(col,back.rgb,back.a);
        col=mix(col,front.rgb,front.a);
        let lamp=(q-vec2f(356.,243.))/vec2f(90.,91.);
        col+=vec3f(.014,.013,.012)*exp(-dot(lamp,lamp))*(sin(3.*t)-.62)*front.a;
    }
    return col;
}
