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

@fragment
fn composite(input: Vertex) -> @location(0) vec4f {
    let half_size = dialog.rect.zw * 0.5;
    let edge = abs(input.position.xy - dialog.rect.xy - half_size) - half_size;
    if length(max(edge + dialog.radius, vec2f(0))) > dialog.radius {
        return textureLoad(source, vec2i(input.position.xy), 0);
    }
    let step = 1.0 / vec2f(textureDimensions(small));
    let weight = array<f32, 5>(0.07027, 0.316216, 0.227028, 0.316216, 0.07027);
    let offset = array<f32, 5>(-3.23077, -1.38462, 0.0, 1.38462, 3.23077);
    var result = vec4f(0);
    for (var y = 0; y < 5; y++) {
        for (var x = 0; x < 5; x++) {
            let uv = input.uv + step * vec2f(offset[x], offset[y]);
            result += weight[x] * weight[y] * textureSampleLevel(small, linear_sampler, uv, 0);
        }
    }
    return result;
}