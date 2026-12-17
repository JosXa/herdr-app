struct Scene {
    frame: vec4f,
    bounds: vec4f,
    clip: vec4f
}
@group(0) @binding(0) var<uniform> scene: Scene;
@group(0) @binding(1) var linear: sampler;
@group(0) @binding(2) var paths: texture_2d<f32>;
@group(0) @binding(3) var artwork: texture_2d<f32>;
@group(0) @binding(4) var cover: texture_2d<f32>;
@group(0) @binding(5) var layer: texture_2d<f32>;
const extent = vec2f(1933,814);
const tau = 6.28318530718;
const drops = array<vec3f,8>(
    vec3f(1295,141,3.2),vec3f(673,346,9.7),vec3f(1550,472,14.6),vec3f(555,123,18.1),
    vec3f(1287,563,24),vec3f(398.39,378.59,0),vec3f(1547.87,533.31,13),vec3f(1280.88,169.85,23)
);

fn point(k:u32, n:u32) -> vec2f {
    let row = scene.frame.z*30.;
    let x = k*97u+n;
    let a = textureLoad(paths,vec2u(x,u32(row)%840u),0);
    let b = textureLoad(paths,vec2u(x,(u32(row)+1u)%840u),0);
    var xy = mix(a,b,fract(row));
    if k==2u && abs(a.w-b.w)>.5 { xy=a; }
    return ((xy.xz+256.*xy.yw)*(255./20000.)-.95)*extent;
}

fn depthOf(k:u32) -> f32 {
    let t = scene.frame.z*tau/28.;
    if k==2u { return .54+.19*cos(t); }
    return select(.79,.73,k==1u)+.16*cos(2.*t+2.*f32(k));
}

struct Vertex {
    @builtin(position) pos: vec4f,
    @location(0) uv: vec2f,
    @location(1) body: vec4f
}

@vertex fn rig(@builtin(vertex_index) n:u32, @builtin(instance_index) index:u32) -> Vertex {
    let k=2u-index;
    let corner=array<u32,6>(0,33,1,33,34,1)[n%6u];
    let col=n/192u+corner/33u;
    let row=n/6u%32u+corner%33u;
    let center=point(k,col);
    let tangent=normalize(point(k,min(col+1u,96u))-point(k,max(col,1u)-1u));
    let normal=vec2f(-tangent.y,tangent.x);
    let x=f32(col)*1253./96.;
    let y=mix(vec3f(2,412,812)[k],vec3f(410,810,1253)[k],f32(row)/32.);
    let s=(x-35.)/1200.;
    let across=(y-vec3f(210,603,1008)[k])/1200.;
    let t=scene.frame.z*tau/28.;
    let beat=vec3f(18,23,15)[k];
    let phase=beat*t+tau*(.25*sin(3.*t+f32(k))+.17*cos(5.*t)+f32(k)*.3);
    let wave=phase-6.5*s;
    let fin=clamp((abs(across)-.056)*11.,0.,1.)*exp(-pow(abs((s-.205)/.125),4.));
    let fan=sin(phase-abs(across)*9.+sign(across)*.65);
    let lateral=across*(1.+fin*(.23*fan-.09)+.035*sin(wave));
    let longitudinal=fin*.033*cos(phase-abs(across)*9.+sign(across)*.65);
    let coord=center+vec3f(342,223,295)[k]*(normal*lateral+tangent*longitudinal);
    let pixel=scene.bounds.xy+coord/extent*scene.bounds.zw;
    return Vertex(vec4f(pixel/scene.frame.xy*vec2f(2,-2)+vec2f(-1,1),0,1),(vec2f(x,y)+.5)/1254.,vec4f(depthOf(k),across,s,.14*sin(wave)));
}

fn wash(p:vec2f,t:f32) -> f32 {
    let k = p*.055;
    let a = sin(k.x+.63*k.y-7*t+sin(k.y*.74+2*t));
    let b = cos(k.y-.82*k.x+5*t+cos(k.x*.56-3*t));
    let c = sin(k.y*1.83+k.x*.67+3*t);
    let net = min(abs(a+b*.78),abs(b+c*.87));
    return exp(-net*net*45.)+.32*(a+b);
}

