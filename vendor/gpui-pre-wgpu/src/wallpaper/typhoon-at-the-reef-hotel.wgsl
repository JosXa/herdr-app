fn grain(p:vec2f)->vec4f {
    return textureSampleLevel(detail,smp,(fract(p/1024.)*1024.+1.)/1026.,0);
}
fn art(p:vec2f)->vec4f {
    return textureSampleLevel(layer,smp,p/vec2f(2560,2529),0);
}
fn squall(a:f32)->f32 {
    let b=sin(a*4.+.55*sin(a*3.));
    return .57*b+.27*sin(a*7.+.7)+.18*sin(a*11.-1.)+.24*max(b,0.)*max(b,0.);
}
fn palm(p:vec2f,t:f32,origin:vec2f,k:f32)->vec4f {
    let d=(p-origin)/k;
    let lengthToTip=min(length(d),595.);
    let stem=1.-smoothstep(0.,455.,d.y);
    let radial=smoothstep(35.,520.,lengthToTip)*stem;
    let phase=t+origin.x*.00014;
    let pull=squall(phase-.00038*lengthToTip);
    let feather=sin(21.*phase+.019*d.x-.024*d.y)+.51*sin(33.*phase+.044*d.x+.06*d.y);
    let flex=sin(9.*phase+.009*d.x-.013*d.y);
    let bow=vec2f(12.,2.)*stem*squall(phase);
    let drift=vec2f(14.*pull+4.*flex,30.*pull+7.*flex+5.*feather);
    let q=p+k*(bow+radial*drift+smoothstep(70.,290.,lengthToTip)*stem*vec2f(1.7*feather,3.*feather));
    if q.x<530. || (q.x>1319. && q.x<1800.) || q.x>2330. || q.y>1190. {return vec4f(0);}
    return art(q);
}
fn manta(p:vec2f,u:f32,t:f32)->vec4f {
    let x=600.+u*2050.-79.*sin(6.2831853*(u-.57));
    let k=.55+.47*smoothstep(650.,1560.,x)-.31*smoothstep(1830.,2480.,x);
    let beat=5.*t+.43*sin(t*2.);
    let y=542.+.10*(x-1400.)+190.*smoothstep(1700.,2420.,x)+26.*sin(2.*t-.45)+12.*sin(beat-.8);
    let d=(p-vec2f(x,y))/k;
    if any(abs(d)>vec2f(355.,268.)){return vec4f(0);}
    let tail=(1.-smoothstep(-143.,-62.,d.x))*smoothstep(-15.,75.,d.y-.37*d.x-50.);
    let wing=(1.-smoothstep(-200.,-17.,d.x))*(1.-smoothstep(-20.,95.,d.y-.31*d.x));
    let fin=smoothstep(93.,243.,d.x);
    let stroke=sin(beat+.009*d.x);
    let undulation=tail*(22.*sin(beat+.024*d.x)+14.*cos(t*3.+d.x*.018));
    let q=d+vec2f(-wing*12.*stroke,wing*69.*stroke+undulation+fin*36.*sin(beat-1.6)+d.x*.065*sin(2.*t))+vec2f(285.,200.);
    if any(q<vec2f(.5)) || any(q>vec2f(549.5,377.5)){return vec4f(0);}
    let m=art(q+vec2f(1320,0));
    let fade=smoothstep(.0,.11,u)*(1.-smoothstep(.88,1.,u));
    let light=.96+.11*sin(.015*p.x+.02*p.y+3.*t);
    return vec4f(m.rgb*light,m.a)*fade;
}
fn flank(q:vec2f,pose:vec2f)->vec4f {
    return art(vec2f(0,1280)+q+vec2f(64,32)*(pose%vec2f(40,12)));
}
fn shoal(p:vec2f,u:f32,water:vec3f)->vec3f {
    let tile=vec2i((p-vec2f(1120,384))/32.);
    let clock=u*288.;
    let frame=i32(clock);
    var fish=water;
    var ids=vec4f(0);
    for(var j=0;j<28;j++){
        if j%4==0 {
            ids=textureLoad(layer,vec2i(((tile.y%9)*32+tile.x)*7+j/4,1953+2*frame+tile.y/9),0);
        }
        let id=round(ids[j%4]*255.)-1.;
        if id<0. {break;}
        let lookup=vec2f(id+.5,1664.5+clock);
        let position=art(lookup).bgra*255.;
        let d=p-vec2f(1024,0)-(position.xz+256.*position.yw)/32.;
        let a=textureLoad(layer,vec2i(32+i32(id),1664+frame),0).bgra;
        let b=textureLoad(layer,vec2i(32+i32(id),1665+frame),0).bgra;
        let state=mix(a,b,fract(clock));
        let scale=state.x*(255./190.);
        if dot(d,d)>961.*scale*scale {continue;}
        let pitch=state.y*(255./120.)-1.;
        let axis=vec2f(cos(pitch),sin(pitch));
        let q=vec2f(dot(d,axis),dot(d,vec2f(-axis.y,axis.x)))/scale+vec2f(32,16);
        if any(q<vec2f(.5)) || any(q>vec2f(63.5,31.5)){continue;}
        let turn=fract(a.z+fract(clock)*(fract(b.z-a.z+.5)-.5));
        let pose=vec2f(40.*turn,12.*fract(u*(43.+id%11.)+.374*id));
        let base=floor(pose);
        let k=fract(pose);
        let body=mix(mix(flank(q,base),flank(q,base+vec2f(1,0)),k.x),mix(flank(q,base+vec2f(0,1)),flank(q,base+vec2f(1)),k.x),k.y);
        let reflected=body.rgb+body.a*(water-vec3f(.036,.29,.4))*.39;
        fish+=(reflected-fish*body.a)*(.48+.51*state.w)*min(1.,scale*2.35);
    }
    return fish-water;
}
fn express(p:vec2f,clock:f32)->vec3f {
    let near=p.x>3210.;
    let x=p.x-select(2599.,3396.,near);
    let span=select(198.,320.,near);
    let progress=select(fract(clock+.154),fract(clock-.19),near);
    let dx=progress*1150.-x;
    let y=p.y-select(417.-.028*x+.00038*x*x,692.+.099*x+.000294*x*x+.000000775*x*x*x,near);
    let visible=smoothstep(0.,9.,x)*(1.-smoothstep(span-19.,span,x));
    let window=1.-smoothstep(2.4,3.8,abs(fract(dx/9.)-.5)*9.);
    let carriage=1.-smoothstep(16.,18.,abs(fract(dx/39.)-.5)*39.);
    let train=smoothstep(0.,6.,dx)*(1.-smoothstep(107.,111.,dx));
    let strip=exp(-y*y*.49)*train*(.17+.84*window*carriage);
    let haze=exp(-y*y*.032)*train;
    let lamp=vec2f(dx*.3,y*.5);
    return visible*(vec3f(.96,.72,.44)*(.27*strip+.036*haze)+vec3f(.48,.66,.85)*(.52*exp(-dot(lamp,lamp))+.082*exp(-.09*dot(lamp,lamp))));
}
fn paint(uv:vec2f,seconds:f32)->vec3f {
    let u=fract(seconds/24.);
    let t=u*6.2831853;
    let wide=textureDimensions(plate).x==3840u;
    let size=select(vec2f(3319.0244,2160.),vec2f(3840,1616),wide);
    let p=(uv-.5)*size+vec2f(1920,808);
    var f=textureSampleLevel(field,smp,p/vec2f(3840,1616),0);
    let crest=select(0.,f.a,p.y<840.);
    let spill=select(0.,f.g,p.x<3060. && p.y>0.);
    if p.x<3060. {f.g=0.;}
    if f.g>.001 {
        let tower=smoothstep(3410.,3580.,p.x)*(1.-smoothstep(3730.,3820.,p.x));
        f.g*=smoothstep(761.+116.*tower,847.+99.*tower,p.y);
    }
    if p.y<840. {f.a=0.;}
    if p.y>1615. {f.a*=1.-smoothstep(1616.,1860.,p.y);}
    let wind=squall(t+.00014*p.x);
    var offset=vec2f(0);
    var fracture=0.;
    if crest>.001 {
        let current=grain(vec2f(.53*p.x,1.48*p.y)+vec2f(1024.,-1024.)*u).rg-.5;
        let swell=grain(vec2f(.32*p.x,1.26*p.y)-vec2f(1024.,0.)*u).rg-.5;
        offset+=crest*vec2f(current.x*14.+swell.x*5.,swell.x*6.+current.y*1.17);
        fracture=crest*(current.y*.24+swell.y*.16);
    }
    var run=0.;
    if spill>.001 {
        let span=p.x-1860.;
        let drop=max(0.,p.y-max(0.,span*(.776-.000163*span)));
        let age=19.*(sqrt(drop+42.)-6.48074);
        let lane=p.x-25.*(1.-exp(-drop*.015))+.00016*drop*drop;
        let fall=grain(vec2f(lane*2.7,age*.83)-vec2f(0.,8192.)*u);
        let pulse=grain(vec2f(lane*.8,age)-vec2f(0.,10240.)*u);
        let flow=spill*smoothstep(0.,26.,drop);
        offset+=flow*vec2f(2.7*(pulse.r-.5)+.78*wind,3.1*(pulse.g-.5));
        run=flow*(.6*fall.b+.22*fall.a+.16*(pulse.g-.5)+.29*(fall.g-.5));
    }
    if f.b>.001 {
        offset=f.b*vec2f(5.6*wind+2.*sin(t*12.+.025*p.y),7.4*wind+2.*sin(t*17.+.025*p.x));
    }
    if f.a>.001 {
        let waves=grain(vec2f(p.x*1.35,p.y*8.)+vec2f(1024.,-3072.)*u).rg-.5;
        let shine=grain(vec2f(p.x*.62,p.y*5.)+vec2f(0.,2048.)*u).g-.5;
        offset+=f.a*vec2f(3.2*waves.y+2.*shine,1.3*waves.x+.63*shine);
    }
    if f.g>.001 {
        let swell=p.x*.009+p.y*.004+t*5.;
        let surge=grain(p*.49+vec2f(2048.,-1024.)*u).rg-.5;
        offset+=f.g*vec2f(33.*sin(swell)+12.*surge.x,31.*cos(swell)+14.*sin(t*8.+p.x*.02)+19.*surge.x+3.*surge.y);
    }
    var c=textureSampleLevel(plate,smp,uv+offset/size,0).rgb;
    if spill>.001 {
        c+=run*(c*.64+vec3f(.065,.14,.24));
    }
    if (p.x>2598. && p.x<2798. && p.y>390. && p.y<450.) || (p.x>3395. && p.x<3717. && p.y>670. && p.y<795.) {
        c+=express(p,u);
    }
    if f.r>.001 && p.y>100. && p.y<1100. {
        let ray=manta(p,fract(u+.57),t+3.5814156);
        let rays=grain(vec2f(.43*p.x,.14*p.y)+vec2f(1024.,0.)*u);
        let refraction=(rays.r-.5)*.12+(rays.g-.5)*.06;
        c+=f.r*c*(refraction+fracture);
        if p.x>=1120. && p.x<2144. && p.y>=384. && p.y<960. {
            c+=f.r*shoal(p,u,c);
        }
        c+=f.r*(ray.rgb-c*ray.a);
    }
    if p.x>510. && p.x<1345. && p.y>154. && p.y<1190. {
        let a=palm(p,t,vec2f(1140,588),1.);
        c=a.rgb+c*(1.-a.a);
    }
    if p.x>1820. && p.x<2330. && p.y>630. && p.y<1190. {
        let a=palm(p,t,vec2f(2222,891),.59);
        c=a.rgb+c*(1.-a.a);
    }
    if f.g>.002 {
        let foam=grain(p*vec2f(.9,1.12)+vec2f(4096.,-4096.)*u);
        let spray=grain(p*vec2f(1.87,1.35)+vec2f(8192.,3072.)*u);
        let head=smoothstep(.18,.36,c.b)*f.g;
        c+=vec3f(.47,.78,1.)*head*((foam.r-.4)*.115+(spray.g-.4)*.064+.21*smoothstep(.76,1.,spray.g*foam.g));
    }
    if p.x>2890. && p.y<960. {
        let bolt=exp(-19.*(1.-cos(t-2.2)))*(.69+.31*cos(20.*t))+.63*exp(-33.*(1.-cos(t-5.62)));
        let delta=(p-vec2f(3592,355))/vec2f(302.,275.);
        let glow=exp(-dot(delta,delta));
        c+=c*glow*(bolt*.42-.12);
    }
    if f.a>.01 {
        let cell=p/vec2f(80.,16.);
        let seed=grain(floor(cell)*13.761).rg;
        let life=fract(seed.x+u*19.);
        let r=length((fract(cell)-.5-(seed-.5)*.31)*vec2f(1.,1.12));
        let ring=(1.-smoothstep(.008,.066,abs(r-.299*life)))*(1.-life)*smoothstep(0.,.065,life);
        c+=f.a*ring*(c*.14+vec3f(.015,.028,.04));
    }
    let drizzle=grain(vec2f(.17*p.y+p.x+3.*wind,p.y)+vec2f(1024.,-19456.)*u).b;
    let rain=grain(vec2f(.224*p.y+p.x+7.*wind,p.y)*.79+vec2f(1024.,-27648.)*u).a;
    let strength=(.43+smoothstep(480.,2100.,p.x)*.55)*(.98+.25*wind);
    c+=vec3f(.55,.79,1.)*(drizzle*.084+rain*.12)*strength;
    return c;
}
