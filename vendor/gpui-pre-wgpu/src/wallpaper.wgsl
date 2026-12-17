struct Cutout {
    atlas: vec4f,
    origin_pivot: vec4f,
    response: vec4f,
}

struct Scene {
    screen: vec4f,
    bounds: vec4f,
    clip: vec4f,
    extent: vec4f,
    particles: array<vec4f, 64>,
    cutouts: array<Cutout, 64>,
}

@group(0) @binding(0) var<uniform> scene: Scene;
@group(0) @binding(1) var linear_filter: sampler;
@group(0) @binding(2) var painting: texture_2d<f32>;
@group(0) @binding(3) var motion: texture_2d<f32>;
@group(0) @binding(4) var lighting: texture_2d<f32>;
@group(0) @binding(5) var leaves: texture_2d<f32>;

struct Vertex {
    @builtin(position) pos: vec4f,
    @location(0) uv: vec2f,
    @location(1) @interpolate(flat) effect: vec3f,
}

fn gust(t: f32, start: f32, rise: f32, release: f32) -> f32 {
    let dt = t-start;
    return smoothstep(-rise,0.,dt)*(1.-smoothstep(0.,release,dt));
}

fn sway(response: vec4f) -> f32 {
    let t = fract((scene.screen.z-response.y)/16.)*16.;
    let breeze = gust(t,2.1,1.3,2.1)+.52*gust(t,3.8,.58,1.85)
        +.36*gust(t,7.3,1.1,1.8)+.82*gust(t,11.8,1.9,2.55);
    let settle = gust(t,5.75,.95,1.15)+.75*gust(t,14.55,1.1,1.);
    let a = t*.39269908+response.z;
    let rustle = .065*sin(9.*a)+.038*sin(14.*a+.7);
    return response.x*(breeze*(1.+response.w*rustle)-.115*settle+.034*sin(3.*a));
}

@vertex
fn vertex(@builtin(vertex_index) v: u32, @builtin(instance_index) i: u32) -> Vertex {
    let corners = array<vec2f,6>(vec2f(0,0),vec2f(1,0),vec2f(0,1),vec2f(0,1),vec2f(1,0),vec2f(1,1));
    var uv = corners[v];
    var location = uv;
    var effect = vec3f(-1,0,0);
    let count = u32(scene.extent.z);
    if i > 0u && i <= count {
        let cel = scene.cutouts[i-1u];
        let angle = sway(cel.response);
        let rot = mat2x2f(cos(angle),sin(angle),-sin(angle),cos(angle));
        let pivot = cel.origin_pivot.zw;
        let local = uv*cel.atlas.zw;
        location = (pivot+rot*(cel.origin_pivot.xy+local-pivot))/scene.extent.xy;
        uv = (cel.atlas.xy+local)/scene.extent.xy;
        effect.x = -2.;
    } else if i > count {
        let item = scene.particles[i-count-1u];
        let p = f32(i-count)*2.39996;
        let a = scene.screen.z*0.39269908;
        var center = item.xy;
        var radius = vec2f(item.z);
        var strength = 1.;
        if item.w < 1.5 {
            let firefly = item.w < .5;
            center += select(vec2f(9,12),vec2f(25,18),firefly) *
                vec2f(sin(a+p)+.35*cos(3*a+p*.6),cos(2*a+p*.7)+.21*sin(3*a+p));
            strength = .045+.955*pow(.5+.5*cos(3*a+p+1.3*sin(2*a+p)),2.);
            radius *= 3.*(.77+.3*strength);
        } else if item.w < 2.5 {
            radius = vec2f(item.z*.48,item.z*.5);
            center.y -= radius.y;
        } else {
            strength = .5+.5*sin(p+3*a+sin(5*a+p));
        }
        location = (center+(uv*2.-1.)*radius)/scene.extent.xy;
        effect = vec3f(item.w,strength,p);
    }
    let pixel = scene.bounds.xy+location*scene.bounds.zw;
    return Vertex(vec4f(pixel/scene.screen.xy*vec2f(2,-2)+vec2f(-1,1),0,1),uv,effect);
}

fn particle(uv: vec2f, fx: vec3f, a: f32) -> vec3f {
    let d = uv*2.-1.;
    let r = dot(d,d);
    if fx.x < .5 {
        return vec3f(1.,.98,.39)*fx.y*(.32*exp(-7.*r)+.91*exp(-71.*r));
    }
    if fx.x < 1.5 {
        return vec3f(.64,.48,.27)*fx.y*exp(-9.*r);
    }
    if fx.x < 2.5 {
        let h = 1.-uv.y;
        let phase = 12.*h-5.*a+fx.z;
        let axis = h*(.28*sin(phase)+.15*sin(18.*h-7.*a)+.15);
        let width = .034+h*.093;
        let wisps = (vec2f(d.x-axis)+vec2f(0.,.052+.09*h*sin(phase+2.)))/width;
        let vapor = dot(exp(-wisps*wisps),vec2f(.17,.085));
        return vec3f(1.,.92,.86)*vapor*smoothstep(0.,.07,h)*(1.-smoothstep(.42,1.,h))*(.8+.2*sin(phase));
    }
    return vec3f(.3,.4,.52)*fx.y*exp(-7.*r);
}

