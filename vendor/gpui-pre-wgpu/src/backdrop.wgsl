@group(0) @binding(0) var source: texture_2d<f32>;
@group(0) @binding(1) var linear_sampler: sampler;
@group(0) @binding(2) var small: texture_2d<f32>;
@group(0) @binding(3) var<uniform> rect: vec4f;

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
    let weights = array<f32, 6>(0.12289657, 0.21891114, 0.13788734, 0.05999250, 0.01802349, 0.00373724);
    let offsets = array<f32, 5>(1.4645566, 3.4179095, 5.3726862, 7.3295858, 9.2891721);
    var color = weights[0] * textureSampleLevel(source, linear_sampler, uv, 0);
    for (var i = 0; i < 5; i++) {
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
    let half_size = rect.zw * 0.5;
    let edge = abs(input.position.xy - rect.xy - half_size) - half_size;
    if length(max(edge + 10.0, vec2f(0))) > 10.0 {
        return textureLoad(source, vec2i(input.position.xy), 0);
    }
    return textureSampleLevel(small, linear_sampler, input.uv, 0);
}
