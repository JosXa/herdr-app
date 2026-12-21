use gpui::{DevicePixels, PaintSurface, Size, WallpaperScene};
use std::sync::Arc;
use wgpu::util::DeviceExt;

mod diorama;
mod program;

pub(crate) struct Wallpaper {
    format: wgpu::TextureFormat,
    diorama: Option<diorama::Diorama>,
    program: Option<program::Program>,
    pipeline: wgpu::RenderPipeline,
    uniforms: wgpu::Buffer,
    active: Option<(Arc<WallpaperScene>, wgpu::BindGroup)>,
}

impl Wallpaper {
    pub fn new(device: &wgpu::Device, format: wgpu::TextureFormat) -> Self {
        let module = device.create_shader_module(wgpu::include_wgsl!("wallpaper.wgsl"));
        let pipeline = device.create_render_pipeline(&wgpu::RenderPipelineDescriptor {
            label: Some("wallpaper"),
            layout: None,
            vertex: wgpu::VertexState {
                module: &module,
                entry_point: Some("vertex"),
                buffers: &[],
                compilation_options: Default::default(),
            },
            fragment: Some(wgpu::FragmentState {
                module: &module,
                entry_point: Some("fragment"),
                targets: &[Some(wgpu::ColorTargetState {
                    format,
                    blend: Some(wgpu::BlendState::PREMULTIPLIED_ALPHA_BLENDING),
                    write_mask: wgpu::ColorWrites::ALL,
                })],
                compilation_options: Default::default(),
            }),
            primitive: Default::default(),
            multisample: Default::default(),
            depth_stencil: None,
            multiview_mask: None,
            cache: None,
        });
        let uniforms = device.create_buffer(&wgpu::BufferDescriptor {
            label: Some("wallpaper parameters"),
            size: 16 * (4 + 64 + 64 * 3),
            usage: wgpu::BufferUsages::UNIFORM | wgpu::BufferUsages::COPY_DST,
            mapped_at_creation: false,
        });
        Self {
            format,
            diorama: None,
            program: None,
            pipeline,
            uniforms,
            active: None,
        }
    }

    pub fn prepare(
        &mut self,
        device: &wgpu::Device,
        queue: &wgpu::Queue,
        surface: &PaintSurface,
        size: Size<DevicePixels>,
    ) {
        let scene = &surface.wallpaper;
        if let Some(program) = &scene.program {
            self.active = None;
            self.diorama = None;
            if self
                .program
                .as_ref()
                .is_none_or(|p| !Arc::ptr_eq(&p.scene, scene))
            {
                self.program = Some(program::Program::new(
                    device,
                    queue,
                    self.format,
                    scene.clone(),
                    program.kind,
                    &self.uniforms,
                ));
            }
            self.program.as_mut().unwrap().prepare(
                device,
                queue,
                &self.uniforms,
                surface,
                size,
                program,
            );
            return;
        }
        self.program = None;
        if self
            .active
            .as_ref()
            .is_none_or(|(current, _)| !Arc::ptr_eq(current, scene))
        {
            let views: Vec<_> = scene
                .layers
                .iter()
                .map(|pixels| {
                    device
                        .create_texture_with_data(
                            queue,
                            &wgpu::TextureDescriptor {
                                label: Some("wallpaper layer"),
                                size: wgpu::Extent3d {
                                    width: pixels.width(),
                                    height: pixels.height(),
                                    depth_or_array_layers: 1,
                                },
                                mip_level_count: 1,
                                sample_count: 1,
                                dimension: wgpu::TextureDimension::D2,
                                format: wgpu::TextureFormat::Rgba8Unorm,
                                usage: wgpu::TextureUsages::TEXTURE_BINDING,
                                view_formats: &[],
                            },
                            wgpu::util::TextureDataOrder::LayerMajor,
                            pixels.as_raw(),
                        )
                        .create_view(&Default::default())
                })
                .collect();
            let sampler = device.create_sampler(&wgpu::SamplerDescriptor {
                mag_filter: wgpu::FilterMode::Linear,
                min_filter: wgpu::FilterMode::Linear,
                ..Default::default()
            });
            let mut entries = vec![
                wgpu::BindGroupEntry {
                    binding: 0,
                    resource: self.uniforms.as_entire_binding(),
                },
                wgpu::BindGroupEntry {
                    binding: 1,
                    resource: wgpu::BindingResource::Sampler(&sampler),
                },
            ];
            entries.extend(
                views
                    .iter()
                    .enumerate()
                    .map(|(i, view)| wgpu::BindGroupEntry {
                        binding: 2 + i as u32,
                        resource: wgpu::BindingResource::TextureView(view),
                    }),
            );
            self.diorama = scene
                .mesh
                .as_ref()
                .map(|mesh| diorama::Diorama::new(device, self.format, mesh, &entries));
            let pipeline = self.diorama.as_ref().map_or(&self.pipeline, |d| &d.solid);
            let bind = device.create_bind_group(&wgpu::BindGroupDescriptor {
                label: Some("wallpaper scene"),
                layout: &pipeline.get_bind_group_layout(0),
                entries: &entries,
            });
            if !scene.particles.is_empty() {
                queue.write_buffer(&self.uniforms, 64, bytemuck::cast_slice(&scene.particles));
            }
            if !scene.cutouts.is_empty() {
                queue.write_buffer(
                    &self.uniforms,
                    16 * (4 + 64),
                    bytemuck::cast_slice(&scene.cutouts),
                );
            }
            self.active = Some((scene.clone(), bind));
        }
        let bounds = surface.bounds;
        let clip = surface.content_mask.bounds;
        let mut data = [
            [
                size.width.0 as f32,
                size.height.0 as f32,
                (scene.started.elapsed().as_secs_f64() % 16.) as f32,
                0.39,
            ],
            [
                bounds.origin.x.0,
                bounds.origin.y.0,
                bounds.size.width.0,
                bounds.size.height.0,
            ],
            [
                clip.origin.x.0,
                clip.origin.y.0,
                clip.size.width.0,
                clip.size.height.0,
            ],
            [
                scene.layers[0].width() as f32 * 0.5,
                scene.layers[0].height() as f32 * 0.5,
                scene.cutouts.len() as f32,
                0.,
            ],
        ];
        if let (Some(diorama), Some(mesh)) = (&mut self.diorama, &scene.mesh) {
            diorama.resize(device, size);
            data[0][2] = (scene.started.elapsed().as_secs_f64() / mesh.period).fract() as f32;
            data[3] = [0.; 4];
        }
        queue.write_buffer(&self.uniforms, 0, bytemuck::cast_slice(&data));
    }

    pub fn prepare_layers(&self, encoder: &mut wgpu::CommandEncoder) {
        if let Some(program) = &self.program {
            program.prepare_layers(encoder);
        }
    }

    pub fn has_depth(&self) -> bool {
        self.diorama.is_some()
    }

    pub fn draw_mesh(&self, encoder: &mut wgpu::CommandEncoder, frame: &wgpu::TextureView) {
        if let (Some(diorama), Some((_, bind))) = (&self.diorama, &self.active) {
            diorama.draw(encoder, frame, bind);
        }
    }

    pub fn draw(&self, pass: &mut wgpu::RenderPass<'_>) {
        if let Some(program) = &self.program {
            program.draw(pass);
        } else if let Some((scene, bind)) = &self.active {
            pass.set_pipeline(&self.pipeline);
            pass.set_bind_group(0, bind, &[]);
            pass.draw(
                0..6,
                0..1 + (scene.cutouts.len() + scene.particles.len()) as u32,
            );
        }
    }
}