@fragment
fn fragment(in: Vertex) -> @location(0) vec4f {
    if any(in.pos.xy < scene.clip.xy) || any(in.pos.xy >= scene.clip.xy+scene.clip.zw) { discard; }
    let a = scene.screen.z*0.39269908;
    if in.effect.x >= 0. {
        return vec4f(particle(in.uv,in.effect,a)*scene.screen.w,0.);
    }
    if in.effect.x == -2. {
        let plant = textureSampleLevel(leaves,linear_filter,in.uv,0.);
        return vec4f(plant.rgb*scene.screen.w,plant.a);
    }
    let uv = in.uv;
    let p = uv*scene.extent.xy;
    let m = textureSampleLevel(motion,linear_filter,uv,0.);
    let l = textureSampleLevel(lighting,linear_filter,uv,0.);
    var q = vec2f(0.);
    var light = vec3f(0.);
    var wind = vec2f(0.);
    if m.r>0. {
        let phase = 2.*a-p.x*.007+.013*p.y+.45*sin(a+p.x*.004);
        let gust = .74+.25*cos(3.*a-.008*p.x);
        let twig = sin(4.*a-dot(p,vec2f(.047,.031)));
        let flutter = sin(7.*a+.146*p.y+.089*p.x+twig);
        wind = m.r*vec2f(2.4*gust*sin(phase)+.55*twig+.24*flutter,.54*cos(phase)+.3*twig+.15*flutter);
    }
    if m.g>0. {
        q += m.g*vec2f(2.7*sin(a)+.32*sin(2.*a),.32*cos(a));
    }
    if m.b>0. && l.a>0. {
        let ray = sin(.033*p.x+.051*p.y-4.*a)+.61*cos(.064*p.x-.083*p.y+3.*a);
        light += vec3f(.7,.84,1.)*m.b*ray*.064;
    } else if m.b>0. {
        let wave = sin(1.11*p.y+.04*p.x-12.*a+.73*sin(p.x*.12+4.*a))
                   +.49*cos(1.59*p.y-.155*p.x+9.*a)+.24*sin(2.7*p.y+.05*p.x-18.*a);
        q += m.b*wave*vec2f(1.05,.63);
        light += vec3f(.8,.92,1.)*m.b*(.032*wave+.062*pow(max(0.,wave-.88),2.));
    }
    if l.b>0. && l.g>0. {
        let t = scene.screen.z-10.;
        let shift = 3.4*exp(-t*t/select(.036,.009,t<0.))-.76*exp(-82.*(t-.24)*(t-.24));
        q += l.b*shift*vec2f(1.,-.4);
    } else if l.g>0. {
        let breath = pow(.5-.5*cos(4.*a+.19*sin(3.*a)),1.5);
        q.y += l.g*breath*1.14;
    } else if l.b>0. {
        q += l.b*vec2f(1.31*sin(27.*a+p.x)+.62*cos(41.*a),2.15*sin(17.*a+p.x*.12));
    }
    if l.a>0. && m.b==0. {
        let flow = p.y*.182+1.7*sin(.31*p.x)-16.*a;
        let spray = sin(flow)+.75*cos(.37*p.y-29.*a+.8*sin(.69*p.x))+.53*sin(.089*p.y-8.*a+p.x*.94);
        light += vec3f(.77,.92,1.)*l.a*.049*spray;
    }
    let extent = scene.extent.xy;
    var rgb = textureSampleLevel(painting,linear_filter,uv+q/extent,0.).rgb;
    if m.a>0. {
        let f = scene.screen.z/16.;
        let cloud = uv+(q+vec2f(-f*24.,1.5*sin(2.*a+p.x*.018)))/extent;
        let left = textureSampleLevel(painting,linear_filter,cloud,0.).rgb;
        let right = textureSampleLevel(painting,linear_filter,cloud+vec2f(24.,0.)/extent,0.).rgb;
        rgb = mix(rgb,mix(left,right,smoothstep(0.,1.,f)),m.a*.68);
    }
    if scene.extent.z == 0. {
        let plant = textureSampleLevel(leaves,linear_filter,uv+wind/extent,0.);
        rgb = rgb*(1.-plant.a)+plant.rgb;
    }
    if l.r>0. {
        let flicker = .45*sin(13.*a+p.x*.016)+.22*sin(29.*a+p.y*.021)+.19*cos(37.*a)+.28*sin(5.*a);
        light += vec3f(1.,.6,.245)*l.r*.147*flicker;
    }
    return vec4f(clamp(rgb+light,vec3f(0.),vec3f(1.))*scene.screen.w,1.);
}
