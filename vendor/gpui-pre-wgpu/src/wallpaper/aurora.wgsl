struct Scene { frame: vec4f, bounds: vec4f, clip: vec4f }
@group(0) @binding(0) var<uniform> scene: Scene;
@group(0) @binding(1) var linear: sampler;
@group(0) @binding(2) var plate: texture_2d<f32>;
@group(0) @binding(3) var fields: texture_2d<f32>;
@group(0) @binding(4) var sky: texture_2d<f32>;
const tau = 6.28318530718;
@vertex fn vert(@builtin(vertex_index) n:u32) -> @builtin(position) vec4f {
    return vec4f(f32(n&1u)*4-1,f32(n>>1u)*4-1,0,1);
}
fn sq(x:f32) -> f32 { return x*x; }
fn paint(p:vec2f) -> vec3f {
    return textureSampleLevel(plate,linear,p/vec2f(textureDimensions(plate)),0).rgb;
}
fn veil(p:vec2f) -> vec3f {
    return textureSampleLevel(sky,linear,p/vec2f(textureDimensions(sky)),0).rgb;
}
fn curtains(p:vec2f, u:vec2f, a:f32, scale:f32, margin:f32) -> vec3f {
    let x = u.x-.13*u.y+.00000018*sq(u.x-1840.)*u.y;
    let sweep = sin(.009*x-a+.6*sin(.016*x-2.*a));
    let bend = .012*x-2.*a+.9*sweep;
    let fold = sin(.046*x-3.*a+1.6*sin(bend));
    let dx = 13.*sweep+5.*sin(bend)+2.4*fold;
    let dy = 9.*sin(.007*x-a+.004*u.y)+4.8*cos(bend)+1.4*fold;
    let base = veil(p);
    let moved = veil(p+vec2f(dx,dy)*scale*min(1.,margin/36.));
    let ray = x+dx+8.*sin(bend)+6.*cos(.033*x-2.*a);
    let silk = .085*sin(.097*ray-4.*a)+.044*sin(.219*ray-7.*a)+.023*sin(.41*ray-9.*a);
    let light = .14*sin(.014*x-2.*a+.9*fold)+.094*cos(.025*x-3.*a)+silk;
    let radiance = max(moved-vec3f(.045,.13,.31),vec3f(0));
    return .87*(moved-base)+light*radiance+vec3f(.023,.042,.048)*silk;
}
fn strata(p:vec2f, u:vec2f, t:f32, scale:f32, weight:f32) -> vec3f {
    let depth = smoothstep(626.,1160.,u.y);
    let bank = smoothstep(1880.,2060.,u.x)*smoothstep(733.,912.,u.y);
    let drift = (11.+depth*21.+bank*18.)*scale*weight;
    let phase = fract(t*3.+.0011*u.x+.002*u.y+.064*sin(u.x*.018+tau*t));
    let turn = tau*t+.012*u.x+.021*u.y;
    let curl = vec2f(5.5*sin(turn)+2.4*cos(2.*turn),4.6*cos(turn-.018*u.x)+1.6*sin(.037*u.x+tau*t*2.));
    let q = p+(curl*(1.-.72*bank)+vec2f(8.*sin(tau*t+.003*u.x),0)*bank)*weight*scale;
    let v = drift*vec2f(1,-.054);
    return mix(paint(q+(phase-.5)*v),paint(q+(fract(phase+.5)-.5)*v),sq(cos(phase*tau*.5)));
}
fn vapor(tea:vec2f, a:f32) -> f32 {
    let h = -tea.y;
    let rise = .038*h-5.*a;
    let slow = .021*h-3.*a;
    let bend = rise+.63*sin(slow)+.26*cos(.061*h-8.*a);
    let spread = smoothstep(0.,110.,h);
    let mid = -7.-.084*h+(5.+13.*spread)*sin(bend)+8.*spread*cos(slow);
    let width = 8.5+.09*h+2.6*cos(2.*bend)+1.4*sin(slow);
    let d = (tea.x-mid)/width;
    let strand = .51*sin(.057*h-7.*a)+.34*cos(slow);
    let lace = .56*exp(-sq((d-strand)*3.9))+.32*exp(-sq((d+.7*strand+.49)*2.7));
    let mist = .41*exp(-sq(d*.82))+lace+.17*exp(-sq((d-.7)*8.));
    let density = .84+.19*sin(.047*h-6.*a)+.11*cos(.085*h-11.*a);
    return mist*density*smoothstep(0.,7.,h)*(1.-smoothstep(34.,119.,h));
}
@fragment fn frag(@builtin(position) coord:vec4f) -> @location(0) vec4f {
    if any(coord.xy<scene.clip.xy) || any(coord.xy>=scene.clip.zw) { discard; }
    let uv = (coord.xy-scene.bounds.xy)/scene.bounds.zw;
    let extent = vec2f(textureDimensions(plate));
    let wide = extent.x>3400.;
    let scale = select(1.2178,1.,wide);
    let p = uv*extent;
    let u = p/scale+select(vec2f(397,0),vec2f(0),wide);
    let t = fract(scene.frame.z/24.);
    let a = tau*t;
    let f = textureSampleLevel(fields,linear,uv,0);
    var c = paint(p);
    if f.r>0. {
        c += f.r*curtains(p,u,a,scale,f.a*255.);
    }
    if f.g>0. {
        c = strata(p,u,t,scale,f.g);
    }
    let tea = (p-select(vec2f(1579,1170),vec2f(1691,962),wide))/scale;
    if abs(tea.x*scale)<85. && tea.y<0. && tea.y> -213. {
        c += veil(tea*scale+vec2f(88,270))-paint(p);
        c += vec3f(.35,.25,.19)*vapor(tea,a);
    }
    let wick = (p-select(vec2f(1140,999),vec2f(1341,825),wide))/scale;
    let breath = .51*sin(13.*a+sin(7.*a))+.24*sin(27.*a)+.16*cos(41.*a)+.09*sin(63.*a);
    let draft = 3.6*sin(9.*a+.85*sin(5.*a))+1.9*sin(17.*a)+.78*cos(37.*a);
    if abs(wick.x)<26. && wick.y> -86. && wick.y<0. {
        let hot = smoothstep(0.,61.,-wick.y)*(1.-smoothstep(66.,86.,-wick.y))*(1.-smoothstep(10.,26.,abs(wick.x)));
        c = paint(p+vec2f(.72*draft,4.6*breath)*hot*scale);
    }
    if dot(wick,wick)<250000. {
        let glow = exp(-dot(wick,wick)/14800.);
        let bounce = exp(-sq(wick.x/272.)-sq((wick.y-164.)/136.))*smoothstep(.03,.24,c.r-c.b);
        c += .5*breath*(glow*vec3f(.077,.058,.021)+bounce*c*vec3f(.085,.091,.063));
    }
    return vec4f(saturate(c)*scene.frame.w,1.);
}
