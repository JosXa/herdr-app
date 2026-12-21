const tau = 6.28318530718;
fn grain(p:vec2f)->vec4f {
    return textureSampleLevel(detail,smp,fract(p),0);
}
fn square(x:f32)->f32 {return x*x;}
fn bend(p:vec2f,t:f32)->vec2f {
    let b=t*2.-p.x*.0021;
    let gust=square(.5+.5*sin(b+.7*sin(3.*t)));
    let f=p.y*.011+p.x*.003;
    return (.31+gust)*vec2f(5.8*sin(b)+3.3*sin(5.*t-f)+1.4*sin(11.*t-f),3.7*sin(4.*t+f)+2.4*sin(7.*t-f));
}
fn leaf(c:vec3f,d:vec2f,i:i32,angle:f32,size:vec2f,opacity:f32)->vec3f {
    if max(abs(d.x),abs(d.y))>92. {return c;}
    let v=vec2f(cos(angle),sin(angle));
    let u=vec2f(dot(d,v),dot(d,vec2f(-v.y,v.x)))/size;
    if any(abs(u)>vec2f(79.,63.)){return c;}
    let origin=vec2f(f32(i%4)+.5,f32(i/4)+.5)*.25;
    let rgba=textureSampleLevel(layer,smp,(origin+u/vec2f(640,512))*vec2f(1.,.5),0);
    return c+(rgba.rgb-c*rgba.a)*opacity;
}
fn eddy(p:vec2f,r:f32)->f32 {
    let q=length(p*vec2f(1,4.7))-r;
    return exp2(-square(q/3.3))-.48*exp2(-square((q+5.)/4.));
}
fn maples(c:vec3f,p:vec2f,a:f32)->vec3f {
    var rgb=c;
    let t=tau*a;
    if p.y>1190. && p.y<1400. {
        let roots=array(vec2f(1668,1298),vec2f(1933,1349),vec2f(2024,1316),vec2f(2241,1339));
        for(var j=0;j<4;j++){
            let f=f32(j)*2.1;
            let drift=vec2f(15.*sin(t+f)+6.*cos(3.*t+f),3.5*sin(2.*t-f)+.9*sin(17.*t+f));
            rgb=leaf(rgb,p-roots[j]-drift,12+j,.054*sin(3.*t+f),vec2f(1.),1.);
        }
    }
    let paths=array(
        vec4f(1646,758,.63,1),vec4f(1787,478,.39,1),vec4f(1830,570,.75,2),
        vec4f(1945,576,.17,2),vec4f(2001,638,.33,1),vec4f(2075,368,.94,1),
        vec4f(2196,408,.18,2),vec4f(2150,265,.66,1),vec4f(2180,140,.41,2),
        vec4f(1860,492,.25,1),vec4f(1938,525,.89,2),vec4f(1752,684,.11,2));
    for(var i=0;i<12;i++){
        let path=paths[i];
        if abs(p.x-path.x)>240. {continue;}
        let f=f32(i)*2.46;
        let age=fract(a*path.w+path.z);
        let settle=i==1 || i==5;
        let ground=select(1102.+74.*cos(f),1379.+33.*sin(f),settle);
        let progress=min(1.,age*1.35);
        let h=progress+.055*sin(progress*3.141593);
        let turn=h*18.+f;
        let lift=sin(turn)*sin(h*3.141593);
        let land=smoothstep(.706,.745,age);
        let center=vec2f(path.x+87.*lift+32.*sin(f+h*7.)+land*(age-.74)*112.,mix(path.y,ground,h)+16.*sin(turn*2.)*sin(h*3.141593)+land*sin(t*16.+f)*.8);
        let d=p-center;
        let fade=smoothstep(.01,.17,age)*(1.-smoothstep(select(.48,.86,settle),select(.78,1.,settle),age));
        if settle && age>.74 && age<.86 {
            let r=(age-.74)*1180.;
            rgb+=vec3f(.058,.080,.09)*eddy(d+vec2f((age-.74)*112.,0.),r)*(1.-smoothstep(12.,131.,r));
        }
        let tilt=mix(.77*cos(turn)+.36*sin(2.2*turn),.061*sin(t*2.),land);
        let squash=mix(.31+.72*abs(sin(turn*.91)),.29,land);
        rgb=leaf(rgb,d,i,tilt,vec2f(.95,squash),fade);
    }
    return rgb;
}
fn bead(p:vec2f,a:f32)->f32 {
    let drops=array(vec3f(1117,368,3),vec3f(1150,561,3),vec3f(1327,522,2.4),vec3f(1744,502,3),vec3f(1617,635,2.9),vec3f(1700,695,2.3),vec3f(497,735,3),vec3f(150,935,6),vec3f(203,1214,6),vec3f(393,1223,4),vec3f(138,1162,5),vec3f(344,906,3));
    for(var i=0;i<12;i++){
        let pt=drops[i];
        if abs(p.x-pt.x)>22. || p.y<pt.y-15. || p.y>pt.y+302. {continue;}
        let cycles=f32(5+i%5);
        let age=fract(a*cycles+.367*f32(i));
        let elapsed=max(age-.81,0.);
        let fall=elapsed*5.26;
        let weight=textureSampleLevel(field,smp,pt.xy/vec2f(3840,2160),0).b;
        let tip=pt.xy-weight*bend(pt.xy,(a-elapsed/cycles)*tau);
        let r=pt.z*(.16+.84*smoothstep(.06,.8,age));
        let d=p-tip-vec2f(0.,r*2.9+280.*fall*fall);
        if abs(d.x)>r*1.6 {continue;}
        let q=d/vec2f(r,r*2.9+fall*11.);
        let edge=length(q*vec2f(1.3-.46*q.y,1.));
        return (exp2(-square((edge-.85)*4.7))*(.21+.53*q.y*q.y)+.64*exp2(-15.*dot(q-vec2f(.3,.55),q-vec2f(.3,.55))))*smoothstep(.0,.37,age)*(1.-smoothstep(.65,1.,fall));
    }
    return 0.;
}
fn runoff(p:vec2f,a:f32,point:vec3f,frequency:f32,offset:f32)->f32 {
    let d=p-point.xy;
    if abs(d.x)>44. || d.y<0. || d.y>point.z+12. {return 0.;}
    let age=fract(a*frequency+offset);
    let release=select(.37,.59,point.x>2000.);
    let falling=saturate((age-release)/(.78-release));
    let h=8.*smoothstep(.0,release,age);
    let drop=d-vec2f(0,mix(h,point.z,falling*falling));
    let q=drop/vec2f(2.15-.95*falling,h+17.*falling+.1);
    let glint=exp2(-square((length(q)-.71)*3.))*(.21+.53*square(q.y));
    let trail=exp2(-square(d.x/.89))*smoothstep(.0,.1,age)*exp2(-abs(drop.y)/38.);
    let impact=saturate((age-.78)/.22);
    let top=(glint+.34*trail)*smoothstep(.0,.24,age)*(1.-smoothstep(.74,.805,age));
    let floor=d.y-point.z;
    if point.x>2000. {return top*(1.-smoothstep(-60.,0.,floor));}
    let spray=vec2f(abs(d.x)-impact*19.,floor+impact*(1.-impact)*47.);
    let splash=exp2(-square(spray.x/1.6)-square(spray.y/2.1));
    let ring=eddy(vec2f(d.x,floor),impact*43.);
    return top*(1.-smoothstep(-2.,2.,floor))+(.28*ring+.8*splash)*smoothstep(.0,.04,impact)*(1.-smoothstep(.26,1.,impact));
}
fn moth(rgb:vec3f,p:vec2f,t:f32)->vec3f {
    let flight=smoothstep(-.83,-.25,sin(2.*t+.9));
    let orbit=5.*t+.41*sin(9.*t);
    let pos=vec2f(760,1031)+flight*vec2f(46.+87.*sin(orbit)+18.*sin(13.*t),-74.+76.*cos(7.*t)+23.*sin(12.*t)+9.*cos(29.*t));
    let beat=.5+.5*sin(93.*t+1.6*sin(t*14.));
    let spread=mix(.26,.26+.74*beat,flight);
    let angle=.41+flight*(.66*sin(orbit)+.45*cos(13.*t));
    let v=vec2f(cos(angle),sin(angle));
    let d=p-pos;
    let lamp=vec2f(739.,1091.);
    let shade=p-(lamp+(pos-lamp)*1.76);
    var c=rgb;
    if p.x>809. && p.x<1043. {
        let soft=exp2(-square((abs(shade.x)-spread*13.)/11.)-square(shade.y/13.));
        c*=1.-.25*soft*smoothstep(.22,.44,rgb.r);
    }
    if max(abs(d.x),abs(d.y))>23. {return c;}
    let local=vec2f(dot(d,v),dot(d,vec2f(-v.y,v.x)));
    let q=vec2f(abs(local.x)/spread,local.y+abs(local.x)*.18);
    let wing=textureSampleLevel(layer,smp,(clamp(q*7.+vec2f(7.,64.),vec2f(.5),vec2f(127.5))+vec2f(0.,512.))/vec2f(640.,1024.),0).gb;
    let body=exp2(-square(local.x/1.95)-square(local.y/6.4));
    let light=1.-smoothstep(786.,845.,pos.x);
    let amber=vec3f(.93,.65,.34)*(.71+.24*beat*flight)*(.24+.76*light);
    c=mix(c,amber*wing.x,wing.y);
    return mix(c,vec3f(.19,.109,.055),smoothstep(.08,.51,body));
}
fn paint(uv:vec2f,seconds:f32)->vec3f {
    let wide=textureDimensions(plate).x==3840u;
    let span=select(vec2f(3319,2160),vec2f(3840,1616),wide);
    let p=uv*span+select(vec2f(260.5,0),vec2f(0,272),wide);
    let a=fract(seconds/24.);
    let t=a*tau;
    let m=textureSampleLevel(field,smp,p/vec2f(3840,2160),0);
    var shift=vec2f(0.);
    var shine=vec3f(0.);
    var gain=1.;
    if m.b>0. {
        shift=m.b*bend(p,t);
    }
    if (p.x<524. && p.y>713. && p.y<1526.) || (p.x>1094. && p.x<1767. && p.y>350. && p.y<1000.) {
        shine+=vec3f(.62,.75,.9)*bead(p,a);
    }
    let lamp=.048*sin(t*5.+.8*sin(t*9.))+.023*sin(t*19.)+.017*sin(t*31.);
    if p.x<1160. && p.y>500. {
        let q=(p-vec2f(751,1080))/vec2f(255,450);
        gain+=lamp*exp2(-dot(q,q));
    }
    if p.x>1240. && p.x<1740. && p.y>1540. {
        gain+=lamp*exp2(-square((p.x-1466.)/94.))*smoothstep(1540.,1600.,p.y);
    }
    if p.x>2180. && p.y<884. {
        let valley=smoothstep(2180.,2910.,p.x)*(1.-smoothstep(480.,884.,p.y));
        let mist=grain(p/vec2f(1800.,710.)-vec2f(a,0.)).g-.5;
        let trees=smoothstep(.045,.147,textureSampleLevel(plate,smp,uv,0).g);
        shine+=vec3f(.051,.092,.146)*mist*valley*trees;
    }
    let surge=sin(21.*t+.68*sin(t*7.));
    if m.r>0. {
        let d=p-vec2f(1479.,1254.);
        let splash=smoothstep(1216.,1247.,p.y);
        if splash<1. {
            let h=max(0.,p.y-1070.);
            let u=p.x-1435.-.13*h-20.*(1.-exp2(-h*.03));
            let streak=grain(vec2f(u*.026,(sqrt(h+29.)*.09-a*19.))).rg-.5;
            let force=m.r*smoothstep(0.,23.,h)*(1.-splash);
            shift+=force*vec2f(1.15*sin(h*.057-t*37.)+.65*surge+2.7*streak.x,6.*streak.y);
            shine+=vec3f(.85,.77,.71)*force*(.34*streak.x+.19*streak.y);
        }
        if splash>0. {
            let r=length(d*vec2f(1.,4.7));
            let n=grain(p/vec2f(430.,114.)+vec2f(a,-3.*a)).rg-.5;
            let s=r*.089-t*21.-.68*sin(t*7.-r*.03)+n.x*1.7;
            let wave=sin(s)+.52*sin(1.7*r*.089-t*32.+n.y);
            let pulse=exp2(-r*.0061);
            let foam=exp2(-square(r*.021));
            let light=exp2(-square((p.x-1466.)/90.));
            let surface=splash*(1.-exp2(-square(d.x/32.))*(1.-smoothstep(-8.,13.,d.y)));
            shift+=surface*m.r*vec2f(16.*n.x+wave*(1.3+light*2.7),3.7*n.y+wave*(.38+1.3*pulse+.65*light));
            gain+=splash*m.r*(.23*n.y+(.032+.07*light+.052*pulse)*wave+lamp);
            shine+=splash*m.r*vec3f(.75,.83,.9)*(pulse*(.071*square(max(0.,sin(s)))-.012)+foam*(.042+.068*surge+.27*grain(p/82.-vec2f(a,14.*a)).r));
            let tile=p/vec2f(148.,47.);
            let id=dot(floor(tile),vec2f(17.,83.));
            let k=fract(a*9.+fract(sin(id)*183.));
            let drop=(fract(tile)-.5-.16*vec2f(sin(id),cos(id)))*vec2f(148.,47.);
            shine+=splash*m.r*vec3f(.052,.073,.092)*eddy(drop,k*51.)*(1.-smoothstep(.04,.91,k))*smoothstep(.0,.04,k);
        }
    }
    if p.x>737. && p.x<855. && p.y>399. && p.y<1330. {
        shine+=vec3f(.51,.42,.33)*runoff(p,a,vec3f(791,405,905),11.,.16);
    }
    if p.x>2510. && p.y>1090. && p.y<1740. {
        let posts=array(vec3f(2687,1117,112),vec3f(2882,1161,117),vec3f(3061,1219,166),vec3f(3231,1283,136),vec3f(3415,1348,191),vec3f(3520,1383,246),vec3f(3630,1426,257));
        for(var j=0;j<7;j++){
            let pt=posts[j];
            if abs(p.x-pt.x)<6. {
                shine+=vec3f(.39,.55,.72)*runoff(p,a,pt,7.+f32(j%5),.681*f32(j));
            }
        }
    }
    if m.a>0. && p.x<2800. {
        let plank=p/vec2f(171.,68.);
        let id=dot(floor(plank),vec2f(31.,73.));
        let count=5.+floor(5.*fract(sin(id)*47.));
        let cycle=a*count+fract(sin(id*.14)*67.);
        let phase=fract(cycle);
        let seed=id+tau*floor(cycle)/count;
        let hit=(fract(plank)-.5-.29*vec2f(sin(seed),cos(seed*2.)))*vec2f(171.,68.);
        let wet=m.a*(1.-smoothstep(.12,.59,phase))*smoothstep(.0,.024,phase);
        let ring=eddy(hit,phase*84.);
        let flare=exp2(-square((abs(hit.x)-phase*61.)/1.3)-square((hit.y+phase*(.24-phase)*391.)/2.));
        let tint=mix(vec3f(.85,.52,.245),vec3f(.37,.54,.79),smoothstep(1480.,1940.,p.x));
        shine+=wet*tint*(.125*ring+.47*flare*(1.-smoothstep(.12,.23,phase)));
        gain+=wet*ring*.37;
    }
    if m.a>0. && p.x>2800. {
        let upper=p.y<1240.;
        let v=select(vec2f(2,5),vec2f(-1,4),upper);
        let rip=grain(p/vec2f(225.,201.)-a*v).rg-.5;
        let froth=grain(p/vec2f(81.,63.)-a*v*3.).a-.5;
        shift+=m.a*vec2f(7.*rip.x+3.*froth,8.*rip.y+3.*froth)*select(1.,.51,upper);
        shine+=m.a*vec3f(.15,.23,.31)*(rip.y+.55*froth);
    }
    var rgb=textureSampleLevel(plate,smp,uv+shift/span,0).rgb*gain+shine;
    if p.x>672. && p.x<1060. && p.y>580. && p.y<1140. {
        rgb=moth(rgb,p,t);
    }
    if p.x>970. && p.x<2250. && p.y>476. && p.y<1500. {
        let q=p/vec2f(724,813);
        let curl=grain(q*1.13+vec2f(0.,a)).rg-.5;
        let steam=grain(q+vec2f(.038*sin(t*2.+p.y*.01),a)+curl*.21).ga-.5;
        let tendril=grain(q*2.36+vec2f(-a,3.*a)+steam*.18).r-.5;
        let amount=.54*steam.x+.41*steam.y+.21*tendril;
        let offset=vec2f(118.,142.)*curl+vec2f(17.*sin(t*3.+q.y*6.),0.);
        let st=(p-vec2f(970,476)+offset)/vec2f(1280,1024);
        let fog=textureSampleLevel(layer,smp,vec2f(st.x,.5+.5*clamp(st.y,.005,.995)),0).r;
        let bounds=min(p-vec2f(970,476),vec2f(2250,1500)-p);
        let fade=smoothstep(0.,77.,min(bounds.x,bounds.y));
        let hue=mix(vec3f(.47,.33,.23),vec3f(.23,.31,.4),smoothstep(1220.,1800.,p.x));
        let tint=mix(vec3f(1.,.92,.88),vec3f(.92,.99,1.12),smoothstep(1350.,1710.,p.x));
        rgb+=fade*(tint*fog*(.2+.22*amount)+m.g*hue*max(-.08,amount*.77));
    }
    if p.x>1400. && p.x<2460. && p.y>70. && p.y<1480. {
        rgb=maples(rgb,p,a);
    }
    let sky=smoothstep(1050.,1570.,p.x)*(1.-smoothstep(1120.,1730.,p.y));
    let rain=grain(p/vec2f(1120.,1260.)-vec2f(0.,11.*a)).b;
    let far=grain(p/vec2f(726.,690.)-vec2f(0.,14.*a)).b;
    rgb+=vec3f(.66,.83,1.)*((.044+.045*sky)*rain+sky*.066*far);
    return saturate(rgb);
}
