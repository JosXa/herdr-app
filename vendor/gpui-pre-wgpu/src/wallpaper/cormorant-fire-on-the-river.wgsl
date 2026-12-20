fn around(p:vec2f, pivot:vec2f, a:f32)->vec2f {
    let d=p-pivot;
    return pivot+d*cos(a)+vec2f(-d.y,d.x)*sin(a);
}

fn bell(x:f32)->f32 {
    return exp2(-x*x);
}

fn strike(t:f32)->f32 {
    let d=abs(vec4f(t)-vec4f(2.7,8.8,16.5,21.1));
    let x=min(d,24.-d)*vec4f(1.6,2.1,1.15,2.3);
    return dot(exp2(-x*x),vec4f(1.,.75,1.,.65));
}

fn catchPose(t:f32)->vec2f {
    let a=t*0.261799388;
    let lift=strike(t);
    let stretch=0.048*sin(5.*a)+0.022*sin(13.*a+0.9)+0.014*sin(21.*a)-0.165*lift+0.08*strike(t+0.75);
    return vec2f(stretch,0.055*sin(18.*a+0.6)+0.026*sin(33.*a)+0.19*lift+0.12*sin(64.*a)*lift);
}

fn droplet(p:vec2f,t:f32,k:f32)->vec3f {
    let age=fract(t*k/24.+k*0.371)*24./k;
    let pose=catchPose((t-age+24.)%24.);
    let start=around(around(vec2f(2902.,1023.),vec2f(2884.,987.),pose.y),vec2f(2770.,1060.),pose.x);
    let d=p-start-vec2f(13.*age,36.*age+690.*age*age);
    let impact=(sqrt(36.*36.+2760.*(1119.-start.y))-36.)/1380.;
    let dt=age-impact;
    let tail=d/vec2f(.98,.41+age*1.46)+vec2f(20.,444.);
    var drop=vec3f(0.);
    if all(tail>vec2f(12.,395.)) && all(tail<vec2f(28.,453.)) && p.y>start.y && p.y<1121. {
        drop=textureSampleLevel(layer,smp,tail/vec2f(1152.,2016.),0).rgb*smoothstep(0.,.04,age)*(1.-smoothstep(.0,.09,dt));
    }
    let ring=length((p-vec2f(start.x+13.*impact,1119.))*vec2f(1.,5.6));
    return drop+vec3f(.22,.15,.11)*bell((ring-145.*dt)/3.)*smoothstep(0.,0.04,dt)*(1.-smoothstep(0.06,0.30,dt))*(1.-smoothstep(.88,1.,age*k/24.));
}

fn embers(p:vec2f,u:f32,offset:f32,row:f32)->vec3f {
    let phase=fract(u)-0.5;
    let q=p-vec2f(148.*phase+offset,phase*(0.62*(p.y-733.)-31.)+53.*phase*phase+offset*0.35+6.*sin(p.x*.06+phase*6.));
    let uv=(q-vec2f(2300.,210.-row*380.))/vec2f(1152.,2016.);
    if q.y<500. || q.y>855. || q.x>3250. {return vec3f(0.);}
    let s=textureSampleLevel(layer,smp,uv,0).rgb;
    return s*(1.-smoothstep(0.24,0.5,abs(phase)))*smoothstep(2650.,2760.,p.x)*(1.02+0.43*sin(q.x*.27+q.y*0.14+phase*14.));
}

fn shower(p:vec2f,t:f32)->f32 {
    let g=p/vec2f(244.,73.);
    let id=floor(g);
    let h=fract(vec3f(id.xyx)*vec3f(.1031,.11369,.13787));
    let b=h+dot(h,h.yzx+19.19);
    let r=fract((b.xxy+b.yzz)*b.zyx);
    let age=fract(t*(9.+floor(r.y*15.))+r.x);
    let d=(fract(g)-0.5-(r.xy-0.5)*.44)*vec2f(244.,414.);
    let radius=length(d);
    let z=radius-60.*age;
    return (bell(z/3.5)+0.47*bell((z+13.)/2.5))*smoothstep(0.,.09,age)*(1.-smoothstep(.15,.98,age))*r.z;
}

