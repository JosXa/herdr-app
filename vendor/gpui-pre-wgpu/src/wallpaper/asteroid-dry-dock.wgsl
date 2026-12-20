fn spin(p:vec2f,a:f32)->vec2f{
    return p*cos(a)+vec2f(-p.y,p.x)*sin(a);
}
fn spot(p:vec2f,r:f32)->f32{
    return exp2(-dot(p,p)/(r*r));
}
fn warn(p:vec2f,t:f32)->vec3f{
    let b=pow(.5+.5*cos(t),14.);
    return vec3f(1,.51,.17)*(.22+.78*b)*(.7*spot(p,2.)+.36*spot(p,5.)+.14*spot(p,13.));
}
fn cable(col:vec3f,p:vec2f,a:vec2f,b:vec2f,sag:f32,r:f32)->vec3f{
    let t=(p.x-a.x)/(b.x-a.x);
    if t<0. || t>1. {return col;}
    let d=p.y-mix(a.y,b.y,t)-sag*4.*t*(1.-t);
    let gleam=spot(vec2f(d+r*.62,0),.55)*(.67+.24*cos(p.x*1.95));
    let rope=vec3f(.047,.063,.078)+gleam*vec3f(.5,.52,.56);
    return mix(col,rope,1.-smoothstep(r-.55,r+.55,abs(d)));
}
fn sampleFreight(pos:vec2f,index:f32)->vec4f{
    let cell=vec2f(index%10.,floor(index*.1));
    return textureSampleLevel(field,smp,(cell+.5+pos/vec2f(200,128))*.1,0.);
}
fn freight(col:vec3f,pos:vec2f,t:f32,pose:f32,light:f32)->vec3f{
    if any(abs(pos)>vec2f(98.,62.)){return col;}
    let f=(pose+1.)*49.5;
    let part=mix(sampleFreight(pos,floor(f)),sampleFreight(pos,min(99.,floor(f)+1.)),fract(f));
    let roll=.48*pose;
    let yaw=.335+.144*pose;
    let lamp=vec2f(-29.*cos(yaw)+44.*sin(roll)*sin(yaw),-44.*cos(roll));
    return col*(1.-part.a)+part.rgb*light+warn(pos-lamp,t)*smoothstep(-.5,-.1,roll);
}
fn plume(p:vec2f,t:f32,burn:f32)->vec3f{
    let d=max(0.,-p.x);
    let u=d/(50.+50.*burn);
    let v=p.y/(17.+d*.135);
    let intensity=exp2(-2.2*u*u-1.6*v*v)*smoothstep(-12.,1.,-p.x);
    let flux=.95+.045*sin(d*.22+t*28.+v*3.)+.03*sin(d*.09+t*16.-v*5.);
    return intensity*flux*(.55+.45*burn)*(vec3f(.13,.4,.59)+vec3f(.32,.23,.15)*exp2(-6.*u-2.*v*v));
}
fn guide(p:vec2f,phase:f32)->vec3f{
    let b=pow(.5+.5*cos(phase),10.);
    return vec3f(1,.51,.19)*b*(.46*spot(p,5.)+.19*spot(p,14.)+.075*spot(p*vec2f(.5,1.),24.));
}
fn shuttle(c:vec3f,p:vec2f,t:f32)->vec3f{
    let x=2140.-570.*cos(t);
    let scale=.6+.00032*(x-2140.);
    let local=(p-vec2f(x,1431.+.086*(x-1250.)))/scale;
    if local.x < -245. || local.x>245. || local.y < -115. || local.y>161.{return c;}
    let lamp=vec3f(.91,.67,.4);
    let drive=.5+.5*tanh(5.*sin(t));
    let f=mix(-108.,94.,drive);
    let s=local.y-.083*local.x;
    var col=c;
    let shine=spot(vec2f((local.x-f)*.12,s-3.),8.);
    col+=lamp*shine*(.04+c.b*.46);
    col*=1.-.56*spot(vec2f(local.x*.071,s),8.);
    if local.x> -134. && local.x<144. && local.y> -93. && local.y<25.{
        let body=textureSampleLevel(layer,smp,(local+vec2f(635,494))/vec2f(860,540),0.);
        col=col*(1.-body.a)+body.rgb;
        col=freight(col,(local-vec2f(-62,-39))*2.15,t*9.,-.3,.58);
    }
    let flash=warn(local-vec2f(54,-54),t*11.);
    col+=flash*.73;
    col+=lamp*(drive*(.42*spot(local-vec2f(89,-13),4.)+.39*spot(local-vec2f(103,-18),4.)+.16*spot(local-vec2f(94,-15),12.))+(1.-drive)*.52*spot(local-vec2f(-108,-27),6.));
    if s>12.{
        let d=vec2f(local.x-f+sin(p.y*1.94)*4.,s-20.);
        let ripples=.65+.22*sin(p.y*2.7)+.13*sin(p.y*.89);
        col+=lamp*spot(d*vec2f(1.,.26),15.)*ripples*smoothstep(12.,27.,s)*(.066+c.b*.81);
    }
    if p.y>1380. && p.y<1580.{
        let rail=textureSampleLevel(detail,smp,(p-vec2f(1300,1380))*vec2f(1./1600.,1./640.),0.).r;
        col=mix(col,c,rail);
    }
    return col;
}
fn relief(q:vec2f)->vec4f{
    return textureSampleLevel(detail,smp,(vec2f(0,200)+(q-vec2f(0,1028))*.5)/vec2f(1600,640),0.);
}
fn drone(t:f32)->vec3f{
    return vec3f(800.+500.*sin(t+2.2),1395.+48.*sin(2.*t+.4)-30.*cos(t),210.+40.*sin(3.*t+1.));
}
fn inspect(c:vec3f,p:vec2f,t:f32)->vec3f{
    let l=drone(t);
    var col=c;
    let r=relief(p);
    let s=vec3f(p,r.b*510.);
    let to=l-s;
    let dist=length(to);
    let ln=to/dist;
    let n=normalize(vec3f(r.rg*2.-1.,0.)+vec3f(0,0,sqrt(max(0.,1.-dot(r.rg*2.-1.,r.rg*2.-1.)))));
    let cone=smoothstep(.42,.8,dot(-ln,normalize(vec3f(0.,.8,-.6))));
    let reach=cone/(1.+dist*dist/50000.)*smoothstep(1520.,1340.,p.x)*smoothstep(1028.,1120.,p.y);
    if reach>.004 {
        var shade=1.;
        for(var i=1;i<11;i++){
            let f=f32(i)/11.;
            let q=s+to*f*min(1.,300./dist);
            let h=relief(q.xy).b*510.;
            shade=min(shade,clamp((q.z-h)/(6.+30.*f)+1.,0.,1.));
        }
        let diffuse=max(0.,dot(n,ln));
        let glint=pow(max(0.,dot(n,normalize(ln+vec3f(0,0,1)))),48.);
        let wet=dot(c,vec3f(.3,.55,.15));
        col+=reach*shade*(vec3f(1.,.9,.76)*c*2.6*diffuse+vec3f(.85,.88,.9)*glint*(.08+wet*2.2)*(.25+.75*r.a));
    }
    let along=p.y-l.y;
    if along>0. {
        let width=8.+along*.42;
        let beam=exp2(-pow((p.x-l.x)/width,2.)*2.5)*exp2(-along/170.)*smoothstep(0.,22.,along);
        col+=vec3f(.5,.47,.42)*beam*.07;
    }
    let scale=1.05+l.z/700.;
    let d=(p-l.xy)/scale;
    let body=1.-smoothstep(4.,6.,length(d*vec2f(.45,1.25)));
    let rotor=(1.-smoothstep(1.2,2.4,length((vec2f(abs(d.x)-13.,d.y+3.))*vec2f(.3,1.))))*.55;
    col=mix(col,vec3f(.025,.03,.04),max(body,rotor*.6));
    col+=vec3f(1,.08,.04)*pow(.5+.5*sin(t*13.),30.)*(spot(d-vec2f(-9,-2),1.3)+.25*spot(d-vec2f(-9,-2),4.));
    col+=vec3f(1.,.95,.86)*(spot(d-vec2f(2,3.5),1.6)+.18*spot(d-vec2f(2,4),7.)+.05*spot(d-vec2f(2,6),22.));
    return col;
}
fn paint(uv:vec2f,seconds:f32)->vec3f{
    let size=vec2f(textureDimensions(plate));
    var col=textureSampleLevel(plate,smp,uv,0.).rgb;
    let pixel=uv*size;
    let p=select((pixel-vec2f(-237.4,247.8))/.91111,pixel,size.x>3500.);
    let t=seconds*.261799388;
    if p.x<1520. && p.y>1028. && distance(p,drone(t).xy)<640.{
        col=inspect(col,p,t);
    }
    if p.y>1145. && p.y<1360. && p.x>960. && p.x<2850.{
        let phase=3.*t;
        col+=guide(p-vec2f(1094,1240),phase)+guide(p-vec2f(1416,1276),phase-.73)+guide(p-vec2f(1603,1289),phase-1.23);
        col+=guide(p-vec2f(2077,1283),phase-2.27)+guide(p-vec2f(2517,1261),phase-3.24)+guide(p-vec2f(2703,1234),phase-3.73);
    }
    if p.y>1360. && p.y<1720. && p.x>1370. && p.x<3000.{
        col=shuttle(col,p,t);
    }
    if p.x>790. && p.x<1050. && p.y>547. && p.y<754.{
        let q=spin(p-vec2f(917.+61.*sin(t+.7),660.+26.*cos(t+.2)),.32*sin(t-1.));
        if all(abs(q)<vec2f(39.)){
            let stone=textureSampleLevel(layer,smp,(vec2f(440,440)+q)/vec2f(860,540),0.);
            col=col*(1.-stone.a)+stone.rgb*(.96+.12*sin(t+.7));
        }
    }
    if p.x>3068. && p.x<3152. && p.y>719. && p.y<923.{
        let drop=33.*(1.-cos(t+.4));
        let q=p-vec2f(3070,720);
        if q.y<25.+drop && q.x>26. && q.x<69. {
            let wire=textureSampleLevel(layer,smp,(vec2f(300,400)+vec2f(q.x,56.+q.y*.38))/vec2f(860,540),0.);
            let d=min(min(abs(q.x-30.5),abs(q.x-62.5)),abs(q.x-45.5)-1.5);
            col=mix(col,wire.rgb,1.-smoothstep(1.7,3.8,d));
        }
        let h=q-vec2f(0,drop);
        if all(h>vec2f(.5)) && all(h<vec2f(79.5,129.5)){
            let load=textureSampleLevel(layer,smp,(vec2f(0,400)+h)/vec2f(860,540),0.);
            col=col*(1.-load.a)+load.rgb;
        }
    }
    if p.x>2730. && p.x<3000. && p.y>926. && p.y<1130.{
        let q=spin(p-vec2f(2870.+25.*sin(t-.6),1030.+13.*cos(t)),.17*sin(t+.3));
        if all(abs(q)<vec2f(79,59)){
            let rock=textureSampleLevel(layer,smp,(vec2f(180,460)+q)/vec2f(860,540),0.);
            col=col*(1.-rock.a)+rock.rgb;
        }
    }
    if p.x<725. || p.x>2820. || p.y<540. || p.y>1070.{return col;}
    let yaw=.036*sin(t-.76);
    let origin=vec2f(2250.+108.*sin(t),858.-32.*sin(t+.75));
    let tug=spin(p-origin,-yaw)+vec2f(410,238);
    let burn=.5+.5*cos(t+.7);
    if tug.x > -235. && tug.x<69. && tug.y>95. && tug.y<454.{
        col+=plume(tug-vec2f(18,248),t,burn)+plume(tug-vec2f(46,307),t+.6,burn);
    }
    let tow=origin+spin(vec2f(-363,40),yaw);
    let a=vec2f(1466.+106.*sin(t-.088),921.-30.*sin(t+.33));
    let b=vec2f(1225.+104.*sin(t-.156),924.-29.*sin(t-.07));
    let c=vec2f(960.+101.*sin(t-.24),913.-28.*sin(t-.54));
    let aa=-.055+.066*sin(t-1.3);
    let ab=.057*sin(t+.2);
    let ac=.035+.071*sin(t-.42);
    let split=tow+spin(vec2f(-73,11),yaw);
    col=cable(col,p,a+spin(vec2f(70,0),aa),split,12.+6.*sin(t-.6),1.85);
    col=cable(col,p,split,tow+spin(vec2f(18,-12),yaw),.4,1.05);
    col=cable(col,p,split,tow+spin(vec2f(48,-1),yaw),1.1,1.32);
    col=cable(col,p,b+spin(vec2f(68,0),ab),a-spin(vec2f(70,0),aa),3.7+2.9*sin(t-.9),1.36);
    col=cable(col,p,c+spin(vec2f(65,0),ac),b-spin(vec2f(68,0),ab),6.2+3.9*sin(t-1.4),1.12);
    col=freight(col,spin(p-a,-aa),t*7.,sin(t+.05),1.1);
    col=freight(col,spin(p-b,-ab)/.96,t*6.+1.8,.72*sin(t*2.-.72),.91);
    col=freight(col,spin(p-c,-ac)/.94,t*5.+4.4,.85*sin(t-2.),.78);
    if all(tug>vec2f(.5)) && all(tug<vec2f(859,379)){
        let hull=textureSampleLevel(layer,smp,tug/vec2f(860,540),0.);
        col=col*(1.-hull.a)+hull.rgb;
        col+=warn(tug-vec2f(142,301),t*5.)*.64+warn(tug-vec2f(808,224),t*4.+1.5)*.51;
        col+=vec3f(.11,.055,.013)*spot((tug-vec2f(705,145))*vec2f(.42,1),12.)*(.54+.43*sin(t*2.));
        col+=vec3f(.11,.28,.43)*burn*(spot(tug-vec2f(14,248),24.)+spot(tug-vec2f(41,307),23.))*hull.a;
    }
    return col;
}
