struct Scene { frame: vec4f, bounds: vec4f, clip: vec4f }
@group(0) @binding(0) var<uniform> scene: Scene;
@group(0) @binding(1) var smp: sampler;
@group(0) @binding(2) var plate: texture_2d<f32>;
@group(0) @binding(3) var field: texture_2d<f32>;
@group(0) @binding(4) var layer: texture_2d<f32>;
@group(0) @binding(5) var detail: texture_2d<f32>;

@vertex fn vert(@builtin(vertex_index) n: u32) -> @builtin(position) vec4f {
    return vec4f(f32(n & 1u) * 4 - 1, f32(n >> 1u) * 4 - 1, 0, 1);
}

@fragment fn frag(@builtin(position) pos: vec4f) -> @location(0) vec4f {
    if any(pos.xy < scene.clip.xy) || any(pos.xy >= scene.clip.zw) { discard; }
    let uv = (pos.xy - scene.bounds.xy) / scene.bounds.zw;
    _ = textureSampleLevel(plate, smp, uv, 0);
    _ = textureSampleLevel(field, smp, uv, 0);
    _ = textureSampleLevel(layer, smp, uv, 0);
    _ = textureSampleLevel(detail, smp, uv, 0);
    return vec4f(saturate(paint(uv, scene.frame.z)) * scene.frame.w, 1);
}