fn lean(t:f32)->f32 {
    let a=t*.261799388;
    return .017*sin(a*3.)+.009*sin(7.*a)-.062*strike(t-.49);
}

fn runoff(p:vec2f,t:f32,k:f32,start:vec2f)->f32 {
    let dt=fract(t*k/24.+k*.476)*24./k;
    let origin=around(start,vec2f(1390.,609.),-lean(t-dt));
    let d=p-origin-vec2f(15.*dt,6.*dt+700.*dt*dt);
    return bell(d.x/1.04)*bell(d.y/(1.3+dt*6.))*smoothstep(0.,.07,dt)*(1.-smoothstep(677.,721.,p.y));
}

fn silverling(view:vec2f,dt:f32,mirror:f32,fire:f32)->vec4f {
    let theta=atan(2.24*dt);
    let local=around(view,vec2f(0.),-theta);
    let x=local.x;
    if x< -73. || x>54. || abs(local.y)>43. {return vec4f(0.);}
    let aft=smoothstep(-14.,66.,-x);
    let beat=dt*18.+.053*x;
    let bend=aft*(15.*sin(beat)+6.);
    let roll=.79*sin(5.6*dt+1.25)+.38*aft*sin(beat)-mirror*.26;
    let co=cos(roll);
    let si=sin(roll);
    let y=local.y-bend;
    let axis=(x-4.)/50.;
    let bulk=sqrt(max(0.,1.-axis*axis))*(.85+.24*axis);
    let fin=clamp((-x-45.)/26.,0.,1.);
    let h=max(3.2+fin*16.,19.*bulk);
    let b=max(.85,10.6*bulk);
    let radius=length(vec2f(h*co,b*si));
    let v=clamp(y/radius,-1.,1.);
    let arc=sqrt(max(0.,1.-v*v));
    let belly=(h*co*v+b*si*arc)/radius;
    let side=(h*co*arc-b*si*v)/radius;
    let normal=normalize(vec3f(axis*.55,belly*co-side*si*h/b,belly*si+side*co*h/b));
    let edge=min(radius-abs(y),min(x+58.+15.*abs(v),min(54.-x,55.-x-.085*y*y)));
    let dorsal=min(min(x+27.,6.-x),min(-y-h*co+3.,y+h*co+(.94-abs(x+16.)*.046)*12.));
    let mask=smoothstep(-.86,.86,max(edge,dorsal));
    if mask==0. {return vec4f(0.);}
    let tex=vec2f(x,belly*h);
    let scale=textureSampleLevel(detail,smp,(tex+vec2f(340.,230.))/1024.,0).a;
    let fleck=textureSampleLevel(detail,smp,(tex*.55+vec2f(102.,85.))/1024.,0).a;
    let grain=(scale-.5)*.49+(fleck-.5)*.29;
    let light=normalize(vec3f(-sin(theta),-cos(theta),-.43));
    let rim=pow(1.-max(0.,normal.z),2.)*max(.24,dot(normal,light)+.3);
    let lit=clamp(.20+.59*belly+.19*normal.z+grain,0.,1.);
    let gold=vec3f(.88,.52,.245)*(1.+fire*.25);
    var paintColor=mix(vec3f(.063,.083,.102),vec3f(.52,.46,.38),lit);
    let glint=bell((normal.y+.47+grain*.68)*6.)*bell((normal.x+.08)*3.);
    paintColor+=gold*(rim*.72+glint*max(.0,.08+grain*1.65)+.39*bell(edge/.98)*(.73+2.*grain));
    let gill=bell((x-26.-9.*belly*belly+3.*belly)*1.16);
    paintColor*=1.-.45*gill;
    let eye=length(tex-vec2f(40.,-2.));
    paintColor=mix(paintColor,gold*.61,1.-smoothstep(2.3,3.2,eye));
    paintColor=mix(paintColor,vec3f(.034,.042,.053),1.-smoothstep(1.3,2.1,eye));
    paintColor+=gold*bell(length(tex-vec2f(39.35,-2.83))/.7);
    paintColor*=1.-.66*smoothstep(42.,49.,x)*bell((tex.y-2.+.24*(x-49.))/.77);
    let membrane=max(smoothstep(-.1,1.3,dorsal),smoothstep(.0,.38,fin));
    let ray=.45+.21*sin(atan2(y,-x-38.)*44.)+grain;
    paintColor=mix(paintColor,vec3f(.118,.086,.073)+gold*(ray*.36+.41*bell(edge)),membrane);
    let wing=length(vec2f((tex.x-11.)/11.,(tex.y-6.+.32*(tex.x-11.))/3.1));
    paintColor=mix(paintColor,vec3f(.12,.085,.064)+gold*(.075+.12*sin(2.7*tex.y+.8*x)),.74*(1.-smoothstep(.82,1.,wing)));
    let coverage=mask*(1.-.27*membrane);
    return vec4f(paintColor*coverage,coverage);
}

