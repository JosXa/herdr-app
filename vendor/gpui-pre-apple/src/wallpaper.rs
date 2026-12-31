use super::{InstanceBinding, InstanceBufferWriter};
use anyhow::{Error, Result};
use gpui::{
    AppleSurface, DevicePixels, PaintSurface, Scene, Size, WallpaperEffect, WallpaperScene,
};
use metal::*;
use std::sync::Arc;

struct Draw {
    pipeline: RenderPipelineState,
    vertices: u64,
    instances: u64,
}

impl Draw {
    fn encode(&self, pass: &RenderCommandEncoderRef) {
        pass.set_render_pipeline_state(&self.pipeline);
        pass.draw_primitives_instanced(
            MTLPrimitiveType::Triangle,
            0,
            self.vertices,
            self.instances,
        );
    }
}

pub(crate) struct Wallpaper {
    scene: Arc<WallpaperScene>,
    base: Draw,
    snow: Option<Draw>,
    fish: Option<Draw>,
    water: Option<Texture>,
    layers: Vec<Texture>,
    sampler: SamplerState,
    repeat: SamplerState,
    frame: [[f32; 4]; 4],
    geometry: Option<Box<[[f32; 4]; 260]>>,
    binding: Option<InstanceBinding>,
}

pub(super) fn texture(
    device: &DeviceRef,
    width: u64,
    height: u64,
    format: MTLPixelFormat,
    render: bool,
) -> Texture {
    let desc = TextureDescriptor::new();
    desc.set_width(width);
    desc.set_height(height);
    desc.set_pixel_format(format);
    if render {
        desc.set_storage_mode(MTLStorageMode::Private);
        desc.set_usage(MTLTextureUsage::ShaderRead | MTLTextureUsage::RenderTarget);
    } else {
        desc.set_storage_mode(MTLStorageMode::Shared);
        desc.set_usage(MTLTextureUsage::ShaderRead);
    }
    device.new_texture(&desc)
}

