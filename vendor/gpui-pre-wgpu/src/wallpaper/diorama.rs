use gpui::{DevicePixels, Size, WallpaperMesh};
use wgpu::util::DeviceExt;

pub(super) struct Diorama {
    pub solid: wgpu::RenderPipeline,
    translucent: wgpu::RenderPipeline,
    lights: wgpu::BindGroup,
    vertices: wgpu::Buffer,
    opaque: u32,
    depth: Option<(Size<DevicePixels>, wgpu::TextureView)>,
}

const DEPTH: wgpu::TextureFormat = wgpu::TextureFormat::Depth24Plus;

impl Diorama {
    pub fn new(
        device: &wgpu::Device,
        format: wgpu::TextureFormat,
        mesh: &WallpaperMesh,
        entries: &[wgpu::BindGroupEntry<'_>],
    ) -> Self {
        let module = device.create_shader_module(wgpu::include_wgsl!("diorama.wgsl"));
        let pipeline = |opaque: bool| {
            device.create_render_pipeline(&wgpu::RenderPipelineDescriptor {
                label: Some("wallpaper geometry"),
                layout: None,
                vertex: wgpu::VertexState {
                    module: &module,
                    entry_point: Some("vertex"),
                    buffers: &[wgpu::VertexBufferLayout {
                        array_stride: 48,
                        step_mode: wgpu::VertexStepMode::Vertex,
                        attributes: &wgpu::vertex_attr_array![
                            0 => Float32x3, 1 => Float32x2, 2 => Float32x3, 3 => Float32x4
                        ],
                    }],
                    compilation_options: Default::default(),
                },
                fragment: Some(wgpu::FragmentState {
                    module: &module,
                    entry_point: Some("fragment"),
                    targets: &[Some(wgpu::ColorTargetState {
                        format,
                        blend: (!opaque).then_some(wgpu::BlendState::PREMULTIPLIED_ALPHA_BLENDING),
                        write_mask: wgpu::ColorWrites::ALL,
                    })],
                    compilation_options: Default::default(),
                }),
                primitive: Default::default(),
                multisample: Default::default(),
                depth_stencil: Some(wgpu::DepthStencilState {
                    format: DEPTH,
                    depth_write_enabled: Some(opaque),
                    depth_compare: Some(wgpu::CompareFunction::LessEqual),
                    stencil: Default::default(),
                    bias: Default::default(),
                }),
                multiview_mask: None,
                cache: None,
            })
        };
        let translucent = pipeline(false);
        let lights = device.create_bind_group(&wgpu::BindGroupDescriptor {
            label: Some("wallpaper lights"),
            layout: &translucent.get_bind_group_layout(0),
            entries,
        });
        Self {
            solid: pipeline(true),
            translucent,
            lights,
            vertices: device.create_buffer_init(&wgpu::util::BufferInitDescriptor {
                label: Some("wallpaper mesh"),
                contents: &mesh.vertices,
                usage: wgpu::BufferUsages::VERTEX,
            }),
            opaque: mesh.opaque,
            depth: None,
        }
    }

    pub fn resize(&mut self, device: &wgpu::Device, size: Size<DevicePixels>) {
        if self
            .depth
            .as_ref()
            .is_some_and(|(current, _)| *current == size)
        {
            return;
        }
        let texture = device.create_texture(&wgpu::TextureDescriptor {
            label: Some("wallpaper depth"),
            size: wgpu::Extent3d {
                width: size.width.0 as u32,
                height: size.height.0 as u32,
                depth_or_array_layers: 1,
            },
            mip_level_count: 1,
            sample_count: 1,
            dimension: wgpu::TextureDimension::D2,
            format: DEPTH,
            usage: wgpu::TextureUsages::RENDER_ATTACHMENT,
            view_formats: &[],
        });
        self.depth = Some((size, texture.create_view(&Default::default())));
    }

    pub fn draw(
        &self,
        encoder: &mut wgpu::CommandEncoder,
        frame: &wgpu::TextureView,
        bind: &wgpu::BindGroup,
    ) {
        let Some((_, view)) = &self.depth else { return };
        let mut pass = encoder.begin_render_pass(&wgpu::RenderPassDescriptor {
            label: Some("wallpaper diorama"),
            color_attachments: &[Some(wgpu::RenderPassColorAttachment {
                view: frame,
                resolve_target: None,
                ops: wgpu::Operations {
                    load: wgpu::LoadOp::Load,
                    store: wgpu::StoreOp::Store,
                },
                depth_slice: None,
            })],
            depth_stencil_attachment: Some(wgpu::RenderPassDepthStencilAttachment {
                view,
                depth_ops: Some(wgpu::Operations {
                    load: wgpu::LoadOp::Clear(1.),
                    store: wgpu::StoreOp::Discard,
                }),
                stencil_ops: None,
            }),
            ..Default::default()
        });
        pass.set_vertex_buffer(0, self.vertices.slice(..));
        pass.set_pipeline(&self.solid);
        pass.set_bind_group(0, bind, &[]);
        pass.draw(0..self.opaque, 0..1);
        pass.set_pipeline(&self.translucent);
        pass.set_bind_group(0, &self.lights, &[]);
        pass.draw(self.opaque..(self.vertices.size() / 48) as u32, 0..1);
    }
}