fn breach(p:vec2f,dt:f32,impact:f32)->vec4f {
    if dt<0. || dt>2.1 {return vec4f(0.);}
    let r=length(p*vec2f(1.,5.9));
    let front=r-178.*dt+2.7*sin(.11*p.x+dt*7.);
    let crest=(bell(front/4.)+.47*bell((front+23.)/6.))*smoothstep(0.,.11,dt)*(1.-smoothstep(.18,1.89,dt));
    var foam=vec3f(0.);
    if dt<.86 && abs(p.x)<154. && p.y<6. && p.y> -129. {
        let w=sin(dt*3.653);
        let uv=vec2f((p.x-22.*dt)/(.53+.93*dt)+92.,554.+(p.y-6.)/(.03+w*(.84+.32*impact)));
        if all(uv>vec2f(6.,475.)) && all(uv<vec2f(180.,554.)) {
            foam=textureSampleLevel(layer,smp,uv/vec2f(1152.,2016.),0).rgb*w;
        }
        let lip=vec2f(p.x/(.62+dt)+59.,330.+(p.y-6.)/(.09+1.02*w));
        if all(lip>vec2f(1.,291.)) && all(lip<vec2f(119.,330.)) {
            foam+=textureSampleLevel(layer,smp,lip/vec2f(1152.,2016.),0).rgb*w;
        }
    }
    return vec4f(foam+crest*vec3f(.28,.155,.087),crest);
}

fn beads(p:vec2f,dt:f32,silhouette:f32,fire:f32)->vec3f {
    let local=p-vec2f(2256.,1152.);
    let time=(dt+.6)*80.;
    if time<0. || time>=208. || any(local<vec2f(0.)) || any(local>=vec2f(768.,384.)) {return vec3f(0.);}
    let cell=vec2i(local/vec2f(96.,64.));
    let offset=local-vec2f(cell)*vec2f(96.,64.);
    let cursor=vec2i(960+cell.x*24,265+6*i32(time)+cell.y);
    var radiance=vec3f(0.);
    for (var i=0; i<24; i+=2) {
        let loc=cursor+vec2i(i,0);
        let pos=textureLoad(layer,loc,0)*255.;
        if pos.b<.5 {break;}
        let rel=offset+36.-pos.rg/1.5;
        if abs(rel.y)>9. || abs(rel.x)>33. {continue;}
        let data=textureLoad(layer,loc+vec2i(1,0),0)*255.;
        let radius=pos.b/130.;
        if data.a>0. {
            let ring=length(rel*vec2f(1.,6.))-(pos.a-1.+7.5*fract(time))*(76./600.);
            radiance+=vec3f(.22,.125,.061)*radius*bell(ring/2.5);
        } else {
            let v=(data.xy-128.)*5.;
            let d=rel-v*(fract(time)/80.);
            let scaled=(d-v*clamp(dot(v,d)/max(dot(v,v),1.),-.0015,.0015))/max(.65,.82*radius);
            let spec=bell(length(scaled+vec2f(.3,.55))/.61);
            let rim=bell((length(scaled)-.86)/.34);
            let visible=select(1.-silhouette,1.,data.z>128.+84.*dt);
            radiance+=visible*min(1.,radius)*vec3f(.61,.47,.33)*(spec+.46*rim)*(1.+fire*.18);
        }
    }
    return radiance;
}