@fragment fn scales(v:Vertex) -> @location(0) vec4f {
    let p = (v.pos.xy-scene.bounds.xy)/scene.bounds.zw*extent;
    let depth = v.body.x;
    let albedo = textureSample(artwork,linear,v.uv);
    let roll = v.body.y*6.+v.body.w;
    let light = exp(-distance(p,vec2f(200,414))*.004);
    let tint = mix(vec3f(.43,.64,.91),vec3f(.84,.88,1.),depth)+light*vec3f(.95,.32,-.22);
    let gloss = wash(p,scene.frame.z*tau/28.);
    let shade = (.49+.43*depth)*(.94-.48*roll*roll+.19*gloss);
    let strength = smoothstep(-.05,.84,depth);
    return vec4f(albedo.rgb*tint*shade*strength,albedo.a*strength);
}

@vertex fn screen(@builtin(vertex_index) n:u32) -> @builtin(position) vec4f {
    return vec4f(f32(n&1u)*4.-1.,f32(n>>1u)*4.-1.,0,1);
}

fn wave(p:vec2f,t:f32) -> vec2f {
    let a = sin(.063*p.y+.022*p.x+9*t+sin(.031*p.x-3*t));
    let b = sin(.038*p.y-.043*p.x-6*t+sin(.013*p.y+5*t));
    let c = cos(.112*p.y+.015*p.x-13*t+b);
    let d = sin(.17*p.y-.052*p.x+16*t+a);
    return vec2f(.28*a-.51*b+.09*c-.11*d, .83*a+.58*b+.44*c+.27*d);
}

@fragment fn pond(@builtin(position) pos:vec4f) -> @location(0) vec4f {
    if any(pos.xy<scene.clip.xy) || any(pos.xy>=scene.clip.zw) { discard; }
    let uv = (pos.xy-scene.bounds.xy)/scene.bounds.zw;
    let p = uv*extent;
    let t = scene.frame.z*tau/28.;
    let orig = textureSampleLevel(artwork,linear,uv,0);
    var slope = wave(p,t);
    var shine = 0.;
    for (var i = 0; i<8; i++) {
        let drop = drops[i];
        let age = fract((scene.frame.z-drop.z)/28.)*28.;
        if age<2.4 {
            let r = p-drop.xy;
            let d = length(r);
            let dir = r/max(1.,d);
            let x = d-153.*age+dot(slope,dir)*1.6;
            let spread = 8.+age*15.;
            let broken = .69+.31*sin(.074*r.x+.048*r.y+2.6*slope.x+age*2.);
            let env = exp(-x*x/(spread*spread))*smoothstep(0.,.14,age)*(1.-smoothstep(.12,2.4,age))*broken/(1.+age);
            let ripple = env*sin(.29*x-.0018*x*x-6.*age);
            slope += 4.7*ripple*dir;
            shine += max(0.,ripple)*(.11+.13*abs(dot(dir,vec2f(.88,.47))+.24*slope.y));
        }
    }
    for (var i=0u; i<3u; i++) {
        let head = point(i,3u);
        let r = p-head;
        let d = length(r);
        let lift = exp(-d*d*.000053)*depthOf(i);
        let axis = normalize(point(i,17u)-head);
        let trailing = dot(axis,r);
        let wake = r-axis*.68*max(0.,trailing);
        let front = length(wake)+.19*trailing;
        let face = wake/max(length(wake),1.);
        let bow = exp(-.00055*(front-32.)*(front-32.))*lift*lift;
        let curl = sin(.206*front+.61*slope.y+sin(11*t)) * bow;
        slope += r*.031*lift+face*curl*2.7;
        shine += .018*lift+.057*max(0.,curl)*abs(face.x-.42*face.y);
    }
    slope *= orig.a;
    let reflection = textureSampleLevel(artwork,linear,uv+3.1*slope/extent,0).rgb;
    let visible = textureSampleLevel(cover,linear,uv,0).r;
    let body = textureSampleLevel(layer,linear,(pos.xy+.33*slope/extent*scene.bounds.zw)/scene.frame.xy,0)*visible;
    let amber = exp(-distance(p,vec2f(211,447))*.006);
    let glint = mix(vec3f(.44,.8,1.),vec3f(1.7,.73,.24),amber);
    var color = reflection*(1.-body.a*.21)+body.rgb*.91;
    let spark = max(0.,dot(slope,vec2f(.71,.55))-.98);
    let glitter = min(.19,spark*spark*.23)*(.28+amber+body.a*.48);
    color += glint*orig.a*(shine+.004*dot(slope,slope)+glitter);
    return vec4f(color*scene.frame.w,1.);
}