impl Wallpaper {
    fn new(device: &DeviceRef, scene: Arc<WallpaperScene>) -> Result<Self> {
        use WallpaperEffect::*;
        let kind = scene.program.as_ref().map(|p| p.kind);
        let (source, entries): (&str, &[&str]) =
            include!(concat!(env!("OUT_DIR"), "/wallpapers.rs"));
        let library = device
            .new_library_with_source(source, &CompileOptions::new())
            .map_err(Error::msg)?;
        let draw = |index: usize, format, vertices, instances| -> Result<Draw> {
            let desc = RenderPipelineDescriptor::new();
            desc.set_vertex_function(Some(
                library
                    .get_function(entries[index], None)
                    .map_err(Error::msg)?
                    .as_ref(),
            ));
            desc.set_fragment_function(Some(
                library
                    .get_function(entries[index + 1], None)
                    .map_err(Error::msg)?
                    .as_ref(),
            ));
            let target = desc.color_attachments().object_at(0).unwrap();
            target.set_pixel_format(format);
            target.set_blending_enabled(true);
            target.set_source_rgb_blend_factor(MTLBlendFactor::One);
            target.set_source_alpha_blend_factor(MTLBlendFactor::One);
            target.set_destination_rgb_blend_factor(MTLBlendFactor::OneMinusSourceAlpha);
            target.set_destination_alpha_blend_factor(MTLBlendFactor::OneMinusSourceAlpha);
            let pipeline = device
                .new_render_pipeline_state(&desc)
                .map_err(Error::msg)?;
            Ok(Draw {
                pipeline,
                vertices,
                instances,
            })
        };
        let screen = MTLPixelFormat::BGRA8Unorm;
        let mut fish = None;
        let mut snow = None;
        let base = match kind {
            Some(MidnightKoi) => {
                fish = Some(draw(0, MTLPixelFormat::RGBA8Unorm, 96 * 32 * 6, 3)?);
                draw(2, screen, 3, 1)?
            }
            Some(WarmReboot) => {
                snow = Some(draw(2, screen, 6, 1950)?);
                draw(0, screen, 6, 1)?
            }
            None => draw(
                0,
                screen,
                6,
                1 + (scene.particles.len() + scene.cutouts.len()) as u64,
            )?,
            _ => draw(0, screen, 3, 1)?,
        };
        let layers = scene
            .layers
            .iter()
            .enumerate()
            .map(|(index, pixels)| {
                let (width, format) = if kind == Some(BorrowedDreams) && index == 2 {
                    (pixels.width() / 2, MTLPixelFormat::RGBA16Float)
                } else {
                    (pixels.width(), MTLPixelFormat::RGBA8Unorm)
                };
                let layer = texture(device, width.into(), pixels.height().into(), format, false);
                layer.replace_region(
                    MTLRegion::new_2d(0, 0, layer.width(), layer.height()),
                    0,
                    pixels.as_ptr().cast(),
                    pixels.width() as u64 * 4,
                );
                layer
            })
            .collect();
        let desc = SamplerDescriptor::new();
        desc.set_min_filter(MTLSamplerMinMagFilter::Linear);
        desc.set_mag_filter(MTLSamplerMinMagFilter::Linear);
        let linear = device.new_sampler(&desc);
        desc.set_address_mode_s(MTLSamplerAddressMode::Repeat);
        desc.set_address_mode_t(MTLSamplerAddressMode::Repeat);
        let repeat = device.new_sampler(&desc);
        let sampler = match kind {
            Some(Soundings | BorrowedDreams | RainHourAtTheNoodleStop | LofiCorgiFiresideCabin) => {
                repeat.clone()
            }
            _ => linear,
        };
        let geometry = kind.is_none().then(|| {
            let mut data = [[0f32; 4]; 260];
            data[4..4 + scene.particles.len()].copy_from_slice(&scene.particles);
            let cutouts = scene.cutouts.as_flattened();
            data[68..68 + cutouts.len()].copy_from_slice(cutouts);
            Box::new(data)
        });
        Ok(Self {
            scene,
            base,
            snow,
            fish,
            water: None,
            layers,
            sampler,
            repeat,
            frame: Default::default(),
            geometry,
            binding: None,
        })
    }

    pub(super) fn prepare(
        slot: &mut Option<Self>,
        device: &DeviceRef,
        scene: &Scene,
        size: Size<DevicePixels>,
        commands: &CommandBufferRef,
        writer: &mut InstanceBufferWriter,
    ) -> Result<()> {
        let Some((surface, scene)) = scene.surfaces.iter().find_map(|s| match &s.source {
            AppleSurface::Wallpaper(scene) => Some((s, scene)),
            _ => None,
        }) else {
            *slot = None;
            return Ok(());
        };
        if slot.as_ref().is_none_or(|w| !Arc::ptr_eq(&w.scene, scene)) {
            *slot = Some(Self::new(device, scene.clone())?);
        }
        let w = slot.as_mut().unwrap();
        w.update_frame(surface, size);
        if let Some(data) = &mut w.geometry {
            data[..4].copy_from_slice(&w.frame);
            w.binding = Some(writer.write(&data[..])?);
        }
        if let Some(fish) = &w.fish {
            let (width, height) = (size.width.0 as u64, size.height.0 as u64);
            if w.water
                .as_ref()
                .is_none_or(|t| (t.width(), t.height()) != (width, height))
            {
                w.water = Some(texture(
                    device,
                    width,
                    height,
                    MTLPixelFormat::RGBA8Unorm,
                    true,
                ));
            }
            let desc = RenderPassDescriptor::new();
            let target = desc.color_attachments().object_at(0).unwrap();
            target.set_texture(w.water.as_deref());
            target.set_load_action(MTLLoadAction::Clear);
            target.set_clear_color(MTLClearColor::new(0., 0., 0., 0.));
            target.set_store_action(MTLStoreAction::Store);
            let pass = commands.new_render_command_encoder(desc);
            w.bind(pass);
            pass.set_vertex_texture(2, Some(&w.layers[3]));
            pass.set_fragment_texture(3, Some(&w.layers[1]));
            fish.encode(pass);
            pass.end_encoding();
        }
        Ok(())
    }