fn paint(uv:vec2f, seconds:f32)->vec3f {
    let u=fract(seconds/24.);
    let a=u*6.283185307;
    let t=u*24.;
    let wide=textureDimensions(plate).x>3500u;
    let size=select(vec2f(3319.,2160.),vec2f(3840.,1616.),wide);
    let p=uv*size+select(vec2f(261.,-272.),vec2f(0.),wide);
    let m=textureSampleLevel(field,smp,uv,0);
    let fire=0.39*sin(a*29.+0.7*sin(a*7.))+0.28*sin(a*47.+1.9)+0.2*sin(a*73.)+0.23*sin(a*11.);
    var shift=vec2f(0.);
    var glints=0.;
    var ripples=0.;
    if m.b>0. {
        let depth=smoothstep(880.,1660.,p.y);
        let y=p.y-1120.;
        let s=sin(.022*p.x+0.133*y-9.*a+sin(.019*y+3.*a));
        let v=sin(.038*p.x-.246*y+14.*a+0.8*s);
        let w=sin(.013*p.x-.077*y-6.*a+0.78*v);
        let waves=sin(.053*p.x+.47*y-21.*a+1.6*w);
        shift+=m.b*(0.39+depth)*vec2f(4.7*s+3.1*v+1.8*waves,1.35*w+.67*v+.36*waves);
        glints=m.b*(.144*waves+.12*s+.092*v+.1*fire);
        ripples=m.b*(shower(p,u)+.8*shower(p*.72+88.,u))*smoothstep(914.,1140.,p.y);
        if abs(p.y-1120.)<108. {
            let r=length((p-vec2f(2745.,1119.))*vec2f(1.,6.5));
            let wave=sin(.09*r-27.*a+sin(7.*a))*(1.-smoothstep(65.,385.,r));
            shift.y+=m.b*wave*1.35;
            ripples+=m.b*.37*max(0.,wave)*wave;
        }
    }
    if m.a>0. {
        let dive=0.6*sin(a*6.)+.27*sin(a*11.)+.18*sin(a*17.);
        let burst=sin(a*23.+p.x*.052+sin(a*8.));
        shift+=m.a*mix(vec2f(burst*4.,burst*8.+4.*dive),vec2f(4.*dive,10.*dive),smoothstep(1190.,1290.,p.x));
    }
    if p.x>1120. && p.x<1650. && p.y>390. && p.y<960. {
        let weight=(1.-smoothstep(588.,693.,p.y))*smoothstep(400.,463.,p.y)*(1.-smoothstep(152.,208.,abs(p.x-1420.)));
        shift+=around(p,vec2f(1390.,609.),weight*lean(t))-p;
        let sway=smoothstep(723.,900.,p.y)*(1.-smoothstep(925.,952.,p.y))*(1.-smoothstep(134.,176.,abs(p.x-1318.)));
        let straw=p.x-.0019*(p.y-734.)*(p.x-1318.);
        shift.x+=sway*(3.25*sin(8.*a-p.y*.011)+1.85*sin(13.*a+straw*.058-p.y*.025)+.61*sin(19.*a+.17*straw));
        shift.x+=bell((p.x-1335.)/61.)*bell((p.y-551.)/19.)*(3.*sin(12.*a)+1.7*sin(17.*a));
    }
    if m.r>0. {
        let d=p-vec2f(2690.,690.);
        let curl=sin(.092*d.x+.051*d.y+32.*a+.9*sin(17.*a+d.y*.06));
        let rise=sin(d.y*.091+41.*a+.025*d.x+.65*curl);
        let gust=sin(14.*a+d.y*.034)+.5*sin(37.*a+d.x*.043);
        shift+=m.r*vec2f(6.*gust+4.4*curl+2.7*rise,5.8*rise+3.2*curl-4.8*fire);
    }
    var c=textureSampleLevel(plate,smp,uv+shift/size,0).rgb;
    if p.x>1440. && p.x<2140. && p.y>675. && p.y<1147. {
        let pull=.204*strike(t-.73)+.038*sin(6.*a)+.022*sin(13.*a);
        let elbow=vec2f(1467.,732.);
        let hand=vec2f(1555.,785.);
        let lifted=around(hand,elbow,-pull);
        let r=p-lifted;
        let reach=length(r);
        let hang=1.-smoothstep(.02,.42,r.x/max(32.,r.y));
        let tension=1.-smoothstep(0.,mix(362.,293.,hang),reach);
        let loose=sin(7.*a-r.y*.023)+.63*sin(11.*a+r.x*.018);
        let lag=sin(3.14159265*tension);
        let travel=(hand-lifted)*tension+lag*vec2f(hang*(loose*4.-pull*25.),(1.-hang)*(loose*2.7+pull*16.));
        let joint=smoothstep(1450.,1488.,p.x)*smoothstep(709.,734.,p.y);
        let q=mix(around(p,elbow,pull*joint),p+travel,max(smoothstep(1488.,1555.,p.x),smoothstep(763.,816.,p.y)*smoothstep(1460.,1518.,p.x)));
        let tex=q-vec2f(1420.,700.);
        if all(tex>vec2f(1.)) && all(tex<vec2f(719.,449.)) {
            let line=textureSampleLevel(layer,smp,(tex+vec2f(0.,1540.))/vec2f(1152.,2016.),0);
            c=c*(1.-line.a)+line.rgb-vec3f(96./255.);
            ripples*=1.-line.a;
        }
    }
    if p.x>1490. && p.x<1600. && p.y>533. && p.y<723. {
        c+=vec3f(.43,.34,.23)*(runoff(p,t,23.,vec2f(1535.,573.))+runoff(p,t,34.,vec2f(1566.,576.)));
    }
    if p.x>300. && p.x<660. && p.y>872. && p.y<1158. {
        let pitch=.038*sin(5.*a+.4)+.017*sin(9.*a)+.006*sin(16.*a);
        let q=around(p,vec2f(623.,929.),pitch)-vec2f(360.,860.);
        let rim=1111.+sin(.083*p.x+11.*a)*1.6+sin(.23*p.x-17.*a);
        if all(q>vec2f(1.)) && all(q<vec2f(307.,279.)) {
            let oar=textureSampleLevel(layer,smp,(q+vec2f(744.,1540.))/vec2f(1152.,2016.),0)*(1.-smoothstep(rim-1.,rim+3.,p.y));
            c=c*(1.-oar.a)+oar.rgb;
            ripples*=1.-oar.a;
        }
        let wake=p-vec2f(438.+358.*pitch,1112.);
        let radius=length(wake*vec2f(1.,6.8));
        let crest=max(0.,sin(radius*.106-15.*a+.38*sin(.14*p.x+4.*a)));
        c+=vec3f(.12,.14,.16)*bell(radius/86.)*crest*crest*crest*smoothstep(-6.,2.,wake.y);
    }
    if p.x>2100. && p.x<3030. && p.y>887. && p.y<1170. {
        let mainBird=p.x>2500.;
        let pose=catchPose(t);
        let joint=select(vec2f(2160.,1093.),vec2f(2770.,1060.),mainBird);
        let look=select(.075*sin(a*4.+.55)+.033*sin(a*15.)+.205*strike(t-1.6),pose.x,mainBird);
        let weight=max(smoothstep(29.,74.,p.x-joint.x),1.-smoothstep(joint.y-30.,joint.y+1.,p.y));
        var q=around(p,joint,-look*weight);
        if mainBird {
            q=around(q,vec2f(2884.,987.),-pose.y*smoothstep(2876.,2902.,q.x));
            let flex=smoothstep(23.,76.,length(q-vec2f(2884.,987.)))*smoothstep(2883.,2905.,q.x);
            q=around(q,vec2f(2916.,1017.),-flex*(.125*sin(38.*a)+.28*sin(67.*a)*strike(t)));
        }
        let bird=textureSampleLevel(layer,smp,(q-vec2f(2000.,900.))/vec2f(1152.,2016.),0);
        ripples*=1.-bird.a;
        glints*=1.-bird.a;
        c=c*(1.-bird.a)+bird.rgb;
        if p.x>2795. && p.x<3005. && p.y>951. {
            let z=1120.-p.y;
            let scale=.71+.14*sin(33.*a+p.x*.065)+.13*sin(51.*a)+.24*strike(t-.4);
            let sp=vec2f(p.x-2810.+z*.32*sin(25.*a),330.-z/scale);
            if sp.x>0. && sp.x<120. && sp.y>290. && z>=0. {
                c+=textureSampleLevel(layer,smp,sp/vec2f(1152.,2016.),0).rgb*.88;
            }
            let spray=vec2f(p.x-2796.+z*.088*sin(17.*a),567.-z/(.78+.22*sin(29.*a+p.x*.041)+.18*strike(t-.4)));
            if all(spray>vec2f(6.,475.)) && all(spray<vec2f(180.,554.)) {
                c+=textureSampleLevel(layer,smp,spray/vec2f(1152.,2016.),0).rgb*(.5+.34*sin(29.*a+p.x*.041))*(1.-bird.a);
            }
            c+=droplet(p,t,33.)+droplet(p,t,41.);
        }
    }
    if p.x>2460. && p.x<3270. && p.y>397. && p.y<920. {
        c+=embers(p,u*16.,7.*sin(a*4.),0.)+embers(p,u*19.+.33,21.*sin(a*6.),1.)+embers(p,u*13.+.66,17.*sin(a*3.),2.);
    }
    if t>5.85 && t<9.65 && p.x>2000. && p.x<3300. && p.y>1175. && p.y<1604. {
        let dt=t-6.9;
        let center=vec2f(2640.+347.*dt,1392.+31.*dt);
        let altitude=133.-388.*dt*dt;
        let delta=p-center;
        let wobble=sin(.47*p.y+7.*dt+sin(.034*p.x))+.57*sin(.98*p.y-11.*dt);
        let rise=breach(p-vec2f(2437.,1374.),dt+.676,0.);
        let fall=breach(p-vec2f(2843.,1410.),dt-.489,1.);
        var silhouette=0.;
        if abs(dt)<.91 && abs(delta.x)<114. {
            let shadow=bell(delta.x/64.)*bell(delta.y/13.)*smoothstep(-52.,8.,altitude);
            c*=1.-shadow*.6;
            let reflected=vec2f(delta.x+6.*wobble,-delta.y+3.1*wobble+altitude);
            if delta.y>0. && abs(reflected.y)<88. {
                let mirror=silverling(reflected,dt,-1.,fire);
                c+=(mirror.rgb-c*mirror.a)*(.32+.135*wobble);
            }
            let cut=delta.y-1.6*wobble;
            let wet=smoothstep(-1.5,2.,cut);
            let body=silverling(delta+vec2f(wet*wobble*3.,altitude),dt,1.,fire);
            let depth=exp2(-max(cut,0.)*.078);
            silhouette=body.a*depth;
            c+=(body.rgb*mix(vec3f(1.),vec3f(.32,.43,.54),wet)-c*body.a)*depth;
            c+=vec3f(.45,.28,.14)*body.a*bell(cut/2.);
        }
        c+=rise.rgb+fall.rgb+beads(p,dt,silhouette,fire);
    }
    let warm=max(0.,c.r-c.b);
    let glow=bell((p.x-2655.)/455.)*bell((p.y-712.)/350.);
    c+=vec3f(1.,.72,.38)*warm*(glints+glow*fire*.235);
    c+=vec3f(.06,.029,.009)*glow*fire;
    c+=ripples*(vec3f(.083,.098,.112)+vec3f(.33,.145,.041)*bell((p.x-2670.)/213.));
    let rain=p+vec2f(.021*p.y+sin(4.*a+p.y*.003)*1.8,0.);
    let far=textureSampleLevel(detail,smp,fract(rain/1024.-vec2f(0.,u*9.)),0).r;
    let near=textureSampleLevel(detail,smp,fract((rain+vec2f(.013*p.y,0.))/1411.-vec2f(0.,u*12.)),0).g;
    let lit=textureSampleLevel(detail,smp,fract(rain/1752.-vec2f(0.,u*13.)),0).b;
    c+=(far*.112+near*.143+lit*.135)*(.13+m.g)*mix(vec3f(.64,.74,.92),vec3f(1.38,.81,.39),glow);
    return saturate(c);
}
