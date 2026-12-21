use gpui::{DevicePixels, PaintSurface, Size, WallpaperEffect, WallpaperProgram, WallpaperScene};
use std::sync::Arc;
use wgpu::{util::DeviceExt, *};

struct Draw {
    pipeline: RenderPipeline,
    bindings: BindGroup,
    vertices: u32,
    instances: u32,
}

impl Draw {
    fn record(&self, pass: &mut RenderPass<'_>) {
        pass.set_pipeline(&self.pipeline);
        pass.set_bind_group(0, &self.bindings, &[]);
        pass.draw(0..self.vertices, 0..self.instances);
    }
}

pub(super) struct Program {
    pub scene: Arc<WallpaperScene>,
    base: Draw,
    snow: Option<Draw>,
    school: Option<Draw>,
    water: Option<(Size<DevicePixels>, TextureView)>,
    layers: Vec<TextureView>,
    sampler: Sampler,
}

fn bind(
    device: &Device,
    pipeline: &RenderPipeline,
    resources: &[BindingResource<'_>],
) -> BindGroup {
    let entries: Vec<_> = resources
        .iter()
        .enumerate()
        .map(|(index, resource)| BindGroupEntry {
            binding: index as u32,
            resource: resource.clone(),
        })
        .collect();
    device.create_bind_group(&BindGroupDescriptor {
        label: Some("wallpaper materials"),
        layout: &pipeline.get_bind_group_layout(0),
        entries: &entries,
    })
}

impl Program {
    pub fn new(
        device: &Device,
        queue: &Queue,
        format: TextureFormat,
        scene: Arc<WallpaperScene>,
        kind: WallpaperEffect,
        uniforms: &Buffer,
    ) -> Self {
        use WallpaperEffect::*;
        let shader = device.create_shader_module(match kind {
            WarmReboot => include_wgsl!("bath.wgsl"),
            Soundings => include_wgsl!("soundings.wgsl"),
            MidnightKoi => include_wgsl!("pond.wgsl"),
            BorrowedDreams => include_wgsl!("borrowed-dreams.wgsl"),
            JellyfishPortholeStudy => include_wgsl!("medusa.wgsl"),
            RainHourAtTheNoodleStop => include_wgsl!("noodle.wgsl"),
            AirshipGondolaAurora => include_wgsl!("aurora.wgsl"),
            LofiCorgiFiresideCabin => include_wgsl!("fireside.wgsl"),
            Painting(painting) => {
                use gpui::WallpaperPainting::*;
                let snippet = match painting {
                    CicadaSummerGlassChimes => include_str!("cicada-summer-glass-chimes.wgsl"),
                    LofiFoxAndTheKiln => include_str!("lofi-fox-and-the-kiln.wgsl"),
                    CormorantFireOnTheRiver => include_str!("cormorant-fire-on-the-river.wgsl"),
                    AsteroidDryDock => include_str!("asteroid-dry-dock.wgsl"),
                    KitekeepersAboveTheClouds => include_str!("kitekeepers-above-the-clouds.wgsl"),
                    BackwaterBathhouse => include_str!("backwater-bathhouse.wgsl"),
                    MoonCalfAtTheFord => include_str!("moon-calf-at-the-ford.wgsl"),
                    LofiTapeDeckAtTheTreeline => {
                        include_str!("lofi-tape-deck-at-the-treeline.wgsl")
                    }
                    TyphoonAtTheReefHotel => include_str!("typhoon-at-the-reef-hotel.wgsl"),
                    CaravanOfTheLanternSnails => include_str!("caravan-of-the-lantern-snails.wgsl"),
                    LighthouseAmongTheCloudroots => {
                        include_str!("lighthouse-among-the-cloudroots.wgsl")
                    }
                    DriftingIntoTheLagoon => include_str!("drifting-into-the-lagoon.wgsl"),
                    MoonbowAtTheFalls => include_str!("moonbow-at-the-falls.wgsl"),
                    LaundromatAtTheForestRoad => include_str!("laundromat-at-the-forest-road.wgsl"),
                    SleepingMountainWhale => include_str!("sleeping-mountain-whale.wgsl"),
                    TheLastSeatToOrbit => include_str!("the-last-seat-to-orbit.wgsl"),
                    GlowwormPunt => include_str!("glowworm-punt.wgsl"),
                    TheHushedCourt => include_str!("the-hushed-court.wgsl"),
                    TheSandfall => include_str!("the-sandfall.wgsl"),
                    WhereTheMistBegins => include_str!("where-the-mist-begins.wgsl"),
                };
                ShaderModuleDescriptor {
                    label: Some("wallpaper painting"),
                    source: ShaderSource::Wgsl(
                        [include_str!("common.wgsl"), snippet].concat().into(),
                    ),
                }
            }
        });
        let layers: Vec<_> = scene
            .layers
            .iter()
            .enumerate()
            .map(|(index, pixels)| {
                let (width, format) = if kind == BorrowedDreams && index == 2 {
                    (pixels.width() / 2, TextureFormat::Rgba16Float)
                } else {
                    (pixels.width(), TextureFormat::Rgba8Unorm)
                };
                device
                    .create_texture_with_data(
                        queue,
                        &TextureDescriptor {
                            label: Some("wallpaper material"),
                            size: Extent3d {
                                width,
                                height: pixels.height(),
                                depth_or_array_layers: 1,
                            },
                            mip_level_count: 1,
                            sample_count: 1,
                            dimension: TextureDimension::D2,
                            format,
                            usage: TextureUsages::TEXTURE_BINDING,
                            view_formats: &[],
                        },
                        util::TextureDataOrder::LayerMajor,
                        pixels.as_raw(),
                    )
                    .create_view(&Default::default())
            })
            .collect();
        let sampler = device.create_sampler(&SamplerDescriptor {
            mag_filter: FilterMode::Linear,
            min_filter: FilterMode::Linear,
            ..Default::default()
        });
        let repeat = device.create_sampler(&SamplerDescriptor {
            address_mode_u: AddressMode::Repeat,
            address_mode_v: AddressMode::Repeat,
            mag_filter: FilterMode::Linear,
            min_filter: FilterMode::Linear,
            ..Default::default()
        });
        let draw = |vs, fs, target, vertices, instances, resources: &[BindingResource<'_>]| {
            let pipeline = device.create_render_pipeline(&RenderPipelineDescriptor {
                label: Some(fs),
                layout: None,
                vertex: VertexState {
                    module: &shader,
                    entry_point: Some(vs),
                    buffers: &[],
                    compilation_options: Default::default(),
                },
                fragment: Some(FragmentState {
                    module: &shader,
                    entry_point: Some(fs),
                    targets: &[Some(ColorTargetState {
                        format: target,
                        blend: Some(BlendState::PREMULTIPLIED_ALPHA_BLENDING),
                        write_mask: ColorWrites::ALL,
                    })],
                    compilation_options: Default::default(),
                }),
                primitive: Default::default(),
                multisample: Default::default(),
                depth_stencil: None,
                multiview_mask: None,
                cache: None,
            });
            let bindings = bind(device, &pipeline, resources);
            Draw {
                pipeline,
                bindings,
                vertices,
                instances,
            }
        };
        let clock = uniforms.as_entire_binding();
        let linear = BindingResource::Sampler(&sampler);
        let tiled = BindingResource::Sampler(&repeat);
        let tex = |n: usize| BindingResource::TextureView(&layers[n]);
        let mut snow = None;
        let mut school = None;
        let base = match kind {
            WarmReboot => {
                snow = Some(draw(
                    "snowV",
                    "snowF",
                    format,
                    6,
                    1950,
                    std::slice::from_ref(&clock),
                ));
                draw(
                    "sceneV",
                    "sceneF",
                    format,
                    6,
                    1,
                    &[clock, linear, tiled, tex(0), tex(1)],
                )
            }
            Soundings
            | BorrowedDreams
            | RainHourAtTheNoodleStop
            | LofiCorgiFiresideCabin
            | AirshipGondolaAurora
            | Painting(_)
            | JellyfishPortholeStudy => {
                let filter = match kind {
                    AirshipGondolaAurora | JellyfishPortholeStudy | Painting(_) => linear,
                    _ => tiled,
                };
                let mut resources = vec![clock, filter];
                resources.extend(layers.iter().map(BindingResource::TextureView));
                draw("vert", "frag", format, 3, 1, &resources)
            }
            MidnightKoi => {
                school = Some(draw(
                    "rig",
                    "scales",
                    TextureFormat::Rgba8Unorm,
                    96 * 32 * 6,
                    3,
                    &[clock.clone(), linear.clone(), tex(3), tex(1)],
                ));
                draw(
                    "screen",
                    "pond",
                    format,
                    3,
                    1,
                    &[clock, linear, tex(3), tex(0), tex(2), tex(1)],
                )
            }
        };
        Self {
            scene,
            base,
            snow,
            school,
            water: None,
            layers,
            sampler,
        }
    }

    pub fn prepare(
        &mut self,
        device: &Device,
        queue: &Queue,
        uniforms: &Buffer,
        surface: &PaintSurface,
        size: Size<DevicePixels>,
        program: &WallpaperProgram,
    ) {
        let bounds = surface.bounds;
        let clip = surface.content_mask.bounds;
        let elapsed = self.scene.started.elapsed().as_secs_f64();
        use WallpaperEffect::*;
        let seconds = elapsed
            % match program.kind {
                MidnightKoi => 28.,
                WarmReboot | Soundings | AirshipGondolaAurora | Painting(_) => 24.,
                BorrowedDreams
                | JellyfishPortholeStudy
                | RainHourAtTheNoodleStop
                | LofiCorgiFiresideCabin => 20.,
            };
        let artwork = if program.kind.shared_canvas() {
            let (x, y, w, h) = if program.dimensions[0] == 3840 {
                (0., 2., 3840., 1616.)
            } else {
                ((675. * program.anchor).round() * 2., 0., 2490., 1620.)
            };
            let sx = bounds.size.width.0 / w;
            let sy = bounds.size.height.0 / h;
            [
                bounds.origin.x.0 - x * sx,
                bounds.origin.y.0 - y * sy,
                3840. * sx,
                1620. * sy,
            ]
        } else {
            [
                bounds.origin.x.0,
                bounds.origin.y.0,
                bounds.size.width.0,
                bounds.size.height.0,
            ]
        };
        let data = [
            [
                size.width.0 as f32,
                size.height.0 as f32,
                seconds as f32,
                0.39,
            ],
            artwork,
            [
                clip.origin.x.0.max(bounds.origin.x.0),
                clip.origin.y.0.max(bounds.origin.y.0),
                clip.right().0.min(bounds.right().0),
                clip.bottom().0.min(bounds.bottom().0),
            ],
        ];
        queue.write_buffer(uniforms, 0, bytemuck::cast_slice(&data));
        if self.school.is_some() && self.water.as_ref().is_none_or(|(old, _)| *old != size) {
            let view = device
                .create_texture(&TextureDescriptor {
                    label: Some("submerged koi"),
                    size: Extent3d {
                        width: size.width.0 as u32,
                        height: size.height.0 as u32,
                        depth_or_array_layers: 1,
                    },
                    format: TextureFormat::Rgba8Unorm,
                    dimension: TextureDimension::D2,
                    sample_count: 1,
                    mip_level_count: 1,
                    usage: TextureUsages::RENDER_ATTACHMENT | TextureUsages::TEXTURE_BINDING,
                    view_formats: &[],
                })
                .create_view(&Default::default());
            self.base.bindings = bind(
                device,
                &self.base.pipeline,
                &[
                    uniforms.as_entire_binding(),
                    BindingResource::Sampler(&self.sampler),
                    BindingResource::TextureView(&self.layers[3]),
                    BindingResource::TextureView(&self.layers[0]),
                    BindingResource::TextureView(&self.layers[2]),
                    BindingResource::TextureView(&view),
                ],
            );
            self.water = Some((size, view));
        }
    }

    pub fn prepare_layers(&self, encoder: &mut CommandEncoder) {
        if let (Some(school), Some((_, view))) = (&self.school, &self.water) {
            let mut pass = encoder.begin_render_pass(&RenderPassDescriptor {
                label: Some("submerged koi"),
                color_attachments: &[Some(RenderPassColorAttachment {
                    view,
                    resolve_target: None,
                    depth_slice: None,
                    ops: Operations {
                        load: LoadOp::Clear(Color::TRANSPARENT),
                        store: StoreOp::Store,
                    },
                })],
                ..Default::default()
            });
            school.record(&mut pass);
        }
    }

    pub fn draw(&self, pass: &mut RenderPass<'_>) {
        self.base.record(pass);
        if let Some(snow) = &self.snow {
            snow.record(pass);
        }
    }
}