    fn update_frame(&mut self, surface: &PaintSurface, size: Size<DevicePixels>) {
        use WallpaperEffect::*;
        let bounds = surface.bounds;
        let clip = surface.content_mask.bounds;
        let elapsed = self.scene.started.elapsed().as_secs_f64();
        let mut artwork = [
            bounds.origin.x.0,
            bounds.origin.y.0,
            bounds.size.width.0,
            bounds.size.height.0,
        ];
        let mut mask = [
            clip.origin.x.0,
            clip.origin.y.0,
            clip.size.width.0,
            clip.size.height.0,
        ];
        let period = if let Some(program) = &self.scene.program {
            mask = [
                clip.origin.x.0.max(bounds.origin.x.0),
                clip.origin.y.0.max(bounds.origin.y.0),
                clip.right().0.min(bounds.right().0),
                clip.bottom().0.min(bounds.bottom().0),
            ];
            if program.kind.shared_canvas() {
                let (x, y, w, h) = if program.dimensions[0] == 3840 {
                    (0., 2., 3840., 1616.)
                } else {
                    ((675. * program.anchor).round() * 2., 0., 2490., 1620.)
                };
                let sx = bounds.size.width.0 / w;
                let sy = bounds.size.height.0 / h;
                artwork = [
                    bounds.origin.x.0 - x * sx,
                    bounds.origin.y.0 - y * sy,
                    3840. * sx,
                    1620. * sy,
                ];
            }
            match program.kind {
                MidnightKoi => 28.,
                WarmReboot | Soundings | AirshipGondolaAurora | Painting(_) => 24.,
                _ => 20.,
            }
        } else {
            16.
        };
        self.frame = [
            [
                size.width.0 as f32,
                size.height.0 as f32,
                (elapsed % period) as f32,
                0.39,
            ],
            artwork,
            mask,
            [
                self.layers[0].width() as f32 * 0.5,
                self.layers[0].height() as f32 * 0.5,
                self.scene.cutouts.len() as f32,
                0.,
            ],
        ];
    }

    fn bind(&self, pass: &RenderCommandEncoderRef) {
        if let Some(binding) = &self.binding {
            pass.set_vertex_buffer(0, Some(&binding.buffer), binding.offset as u64);
            pass.set_fragment_buffer(0, Some(&binding.buffer), binding.offset as u64);
        } else {
            pass.set_vertex_bytes(0, 48, self.frame.as_ptr().cast());
            pass.set_fragment_bytes(0, 48, self.frame.as_ptr().cast());
        }
        pass.set_vertex_sampler_state(1, Some(&self.sampler));
        pass.set_fragment_sampler_state(1, Some(&self.sampler));
    }

    pub fn draw(&self, pass: &RenderCommandEncoderRef) {
        self.bind(pass);
        if let Some(water) = &self.water {
            pass.set_fragment_texture(2, Some(&self.layers[3]));
            pass.set_fragment_texture(3, Some(&self.layers[0]));
            pass.set_fragment_texture(4, Some(&self.layers[2]));
            pass.set_fragment_texture(5, Some(water));
        } else {
            let start = if self.snow.is_some() {
                pass.set_fragment_sampler_state(2, Some(&self.repeat));
                3
            } else {
                2
            };
            for (i, layer) in self.layers.iter().enumerate() {
                pass.set_fragment_texture(start + i as u64, Some(layer));
            }
        }
        self.base.encode(pass);
        if let Some(snow) = &self.snow {
            snow.encode(pass);
        }
    }
}
