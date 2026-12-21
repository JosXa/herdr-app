fn spin(p:vec2f,a:f32)->vec2f{
    return p*cos(a)+vec2f(-p.y,p.x)*sin(a);
}
fn pool(p:vec2f)->vec4f{
    return textureSampleLevel(detail,smp,fract(p/1024.),0.);
}
fn tile(p:vec2f)->vec4f{
    return textureSampleLevel(layer,smp,p/vec2f(1150.,1180.),0.);
}
fn paddle(p:vec2f,t:f32)->vec4f{
    let axis=vec2f(-.89442719,.4472136);
    let across=axis.yx*vec2f(1.,-1.);
    let root=vec2f(760.,110.);
    let d=p-root;
    let frame=vec2f(dot(d,axis),dot(d,across));
    let shoulder=vec2f(99.,120.);
    let reach=frame-shoulder;
    let swing=.31*sin(t)+.037*sin(2.*t-.45);
    let arm=spin(reach,-swing);
    let bend=smoothstep(80.,490.,arm.x);
    let foreshorten=cos(.49*sin(t+1.15));
    let s=99.+arm.x/mix(1.,foreshorten,smoothstep(15.,390.,arm.x));
    if s<51. || s>592. {return vec4f(0.);}
    let v=120.+arm.y+56.*bend*cos(t+.13);
    let bounds=tile(vec2f(2.*(s-40.)+.5,1112.5));
    let edges=bounds.rg*255.+bounds.ba;
    let width=max(.1,(edges.y-edges.x)*.5);
    let mid=(edges.x+edges.y)*.5;
    let twist=smoothstep(100.,495.,s);
    let angle=(.66+.98*sin(t+1.29-.55*twist))*smoothstep(102.,325.,s)*(.87+.25*twist);
    let thickness=.30+.42*(1.-smoothstep(115.,470.,s));
    let a=cos(angle);
    let b=-thickness*sin(angle);
    let radius=sqrt(a*a+b*b);
    let y=(v-mid)/(radius*width);
    let opacity=1.-smoothstep(-.75,.75,abs(v-mid)-radius*width);
    if opacity<=0. {return vec4f(0.);}
    let z=sqrt(max(0.,1.-y*y));
    let local=vec2f(a*y-b*z,b*y+a*z)/radius;
    let coord=mid+local.x*max(.1,width-1.6);
    let point=root+s*axis+coord*across;
    var paintColor=tile(point+vec2f(165.,540.)).rgb;
    let normal=normalize(spin(vec2f(local.x,local.y/thickness),angle));
    let shade=clamp(.94+.2*normal.y-.24*normal.x,.55,1.1);
    let under=tile(root+axis*s+across*(mid+width*(.23-.67*local.x))+vec2f(165.,540.)).rgb;
    let underside=under*vec3f(.56,.66,.7);
    paintColor=mix(paintColor,underside,smoothstep(-.09,.16,-local.y));
    paintColor*=mix(1.,shade,smoothstep(100.,275.,s)*(.52+.48*sin(angle)));
    paintColor+=vec3f(.05,.08,.08)*pow(max(0.,-normal.x),6.)*smoothstep(130.,310.,s);
    return vec4f(paintColor,opacity);
}
fn turtle(bg:vec3f,pos:vec2f,t:f32,light:f32)->vec3f{
    let stroke=3.*t+.17*sin(t)-2.84;
    let ease=smoothstep(75.,459.,pos.x);
    var p=pos-ease*(vec2f(15.*sin(stroke-.84)+7.*sin(t),9.*cos(stroke-.43)+5.*sin(2.*t))+
        vec2f(0.,(pos.x-553.)*.018*sin(stroke+.47)));
    if p.x<295. {
        let upper=(1.-smoothstep(80.,275.,p.x))*(1.-smoothstep(84.,143.,p.y));
        let lower=(1.-smoothstep(82.,220.,p.x))*smoothstep(220.,292.,p.y)*smoothstep(68.,110.,p.x);
        p+=upper*vec2f(6.*cos(stroke),15.*sin(stroke+.84))+lower*vec2f(4.*sin(4.*t),9.*cos(stroke-.86));
    }
    if p.x>846.{
        let neck=vec2f(849.,208.);
        p=neck+spin(p-neck,.043*sin(2.*t-1.6)*smoothstep(846.,1000.,p.x));
    }
    let pivot=vec2f(849.,303.);
    let rear=pivot+spin(p-pivot,.295*sin(stroke-.6)*smoothstep(295.,461.,p.y));
    var result=bg;
    if all(rear>vec2f(745.,259.)) && all(rear<vec2f(977.,560.)){
        let fin=tile(rear+vec2f(-740.,350.));
        result=mix(result,fin.rgb*(1.+.094*sin(stroke)),fin.a);
    }
    if all(p>vec2f(2.)) && all(p<vec2f(1148.,721.)){
        let eye=vec2f(1021.,95.);
        let iris=spin(p-eye,-.41);
        let blink=smoothstep(.979,.999,cos(2.*t-1.82+.31*sin(t)));
        let lid=blink*(1.-smoothstep(.72,1.22,length(iris/vec2f(18.,15.))));
        let eyeWarp=sign(iris.y)*min(10.,abs(iris.y)*6.)*lid;
        let body=tile(vec2f(p.x,min(p.y,585.))+spin(vec2f(0.,eyeWarp),.41));
        let caustic=pool(p*vec2f(2.2,4.1)+vec2f(135.*sin(t*3.),91.*cos(t*2.))).b;
        var skin=body.rgb*(light+.31*(caustic-.5));
        let arm=paddle(p,stroke);
        let shadow=paddle(p-vec2f(-16.,22.),stroke);
        skin*=1.-.19*shadow.a;
        result=mix(result,skin,body.a);
        result=mix(result,arm.rgb*(light+.22*(caustic-.5)),arm.a);
    }
    return result;
}
fn silhouette(q:vec2f,stroke:f32)->f32{
    if any(q<vec2f(2.)) || any(q>vec2f(1148.,600.)) {return 0.;}
    return max(tile(q).a,paddle(q,stroke).a);
}
fn umbra(p:vec2f,t:f32)->f32{
    let stroke=3.*t+.17*sin(t)-2.84;
    let sway=vec2f(15.*sin(stroke-.84)+7.*sin(t),9.*cos(stroke-.43)+5.*sin(2.*t));
    let toward=normalize(vec2f(2080.,-80.)-p);
    let across=vec2f(-toward.y,toward.x);
    let jitter=pool(p*1.7).b-.5;
    var shade=0.;
    var total=0.;
    for(var i=1;i<=14;i++){
        let f=f32(i);
        let d=f*f*2.6+8.*f;
        let w=exp(-d/430.);
        let q=p+toward*d+across*jitter*d*.16-vec2f(600.,950.)-.8*sway;
        shade+=w*silhouette(q,stroke);
        total+=w;
    }
    return clamp(1.7*shade/total,0.,1.);
}
fn cover(p:vec2f,t:f32)->f32{
    let a=fract(t/3.14159265359);
    let b=fract(a+.5);
    let wind=vec2f(-31.,4.);
    let na=pool(p*.62+wind*a+vec2f(131.,77.)).b;
    let nb=pool(p*.62+wind*b+vec2f(502.,611.)).b;
    let n=mix(na,nb,abs(2.*a-1.));
    return n+.13*sin(2.*t-.7)+.035*sin(4.*t+1.3);
}
fn breath(t:f32,nostril:vec2f)->vec2f{
    let stroke=3.*t+.17*sin(t)-2.84;
    return nostril+vec2f(15.*sin(stroke-.84)+7.*sin(t),9.*cos(stroke-.43)+5.*sin(2.*t)+(nostril.x-1153.)*.018*sin(stroke+.47));
}
fn bubbles(p:vec2f,t:f32,bg:vec3f,glow:f32)->vec3f{
    var color=bg;
    let surface=989.;
    for(var i=0;i<7;i++){
        let f=f32(i);
        let cycle=fract(3.*t/6.28318530718-.05*f-.1);
        let life=cycle/.34;
        let release=t-cycle*2.09439510239;
        let start=breath(release,vec2f(1688.,1047.))+vec2f(3.*sin(7.*f),0.);
        let rise=start.y-surface;
        let size=2.1+.8*f32(i%3);
        if life<1.{
            let lift=pow(life,1.35);
            let center=start+vec2f((5.+f)*sin(7.*life+f)*life+9.*lift,-rise*lift);
            let r=size*(1.+.35*life);
            let d=(p-center)/vec2f(r,r*(.92+.08*sin(30.*life+f)));
            let k=length(d);
            let rim=smoothstep(.6,.93,k)*(1.-smoothstep(.93,1.18,k));
            let spec=1.-smoothstep(0.,.36,length(d-vec2f(-.32,-.4)));
            let body=1.-smoothstep(.85,1.1,k);
            color=color*(1.-.12*body)+(.5*rim+.75*spec)*vec3f(.43,.62,.66)*glow*smoothstep(0.,.06,life);
        } else if life<1.55{
            let age=(life-1.)/.55;
            let center=start+vec2f((5.+f)*sin(7.+f)+9.,-rise);
            let d=(p-center)/vec2f(1.,.28);
            let front=length(d)-(size+30.*sqrt(age));
            let ring=1.-smoothstep(.5,2.6,abs(front));
            let pop=1.-smoothstep(0.,size*1.6,length(d));
            color+=(.32*ring+.5*pop*(1.-smoothstep(0.,.25,age)))*(1.-age)*vec3f(.42,.62,.64)*glow;
        }
    }
    return color;
}
fn fan(d:vec2f,span:vec2f,phase:f32)->vec2f{
    let bend=1.-smoothstep(.15,1.,length(d/span));
    return bend*vec2f(6.*sin(phase+.006*d.y)+2.5*cos(.013*d.x-phase),4.3*cos(phase+.008*d.x));
}
fn shower(p:vec2f,t:f32)->f32{
    let cellSize=vec2f(178.,68.);
    let coords=p+vec2f(41.,24.);
    let cell=floor(coords/cellSize);
    let seed=fract(dot(cell,vec2f(.4197,.7619)));
    let time=fract((8.+floor(7.*seed))*t/6.28318530718+seed);
    let center=cellSize*(cell+.5)+vec2f(22.*sin(86.*seed),10.*cos(154.*seed));
    let axis=(center.x-2050.)*.00034;
    let d=spin(coords-center,axis);
    let r=length(d*vec2f(1.,4.7));
    let front=r-(5.+51.*time);
    let rim=(1.-smoothstep(.4,3.8,abs(front)))+.37*(1.-smoothstep(.5,3.,abs(front+11.)));
    let arc=smoothstep(.04,.31,abs(d.y)/(r+.01)+.09*sin(d.x*.16+seed*37.));
    return rim*arc*smoothstep(0.,.068,time)*(1.-smoothstep(.21,.89,time))*(.48+.52*seed);
}
fn shoal(p:vec2f,t:f32,bg:vec3f)->vec3f{
    let centers=array<vec2f,9>(vec2f(554.,1018.),vec2f(228.,1158.),vec2f(254.,1251.),vec2f(3756.,1012.),vec2f(653.,1369.),vec2f(719.,1315.),vec2f(743.,1360.),vec2f(690.,1420.),vec2f(791.,1405.));
    var color=bg;
    let start=select(0,4,p.y>1309.);
    let end=select(4,9,p.y>1257.);
    for(var i=start;i<end;i++){
        let d=p-centers[i];
        if all(abs(d)<vec2f(122.,58.)){
            let f=f32(i);
            let phase=3.*t-.45*f;
            let waver=sin(phase+.7*sin(phase)+.33*sin(t+f));
            let drift=vec2f(34.*waver+9.*cos(2.*t+f),8.*sin(phase+.4)+4.*cos(5.*t+f));
            let swim=spin(d-drift,.128*cos(phase)+.046*sin(8.*t+f));
            let tail=smoothstep(0.,select(33.,21.,i>4),select(-swim.x,swim.x,i==3));
            let beat=sin((28.+f)*t+f+1.4*sin(phase));
            let q=swim+tail*vec2f(swim.x*.22*beat*beat,3.4*beat);
            if all(abs(q)<vec2f(58.,28.)){
                let fish=tile(vec2f(60.+120.*f,1150.)+q);
                color=mix(color,fish.rgb*(1.+.092*sin(phase)),fish.a);
            }
        }
    }
    return color;
}
fn paint(uv:vec2f,seconds:f32)->vec3f{
    let t=fract(seconds/24.)*6.28318530718;
    let wide=textureDimensions(plate).x>3500u;
    let size=select(vec2f(3024.*3840./3499.,2160.),vec2f(3840.,1616.),wide);
    let origin=select(vec2f(237.*3840./3499.,0.),vec2f(0.,272.),wide);
    let p=uv*size+origin;
    let masks=textureSampleLevel(field,smp,p/vec2f(3840.,2160.),0.);
    let boat=masks.r;
    let water=masks.g;
    let sky=masks.b;
    let x=p.x-2030.;
    let y=p.y-709.;
    let bob=6.9*sin(5.*t)+2.5*sin(9.*t+.45);
    let roll=.013*sin(5.*t+1.1)+.004*cos(8.*t);
    let moon=1.-.66*smoothstep(.52,.6,cover(vec2f(2238.,135.),t));
    var lookup=p-boat*(vec2f(-y,x)*roll+vec2f(3.8*cos(5.*t),bob));
    if p.x<1000. && p.y>385.{
        lookup+=fan(p-vec2f(492.,789.),vec2f(226.,307.),3.*t+.48);
        lookup+=fan(p-vec2f(525.,1162.),vec2f(147.,166.),4.*t+.94);
        lookup+=fan(p-vec2f(711.,1568.),vec2f(239.,145.),2.*t+.36);
    }
    if p.x>2550. && p.y>465.{
        lookup+=fan(p-vec2f(3195.,696.),vec2f(187.,172.),4.*t-.5);
        lookup+=fan(p-vec2f(3030.,988.),vec2f(379.,226.),3.*t);
        lookup+=fan(p-vec2f(3464.,962.),vec2f(280.,204.),3.*t+.96);
        lookup+=fan(p-vec2f(2893.,1493.),vec2f(244.,219.),4.*t+1.45);
    }
    if all(abs(lookup-vec2f(2281.,573.))<vec2f(48.,41.)){
        let tie=lookup-vec2f(2297.,566.);
        let tuft=1.-smoothstep(.42,1.,length((tie-vec2f(-16.,6.))/vec2f(38.,30.)));
        let gust=.215*sin(9.*t-.055*tie.x)+.103*sin(16.*t-.08*tie.x);
        lookup+=tuft*(spin(tie,gust)-tie);
    }
    let sail=clamp(1.-length((lookup-vec2f(1952.,484.))/vec2f(94.,167.)),0.,1.);
    lookup+=vec2f(5.5,2.4)*sail*(sin(7.*t+y*.015)+.4*sin(11.*t));
    let lamp=1.-smoothstep(32.,63.,length(lookup-vec2f(2495.,586.)));
    lookup.x+=lamp*(lookup.y-539.)*.078*sin(8.*t+.4);
    var gleam=0.;
    if water>.001{
        let wave=pool(p*vec2f(1.25,4.8)+vec2f(1024.*fract(2.*t/6.2831853),40.*sin(4.*t))).ba-.5;
        let ripple=wave.x+.29*sin(.064*y+.014*x-8.*t);
        lookup+=water*(1.-.92*boat)*vec2f(15.*wave.y,9.*ripple);
        gleam=water*(1.-.78*boat)*ripple;
    }
    var color=textureSampleLevel(plate,smp,(lookup-origin)/size,0.).rgb;
    color*=1.+.56*gleam*(.45+.55*moon);
    let lunar=length(p-vec2f(2238.,135.));
    if lunar<270.{
        let a=fract(t/3.14159265359);
        let b=fract(a+.5);
        let drift=vec2f(50.,-6.5);
        let src=mix(textureSampleLevel(plate,smp,(p+vec2f(170.,70.)-drift*a-origin)/size,0.).rgb,textureSampleLevel(plate,smp,(p+vec2f(170.,70.)-drift*b-origin)/size,0.).rgb,abs(2.*a-1.));
        let halo=1.-smoothstep(150.,270.,lunar);
        let back=1.-smoothstep(45.,200.,lunar);
        let c=smoothstep(.5,.6,cover(p,t)+1.4*(dot(src,vec3f(.3,.5,.2))-.22))*halo;
        let fill=src*(1.+1.3*back)+vec3f(.3,.38,.42)*back*(1.-abs(2.*c-1.));
        color*=1.-.3*(1.-moon)*(1.-smoothstep(60.,240.,lunar))*(1.-c);
        color=mix(color,fill,c);
    }
    let flame=.14*sin(9.*t)+.07*sin(16.*t+.5)+.095*cos(5.*t);
    color+=vec3f(1.,.61,.26)*flame*(.78*exp(-length(lookup-vec2f(2495.,586.))*.015)+max(0.,color.r-color.b)*water);
    if sky>.001{
        let rain=pool(vec2f(p.x-.00022*x*(p.y-661.)+.035*y,p.y-1024.*25.*fract(seconds/24.))).r;
        color+=sky*(1.-.86*boat)*rain*vec3f(.12,.16,.22);
    }
    if p.y>280. && p.y<795. && (p.x<1800. || p.x>2540.){
        let edge=635.-.21*abs(x);
        let zone=1.-smoothstep(46.,131.,abs(p.y-edge));
        color+=vec3f(.28,.37,.45)*shower(p,t)*sky*(1.-boat)*zone*smoothstep(0.,75.,max(1800.-p.x,p.x-2540.))*smoothstep(280.,365.,p.y);
    }
    if (p.x<927. && p.y>946. && p.y<1488.) || (p.x>3632. && abs(p.y-1012.)<60.){
        color=shoal(p,t,color);
    }
    if masks.a>.001 || (x< -270. && y>215.){
        let beam=pool(vec2f(x*2.3+y*.77+108.*sin(t*2.),y*.26+62.*cos(3.*t))).a;
        let light=1.+masks.a*((beam-.5)*.51*(.4+.6*moon)-.13*(1.-moon));
        color*=light;
        if all(p>vec2f(560.,1000.)) && all(p<vec2f(1800.,1890.)){
            color*=1.-umbra(p,t)*masks.a*(.3+.5*beam);
        }
        if all(p>vec2f(600.,950.)) && all(p<vec2f(1750.,1660.)){
            color=turtle(color,p-vec2f(600.,950.),t,light);
        }
        let flecks=pool(p+vec2f(19.*sin(t*2.+y*.009),1024.*fract(seconds/24.))).g;
        color+=masks.a*flecks*vec3f(.44,.62,.7)*light;
        if all(abs(p-vec2f(1715.,1020.))<vec2f(95.,70.)){
            color=bubbles(p,t,color,light*(.7+.3*moon));
        }
    }
    if all(p>vec2f(2650.,1200.)) && all(p<vec2f(3410.,1560.)){
        let centers=array<vec2f,5>(vec2f(147.,58.),vec2f(292.,122.),vec2f(616.,119.),vec2f(492.,207.),vec2f(658.,289.));
        for(var i=0;i<5;i++){
            let f=f32(i);
            let d=p-vec2f(2640.,1200.)-centers[i];
            if abs(d.x)<110. && abs(d.y)<54.{
                let phase=(2.+f)*t+f*2.7;
                let drift=vec2f(17.*sin(phase)+8.*sin(t+f),8.*sin(phase+.85)+5.*cos(2.*t+f));
                let swim=spin(d-drift,.105*cos(phase));
                let tail=smoothstep(3.,41.,select(swim.x,-swim.x,i==0));
                let beat=sin((26.+f)*t+f);
                let samplePos=swim+tail*vec2f(swim.x*.21*beat*beat,3.*beat);
                if all(abs(samplePos)<vec2f(58.,28.)){
                    let fish=tile(vec2f(60.+120.*f32(i%2),950.+60.*f32(i/2))+samplePos);
                    color=mix(color,fish.rgb*(1.+.093*cos(phase+.2)),fish.a);
                }
            }
        }
    }
    return color;
}
