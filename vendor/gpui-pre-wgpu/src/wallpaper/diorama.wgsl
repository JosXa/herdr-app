struct Camera {
    viewport:vec4f,
    bounds:vec4f,
    clip:vec4f,
    motion:vec4f,
}
@group(0) @binding(0) var<uniform> cam:Camera;
@group(0) @binding(1) var linear:sampler;
@group(0) @binding(2) var surface:texture_2d<f32>;
@group(0) @binding(3) var plate:texture_2d<f32>;
struct Out {
    @builtin(position) pos:vec4f,
    @location(0) uv:vec2f,
    @location(1) color:vec3f,
    @location(2) @interpolate(flat) kind:u32,
    @location(3) param:vec3f,
    @location(4) @interpolate(linear) projected:vec2f,
    @location(5) origin:vec2f,
}
const tau=6.28318530718;
fn pulse(t:f32)->f32{
    return smoothstep(0.,0.07,t)*(1.-smoothstep(.07,.24,t))-.16*smoothstep(.19,.27,t)*(1.-smoothstep(.27,.34,t));
}
@vertex
fn vertex(@location(0) xyz:vec3f,@location(1) uv:vec2f,@location(2) color:vec3f,@location(3) effect:vec4f)->Out{
    let t=fract(cam.viewport.z);
    let s=t*tau;
    let k=u32(effect.x);
    let z=xyz.z;
    let home=xyz.xy*1400./z+vec2f(960,404);
    var xy=home;
    var rgb=color;
    let abc=effect.yzw;
    switch k {
        case 3u,5u,32u,34u,35u: {
            let f=fract(t-.000052*abc.x-abc.z*.00098);
            let wind=pulse(f)+.38*pulse(fract(f-.13))+.77*pulse(fract(f-.48))+.18*pulse(fract(f-.72))+.065*sin(s*9.+abc.x*.12);
            let a=wind*abc.z*.00065;
            let v=home-abc.xy;
            xy=abc.xy+vec2f(v.x*cos(a)-v.y*sin(a),v.x*sin(a)+v.y*cos(a));
        }
        case 6u: {
            let breathe=.5-.5*cos(s*5.-.33*sin(s));
            xy.y-=abc.x*breathe;
        }
        case 33u: {
            xy+=vec2f(abc.y*sin(s+abc.x),abc.z*cos(s*2.+abc.x));
            rgb*=.76+.24*cos(s+abc.x);
        }
        case 12u: {
            xy+=vec2f(sin(s*2.+abc.x)*abc.y,cos(s*3.+abc.x)*abc.z);
            rgb*=.58+.42*sin(s*3.+abc.x);
        }
        case 13u: {
            let age=fract(t*6.+abc.x);
            xy+=vec2f(sin(age*6.+s*2.)*5.*age,-age*abc.y);
            rgb*=sin(age*3.141593);
        }
        case 15u,16u,39u: {
            let progress=fract(t+abc.x);
            let dx=progress*3100.-720.;
            let x=dx+home.x;
            xy+=vec2f(dx, -0.000034*(x-1050.)*(x-1050.)+.034*(x-1050.));
        }
        case 17u,18u,19u: {
            let beat=s*4.+abc.x;
            xy+=vec2f(49.*sin(s+abc.x)+abc.y*(10.*sin(beat-abc.y*4.)+7.*cos(beat*2.-abc.y*6.+abc.x)),14.*sin(beat*.5)+5.*sin(beat));
            xy.x+=abc.z*3.7*sin(beat);
            xy.y+=abc.z*abc.z*2.7*cos(beat);
            rgb*=1.+.105*sin(beat);
        }
        case 20u: {
            let h=fract(t*abc.z+abc.x);
            xy+=vec2f(-110.*h,1000.*h);
        }
        case 21u: {rgb*=.76+.24*cos(s*abc.x+abc.y);}
        case 26u: {
            let f=fract(t*3.+abc.x);
            xy=abc.yz+(home-abc.yz)*(.15+f);
            rgb*=1.-f;
        }
        case 29u: {
            xy.x+=abc.x*(3.*sin(s*2.)-4.*sin(s*3.));
            xy.y+=abc.x*(6.*sin(s*2.)+2.*sin(s*5.));
        }
        case 30u: {
            let shut=1.-smoothstep(0.,.04,abs(fract(t*3.+.24)-.5));
            xy.y=mix(home.y,529.,shut);
        }
        default: {}
    }
    let eye=xyz.xy+(xy-home)*(z/1400.)-cam.motion.xy;
    let pixel=eye*(1400./z)+vec2f(960,404);
    let fitted=cam.bounds.xy+pixel/vec2f(1920,808)*cam.bounds.zw;
    let ndc=(fitted/cam.viewport.xy-.5)*vec2f(2,-2);
    return Out(vec4f(ndc*z,z-200.,z),uv,rgb,k,abc,uv,home);
}
fn noise(p:vec2f)->f32{
    let h=fract(p.xyx*vec3f(.1031,.103,.0973));
    let v=h+dot(h,h.yzx+33.33);
    return fract((v.x+v.y)*v.z);
}
@fragment
fn fragment(o:Out)->@location(0) vec4f{
    if any(o.pos.xy<max(cam.clip.xy,cam.bounds.xy))||any(o.pos.xy>=min(cam.clip.xy+cam.clip.zw,cam.bounds.xy+cam.bounds.zw)){discard;}
    let t=fract(cam.viewport.z)*tau;
    let k=o.kind;
    var c=o.color;
    let p=o.origin;
    var a=1.;
    switch k {
        case 0u,3u,6u,7u,8u,9u: {
            var uv=o.projected;
            if k==7u {
                let f=p.y*.41+p.x*.027;
                let wave=sin(f+3.*t+.55*sin(p.x*.08+t))+cos(f*2.7-t*5.+p.x*.05)*.44;
                uv+=vec2f(.47*wave,.23*sin(f*1.9-t*3.))/vec2f(1920,808);
                c*=1.+.045*wave;
                c+=vec3f(.041,.062,.078)*smoothstep(1.15,1.43,wave);
            }
            if k==8u {
                uv=p/vec2f(1920,808);
                uv.x+=.004*sin(t)*max(0.,1.-dot(o.uv,o.uv));
            }
            c*=textureSampleLevel(surface,linear,uv,0.).rgb;
            if k==9u {c*=1.+.13*sin(t*19.)+.06*sin(t*37.);}
        }
        case 1u: {c*=textureSampleLevel(plate,linear,o.projected,0.).rgb;}
        case 2u,5u,15u,29u: {
            let grain=noise(floor(p*1.95));
            let amber=exp(-dot((p-vec2f(300,473))/vec2f(246,175),(p-vec2f(300,473))/vec2f(246,175)));
            let edge=exp(-abs(p.x-530.)*.016-abs(p.y-430.)*.009)+exp(-abs(p.x-76.)*.013-abs(p.y-421.)*.01);
            c*=.96+.08*grain;
            if k!=15u {c+=vec3f(.085,.035,.01)*(amber+.91*edge);}
            if k==5u {
                c+=vec3f(.054,.079,.095)*max(0.,(p.y-508.)*.003)*grain;
                c+=vec3f(.092,.04,.018)*edge;
            }
        }
        case 10u,11u,12u,13u,16u,18u,23u,32u,33u: {
            let q=dot(o.uv,o.uv);
            c*=max(0.,exp(-q*5.)-.007);
            if k==11u {c*=.89+.12*sin(t*17.+o.param.x)+.05*cos(t*41.+o.param.x);}
            if k==23u {c*=.73+.27*cos(t*2.+o.param.x);}
            a=0.;
        }
        case 14u: {
            let q=textureSampleLevel(surface,linear,o.uv,0.).rgb;
            c*=q;
        }
        case 17u: {
            a=0.;
            c*=.58;
        }
        case 19u: {
            let u=o.param.z;
            let v=o.uv.y;
            let edge=pow(abs(u),6.)+pow(1.-v,8.)+.7*pow(v,8.);
            let scatter=.5+.5*cos(24.*acos(clamp(u,-1.,1.))+v*3.+.24*sin(4.*t+o.param.x));
            a=.27+.25*edge+.08*scatter;
            c*=vec3f(.63,.91,1.07)*(.45+.28*edge+.13*scatter);
            c+=vec3f(.18,.22,.30)*pow(scatter,10.)*v;
        }
        case 20u,26u: {a=0.;}
        case 27u: {
            let q=textureSampleLevel(plate,linear,o.uv,0.).rgb;
            let mist=smoothstep(3400.,17000.,1./o.pos.w);
            c*=q*(1.15-.4*mist);
            c+=vec3f(.115,.166,.25)*mist;
            c+=vec3f(.014,.03,.063)*smoothstep(280.,605.,p.y);
        }
        case 28u: {
            let stone=textureSampleLevel(plate,linear,(vec2f(3.,662.)+fract(o.uv)*vec2f(376.,142.))/vec2f(1920,808),0.).rgb;
            let dy=p.y-683.;
            let rough=noise(floor(p*vec2f(.086,1.48)));
            let wave=sin(p.x*.047+dy*.94+t*5.)+.54*sin(p.y*2.17-p.x*.08-t*3.);
            let shift=vec2f(15.*(rough-.5)+3.*wave,12.*(stone.g-.32)+2.4*wave);
            let probe=vec2f(p.x,620.+dy*1.19)+shift;
            let reflectance=textureSampleLevel(surface,linear,probe/vec2f(1920,808),0.).rgb;
            let shade=smoothstep(0.,38.,dy);
            let wet=.19+.59*smoothstep(.22,.44,stone.g)+.12*wave;
            c=stone*vec3f(.11,.14,.21)+wet*reflectance*vec3f(.91,.82,.84);
            c*=mix(.45,1.,shade);
        }
        case 34u: {
            let wet=textureSampleLevel(plate,linear,o.uv,0.).rgb;
            let warm=exp(-abs(p.y-417.)*.009-min(abs(p.x-530.),abs(p.x-80.))*.008);
            c*=.27+wet.g*1.26;
            c+=vec3f(.042,.095,.115)*pow(wet.g,3.)*1.45;
            c+=vec3f(.44,.16,.017)*warm*wet.g;
        }
        case 35u: {
            let f=(p-vec2f(o.param.x,421.))/vec2f(24,43);
            let hot=max(0.,1.-dot(f,f)*.75);
            let paper=.95+.1*noise(floor(p*2.));
            c*=paper*vec3f(.66+.58*hot,.43+.86*hot,.42+.93*hot);
        }
        case 36u: {
            c*=textureSampleLevel(plate,linear,o.uv,0.).rgb;
        }
        case 39u: {
            let rail=textureSampleLevel(plate,linear,o.uv,0.).rgb;
            c*=rail;
            c+=vec3f(.34,.18,.05)*smoothstep(.41,.84,rail.r);
            let x=p.x+fract(cam.viewport.z+o.param.x)*3100.-720.;
            c+=vec3f(.04,.087,.13)*pow(.5+.5*cos(.029*x),12.);
        }
        case 37u,38u: {
            let wood=k==37u;
            let uv=select(vec2f(387.,662.),vec2f(3.,515.),wood)+fract(o.uv)*vec2f(376.,141.);
            c*=textureSampleLevel(plate,linear,uv/vec2f(1920,808),0.).rgb;
            let glow=exp(-abs(p.y-440.)*.012-min(abs(p.x-530.),abs(p.x-80.))*.008);
            c+=vec3f(.13,.057,.01)*glow;
        }
        case 31u: {
            let q=dot(o.uv,o.uv);
            c*=max(0.,exp(-q*4.)-.019)*(.74+.22*sin(t*4.));
            a=0.;
        }
        default: {}
    }
    if cam.motion.w==1. {
        let u=clamp(log2(1./(o.pos.w*750.))*.23,0.,1.);
        return vec4f(mix(vec3f(.97,.64,.34),vec3f(.07,.15,.29),u),1.);
    }
    return vec4f(c*cam.viewport.w,a);
}
