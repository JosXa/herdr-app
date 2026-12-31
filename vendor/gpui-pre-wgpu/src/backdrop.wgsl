@group(0) @binding(0) var source: texture_2d<f32>;
@group(0) @binding(1) var linear_sampler: sampler;
@group(0) @binding(2) var small: texture_2d<f32>;
@group(0) @binding(3) var<uniform> dialog: Dialog;

struct Dialog {
    rect: vec4f,
    radius: f32,
}

struct Vertex {
    @builtin(position) position: vec4f,
    @location(0) uv: vec2f,
}

@vertex
fn vertex(@builtin(vertex_index) index: u32) -> Vertex {
    let uv = vec2f(f32((index << 1u) & 2u), f32(index & 2u));
    return Vertex(vec4f(uv * vec2f(2, -2) + vec2f(-1, 1), 0, 1), uv);
}

@fragment
fn reduce(input: Vertex) -> @location(0) vec4f {
    let step = 1.0 / vec2f(textureDimensions(source));
    let offset = step * vec2f(-1, 1);
    return 0.25 * (
        textureSample(source, linear_sampler, input.uv + step) +
        textureSample(source, linear_sampler, input.uv - step) +
        textureSample(source, linear_sampler, input.uv + offset) +
        textureSample(source, linear_sampler, input.uv - offset));
}

fn gaussian(uv: vec2f, axis: vec2f) -> vec4f {
    let step = axis / vec2f(textureDimensions(source));
    let weights = array<f32, 13>(
        0.053249758, 0.104168221, 0.095346078, 0.081306334,
        0.064595116, 0.047811070, 0.032969348, 0.021180925,
        0.012677441, 0.007069193, 0.003672475, 0.001777452,
        0.000801468);
    let offsets = array<f32, 12>(
        1.4933337, 3.4844495, 5.4755750, 7.4667160,
        9.4578779, 11.4490662, 13.4402864, 15.4315437,
        17.4228436, 19.4141910, 21.4055910, 23.3970486);
    var color = weights[0] * textureSampleLevel(source, linear_sampler, uv, 0);
    for (var i = 0; i < 12; i++) {
        let delta = step * offsets[i];
        color += weights[i + 1] * (textureSampleLevel(source, linear_sampler, uv + delta, 0)
                               + textureSampleLevel(source, linear_sampler, uv - delta, 0));
    }
    return color;
}

@fragment
fn horizontal(input: Vertex) -> @location(0) vec4f {
    return gaussian(input.uv, vec2f(1, 0));
}

@fragment
fn vertical(input: Vertex) -> @location(0) vec4f {
    return gaussian(input.uv, vec2f(0, 1));
}

@fragment
fn composite(input: Vertex) -> @location(0) vec4f {
    let half_size = dialog.rect.zw * 0.5;
    let edge = abs(input.position.xy - dialog.rect.xy - half_size) - half_size;
    if length(max(edge + dialog.radius, vec2f(0))) > dialog.radius {
        return textureLoad(source, vec2i(input.position.xy), 0);
    }
    let color = textureSampleLevel(small, linear_sampler, input.uv, 0);
    let noise = fract(52.9829189 * fract(dot(input.position.xy, vec2f(0.06711056, 0.00583715))));
    return vec4f(color.rgb + (noise - 0.5) / 255.0, color.a);
}
