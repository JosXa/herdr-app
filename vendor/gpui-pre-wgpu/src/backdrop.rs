use gpui::{Bounds, ScaledPixels};
use wgpu::util::DeviceExt;

pub(crate) struct Backdrop {
    pub source: wgpu::TextureView,
    bounds: Bounds<ScaledPixels>,
    size: wgpu::Extent3d,
    reduce: wgpu::RenderPipeline,
    composite: wgpu::RenderPipeline,
    levels: [(wgpu::TextureView, wgpu::BindGroup); 2],
    layers: wgpu::BindGroup,
}

impl Backdrop {
    pub fn matches(&self, size: wgpu::Extent3d, bounds: Bounds<ScaledPixels>) -> bool {
        self.size == size && self.bounds == bounds
    }

    pub fn new(
        device: &wgpu::Device,
        format: wgpu::TextureFormat,
        size: wgpu::Extent3d,
        bounds: Bounds<ScaledPixels>,
    ) -> Self {
        let module = device.create_shader_module(wgpu::include_wgsl!("backdrop.wgsl"));
        let pipeline = |entry| {
            device.create_render_pipeline(&wgpu::RenderPipelineDescriptor {
                label: Some(entry),
                layout: None,
                vertex: wgpu::VertexState {
                    module: &module,
                    entry_point: Some("vertex"),
                    buffers: &[],
                    compilation_options: Default::default(),
                },
                fragment: Some(wgpu::FragmentState {
                    module: &module,
                    entry_point: Some(entry),
                    targets: &[Some(format.into())],
                    compilation_options: Default::default(),
                }),
                primitive: Default::default(),
                multisample: Default::default(),
                depth_stencil: None,
                multiview_mask: None,
                cache: None,
            })
        };
        let reduce = pipeline("reduce");
        let composite = pipeline("composite");
        let texture = |divisor| {
            device
                .create_texture(&wgpu::TextureDescriptor {
                    label: Some("dialog backdrop"),
                    size: wgpu::Extent3d {
                        width: size.width.div_ceil(divisor),
                        height: size.height.div_ceil(divisor),
                        depth_or_array_layers: 1,
                    },
                    format,
                    dimension: wgpu::TextureDimension::D2,
                    usage: wgpu::TextureUsages::RENDER_ATTACHMENT
                        | wgpu::TextureUsages::TEXTURE_BINDING,
                    mip_level_count: 1,
                    sample_count: 1,
                    view_formats: &[],
                })
                .create_view(&Default::default())
        };
        let source = texture(1);
        let sampler = device.create_sampler(&wgpu::SamplerDescriptor {
            min_filter: wgpu::FilterMode::Linear,
            mag_filter: wgpu::FilterMode::Linear,
            ..Default::default()
        });
        let level = |input: &wgpu::TextureView, divisor| {
            (
                texture(divisor),
                device.create_bind_group(&wgpu::BindGroupDescriptor {
                    label: Some("downsample"),
                    layout: &reduce.get_bind_group_layout(0),
                    entries: &[
                        wgpu::BindGroupEntry {
                            binding: 0,
                            resource: wgpu::BindingResource::TextureView(input),
                        },
                        wgpu::BindGroupEntry {
                            binding: 1,
                            resource: wgpu::BindingResource::Sampler(&sampler),
                        },
                    ],
                }),
            )
        };
        let quarter = level(&source, 4);
        let small = level(&quarter.0, 16);
        let rect = [
            bounds.origin.x.0,
            bounds.origin.y.0,
            bounds.size.width.0,
            bounds.size.height.0,
        ];
        let uniform = device.create_buffer_init(&wgpu::util::BufferInitDescriptor {
            label: Some("dialog bounds"),
            contents: bytemuck::cast_slice(&rect),
            usage: wgpu::BufferUsages::UNIFORM,
        });
        let layers = device.create_bind_group(&wgpu::BindGroupDescriptor {
            label: Some("dialog backdrop"),
            layout: &composite.get_bind_group_layout(0),
            entries: &[
                wgpu::BindGroupEntry {
                    binding: 0,
                    resource: wgpu::BindingResource::TextureView(&source),
                },
                wgpu::BindGroupEntry {
                    binding: 1,
                    resource: wgpu::BindingResource::Sampler(&sampler),
                },
                wgpu::BindGroupEntry {
                    binding: 2,
                    resource: wgpu::BindingResource::TextureView(&small.0),
                },
                wgpu::BindGroupEntry {
                    binding: 3,
                    resource: uniform.as_entire_binding(),
                },
            ],
        });
        Self {
            source,
            bounds,
            size,
            reduce,
            composite,
            levels: [quarter, small],
            layers,
        }
    }

    pub fn draw(&self, encoder: &mut wgpu::CommandEncoder, frame: &wgpu::TextureView) {
        let mut draw =
            |view: &wgpu::TextureView, pipeline: &wgpu::RenderPipeline, group: &wgpu::BindGroup| {
                let mut pass = encoder.begin_render_pass(&wgpu::RenderPassDescriptor {
                    label: Some("dialog backdrop"),
                    color_attachments: &[Some(wgpu::RenderPassColorAttachment {
                        view,
                        resolve_target: None,
                        depth_slice: None,
                        ops: wgpu::Operations {
                            load: wgpu::LoadOp::Clear(wgpu::Color::TRANSPARENT),
                            store: wgpu::StoreOp::Store,
                        },
                    })],
                    ..Default::default()
                });
                pass.set_pipeline(pipeline);
                pass.set_bind_group(0, group, &[]);
                pass.draw(0..3, 0..1);
            };
        for (view, group) in &self.levels {
            draw(view, &self.reduce, group);
        }
        draw(frame, &self.composite, &self.layers);
    }
}
