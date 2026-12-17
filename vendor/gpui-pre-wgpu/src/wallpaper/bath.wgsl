struct Params { size: vec2f, seconds: f32, dim: f32, bounds: vec4f, clip: vec4f }
@group(0) @binding(0) var<uniform> u: Params;
@group(0) @binding(1) var edge: sampler;
@group(0) @binding(2) var tile: sampler;
@group(0) @binding(3) var plate: texture_2d<f32>;
@group(0) @binding(4) var field: texture_2d<f32>;
const size = vec2f(5120,2160);
const tau = 6.28318530718;
const warm = vec3f(1,.56,.25);
const ice = vec3f(.49,.69,.97);
fn quad(id:u32)->vec2f {
    return array<vec2f,6>(vec2f(-1,-1),vec2f(1,-1),vec2f(1,1),vec2f(-1,-1),vec2f(1,1),vec2f(-1,1))[id];
}
@vertex fn sceneV(@builtin(vertex_index) id:u32)->@builtin(position) vec4f {
    return vec4f(quad(id),0,1);
}
fn noise(p:vec2f)->vec4f {
    return textureSampleLevel(field,tile,p/256,0);
}
fn sampleArt(p:vec2f)->vec3f {return textureSampleLevel(plate,edge,p/size,0).rgb;}
fn bell(d:vec2f,r:vec2f)->f32 {
    let b=d/r;
    return exp2(-dot(b,b));
}
fn arc(t:f32)->vec2f {return vec2f(cos(t),sin(t));}
fn flick(t:f32)->f32 {return sin(5*t)+.45*sin(13*t+2)+.18*sin(39*t);}
fn breath(t:f32)->f32 {return cos(t*5+.42*sin(t*2))*.5+.5;}
fn train(p:vec2f,base:vec3f)->vec3f {
    let rail=634.-.292*(p.x-2540.);
    let h=rail-p.y;
    let x=p.x-(2460.+(u.seconds-4.)*31.);
    let platforms=smoothstep(2544,2551,p.x)*(1-smoothstep(2878,2884,p.x));
    let end=min(x,112.-x);
    let shell=smoothstep(-1,1,end-.09*(h-5)*(h-5))*smoothstep(-1,1,h)*(1-smoothstep(9,11,h));
    let panel=fract(x/28.);
    let seam=smoothstep(0,.1,min(panel,1-panel));
    let glass=smoothstep(.04,.25,fract(x/5.6))*(1-smoothstep(.6,.81,fract(x/5.6)));
    let rows=smoothstep(2,4,h)*(1-smoothstep(6,7.5,h));
    let cab=vec3f(.064,.118,.185)*(.7+seam*.3)+vec3f(.6,.53,.35)*glass*seam*rows*(.6+.23*sin(111.*floor(x/5.6)));
    let beam=p-vec2f(p.x-x+110.,rail-4.);
    let front=vec3f(.94,.78,.51)*(bell(beam,vec2f(3,2))+.28*bell(beam,vec2f(18,9)));
    let tail=vec3f(.91,.18,.04)*bell(vec2f(x-2,h-4),vec2f(2.7,1.9));
    return mix(base,mix(base,cab,shell)+front+tail,platforms);
}
fn mist(p:vec2f,a:f32)->f32 {
    let s = p/vec2f(187,121);
    let v = s+noise(s*.63+arc(a)).xy*1.55;
    let n=noise(v+arc(2*a)*1.62).r*.52+noise(v*2.39+arc(3*a)*2.5).g*.29+noise(v*5.2+arc(4*a)*3).b*.135+noise(v*11+arc(6*a)*4).a*.055;
    return smoothstep(.19,.89,n);
}
fn billow(p:vec2f,phase:f32,a:f32)->f32 {
    let flow=p/vec2f(103,64)+vec2f(.81*sin(2*a+p.y*.006),phase*3.6);
    let wind=noise(flow*.75+arc(a)).rg;
    return noise(flow*1.5+wind*1.27).r*.68+noise(flow*3.+wind*2.9).g*.32;
}
fn ripple(p:vec2f,t:f32)->vec2f {
    let r=length(p*vec2f(1,4.8));
    let d=r-128*t+2.6*sin(.07*p.x+.012*r);
    let env=exp2(-d*d/870)*smoothstep(0,.08,t)*(1-smoothstep(.12,1.93,t))*.54;
    return vec2f(cos(.23*d),sin(.23*d))*env;
}
@fragment fn sceneF(@builtin(position) px:vec4f)->@location(0) vec4f {
    if any(px.xy<u.clip.xy) || any(px.xy>=u.clip.zw) { discard; }
    let p=(px.xy-u.bounds.xy)/u.bounds.zw*size;
    let a=tau*(u.seconds/24);
    let x=p.x;
    let y=p.y;
    let b=breath(a);
    let dt=fract(u.seconds/8)*8;
    let fall=clamp(dt-1.3,0,.265);
    let rise=vec2f(2.4,-12)*b;
    var uv=p;
    var glint=0.;
    if x>2400 && x<3750 && y>795 && y<1755 {
        let forehead=905+max(0.,3195-x)*1.21+max(0.,2940-x)*.98;
        let shoulder=1450+.00093*(x-2890)*(x-2890);
        let outline=min(forehead,shoulder);
        let hold=smoothstep(outline-38,outline+104,y)*(1-smoothstep(3540,3685,x))*smoothstep(2420,2790,x)*(1-smoothstep(1550,1755,y));
        let chest=bell(p-vec2f(3140,1500),vec2f(475,432));
        uv-=hold*(rise*(.42+.58*chest)+vec2f(-4.3,0)*chest*b);
    }
    let shore=mix(1645.,1621.,smoothstep(1200,2010,x))+143*smoothstep(2200,2460,x)-27*smoothstep(4700,5140,x);
    if y>shore {
        let depth=smoothstep(0,145,y-shore);
        let scale=vec2f(.008,.066);
        let w=p*scale;
        let n=noise(w*.45+arc(a*2)*2.1);
        let m=noise(w+arc(a*3)*3.1+n.zw*.57);
        let c=noise(w*2.3+arc(a*4)*4.2);
        let swell=(n.rg-.5)*1.8+(m.rg-.5)*.81+(c.rg-.5)*.26;
        uv+=vec2f(12,2.75)*swell*depth;
        glint=depth*(m.b-.5)*.3;
        if abs(x-3392)<390 {
            let ring=ripple(p-vec2f(3392,1792),dt-1.565);
            uv.y+=ring.x*4.8;
            glint+=ring.y;
        }
    }
    if x>2520 && x<2680 && y>1134 && y<1360 {
        let f=p-vec2f(2610,1146);
        let shift=noise(vec2f(f.x*.21+f.y*.066,f.y*.056-u.seconds*256/24));
        let mask=bell(vec2f(f.x+f.y*.31,f.y-102),vec2f(29,86))*smoothstep(0,22,f.y)*smoothstep(2520,2552,x)*(1-smoothstep(1310,1360,y))*(1-smoothstep(2644,2680,x));
        uv.y-=shift.r*12*mask;
        glint+=mask*(shift.g-.5)*.65;
    }
    var col=sampleArt(uv);
    if x>2544 && x<2884 && y>468 && y<685 {
        col=train(p,col);
    }
    col+=glint*(col*.46+vec3f(.06,.081,.099));
    {
        let glow=bell(p-vec2f(4634,480),vec2f(356,420));
        let f=flick(a)*.049;
        col+=glow*f*(col+warm*.54);
        col+=bell(p-vec2f(4610,2040),vec2f(500,176))*f*col;
        let resp=breath(a-.11)-.5;
        let eyes=bell(p-vec2f(3860,1108),vec2f(176,126))+bell(p-vec2f(4150,1004),vec2f(181,119));
        col+=eyes*resp*(col*.43+warm*.107);
        col+=bell(p-vec2f(3640,1180),vec2f(122,201))*resp*warm*.042;
        col+=bell(p-vec2f(417,881),vec2f(110,110))*ice*(.013*sin(9*a)+.007*sin(27*a));
        col+=bell(p-vec2f(700,1130),vec2f(367,188))*col*.026*flick(a+1);
    }
    if abs(x-3392)<22 && y>1590 && y<1820 {
        let tip=vec2f(3392,1620)+vec2f(-.66,-7.35)*b;
        let radius=7.6*smoothstep(0,1.3,dt);
        let d=(p-tip-vec2f(0,radius+2380*fall*fall))/vec2f(1,1.28+fall*1.8);
        let mask=1-smoothstep(radius-.9,radius+.9,length(d));
        let spec=bell(d-vec2f(-.36,.41)*radius,vec2f(1.5));
        let rim=smoothstep(.57,1,length(d)/max(radius,.1));
        let glass=sampleArt(tip-d*3)*.51+vec3f(.55,.69,.92)*(spec+rim*clamp(.24+d.y*.055,0,.76));
        col=mix(col,glass,mask*smoothstep(0,2,radius)*(1-smoothstep(.26,.265,fall)));
        col+=warm*.46*bell((p-vec2f(3392,1792))/vec2f(7,3),vec2f(1))*exp2(-pow(abs(dt-1.57)*18,2));
    }
    {
        let bank=bell(p-vec2f(2130,1502),vec2f(850,170));
        let steam=bell(p-vec2f(3444,1780),vec2f(1810,176));
        if bank+steam>.005 {
            let phase=fract(u.seconds/8.);
            let rolling=mix(billow(p,phase,a),billow(p,fract(phase+.5),a),.5+.5*cos(3*a));
            let n=mist(p,a)*(.44+rolling*1.24);
            col=mix(col,ice,bank*n*.18);
            col=mix(col,mix(ice,vec3f(.88,.7,.58),smoothstep(2800,4340,x)),steam*n*.177);
        }
        let ex=fract((5*a+.42*sin(2*a))/tau);
        let plume=p-vec2f(3557,1186)-vec2f(367*ex,134*ex-673*ex*ex);
        let cold=bell(plume,vec2f(12+194*ex,9+148*ex));
        if cold>.002 {
            col=mix(col,vec3f(.88,.77,.71),cold*.32*smoothstep(.025,.19,ex)*(1-smoothstep(.16,.57,ex))*(.36+.64*mist(plume*3.1,a)));
        }
    }
    return vec4f(col*u.dim,1);
}
fn hash(id:u32)->f32 {
    var v=id*747796405u+2891336453u;
    v=((v>>((v>>28u)+4u))^v)*277803737u;
    return f32((v>>22u)^v)/4294967296.;
}
struct Flake {
    @builtin(position) pos: vec4f,
    @location(0) d: vec2f,
    @location(1) color: vec4f,
    @location(2) depth:f32,
}
@vertex fn snowV(@builtin(vertex_index) id:u32,@builtin(instance_index) i:u32)->Flake {
    let k=i*7u;
    let z=pow(hash(k),3.7);
    let t=u.seconds/24;
    let phase=tau*hash(k+1);
    let loops=1+floor(z*3+hash(k+2));
    let s=tau*(t*loops)+phase;
    let xpos=hash(k+3)*5590-235;
    let y=fract(hash(k+4)+t*loops)*2270-55;
    let x=xpos+(28+128*z)*sin(s)+sin(3*s+phase)*(9+21*z)+66*sin(tau*t+y*.001);
    let rad=(1.7+z*4.6+pow(z,14)*19)*(.65+.6*hash(k+5));
    let q=quad(id);
    let p=vec2f(x,y)+q*vec2f(rad,rad+loops*.82);
    let lit=bell(vec2f(x,y)-vec2f(4620,541),vec2f(515,648))+bell(vec2f(x,y)-vec2f(617,1078),vec2f(546,376));
    let rgb=mix(vec3f(.74,.85,1),vec3f(1,.71,.43),lit);
    let alpha=(.23+.46*hash(k+6))*(.86+.14*cos(s*5))*(1-pow(z,8)*.82);
    let pixel=u.bounds.xy+p/size*u.bounds.zw;
    return Flake(vec4f((pixel/u.size*2-1)*vec2f(1,-1),0,1),q,vec4f(rgb*u.dim,alpha),z);
}
@fragment fn snowF(f:Flake)->@location(0) vec4f {
    if any(f.pos.xy<u.clip.xy) || any(f.pos.xy>=u.clip.zw) { discard; }
    let p=(f.pos.xy-u.bounds.xy)/u.bounds.zw*size;
    let x=p.x;
    let y=p.y;
    let roof=422+x*.56;
    let head=561+max(0.,3360-x)*1.07+max(0.,3810-x)*.39;
    let far=smoothstep(1190,1420,x)+1-smoothstep(roof-136,roof,y);
    let back=min(min(far,1.),1-smoothstep(head-182,head,y))*(1-smoothstep(1470,1640,y));
    let fade=mix(back,1.,smoothstep(.15,.55,f.depth));
    let alpha=f.color.a*fade*(1-smoothstep(.08,1.,length(f.d)));
    return vec4f(f.color.rgb*alpha,alpha);
}
