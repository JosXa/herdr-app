use super::wallpaper::texture;
use anyhow::{Error, Result};
use gpui::{DevicePixels, Scene, Size};
use metal::*;

const INTERMEDIATE: MTLPixelFormat = MTLPixelFormat::RGBA16Float;

pub(crate) struct Backdrop {
    reduce: RenderPipelineState,
    horizontal: RenderPipelineState,
    vertical: RenderPipelineState,
    composite: RenderPipelineState,
    sampler: SamplerState,
    dialog: [f32; 8],
    textures: Vec<Texture>,
}

impl Backdrop {
    fn new(device: &DeviceRef) -> Result<Self> {
        let (source, entries): (&str, &[&str]) =
            include!(concat!(env!("OUT_DIR"), "/backdrop.rs"));
        let library = device
            .new_library_with_source(source, &CompileOptions::new())
            .map_err(Error::msg)?;
        let entry = |name: &str| {
            *entries
                .iter()
                .find(|entry| entry.trim_end_matches('_') == name)
                .unwrap()
        };
        let pipeline = |fragment: &str, format| -> Result<RenderPipelineState> {
            let vertex = library
                .get_function(entry("vertex"), None)
                .map_err(Error::msg)?;
            let fragment = library
                .get_function(entry(fragment), None)
                .map_err(Error::msg)?;
            let desc = RenderPipelineDescriptor::new();
            desc.set_vertex_function(Some(&vertex));
            desc.set_fragment_function(Some(&fragment));
            desc.color_attachments()
                .object_at(0)
                .unwrap()
                .set_pixel_format(format);
            device.new_render_pipeline_state(&desc).map_err(Error::msg)
        };
        let desc = SamplerDescriptor::new();
        desc.set_min_filter(MTLSamplerMinMagFilter::Linear);
        desc.set_mag_filter(MTLSamplerMinMagFilter::Linear);
        Ok(Self {
            reduce: pipeline("reduce", INTERMEDIATE)?,
            horizontal: pipeline("horizontal", INTERMEDIATE)?,
            vertical: pipeline("vertical", INTERMEDIATE)?,
            composite: pipeline("composite", MTLPixelFormat::BGRA8Unorm)?,
            sampler: device.new_sampler(&desc),
            dialog: [0.; 8],
            textures: Vec::new(),
        })
    }

    pub(super) fn prepare(
        slot: &mut Option<Self>,
        device: &DeviceRef,
        scene: &Scene,
        size: Size<DevicePixels>,
        display_scale: f64,
    ) -> Result<Option<Texture>> {
        let Some((_, bounds, radius)) = scene.backdrop else {
            if let Some(backdrop) = slot {
                backdrop.textures.clear();
            }
            return Ok(None);
        };
        if slot.is_none() {
            *slot = Some(Self::new(device)?);
        }
        let backdrop = slot.as_mut().unwrap();
        backdrop.dialog = [
            bounds.origin.x.0,
            bounds.origin.y.0,
            bounds.size.width.0,
            bounds.size.height.0,
            radius.0,
            0.,
            0.,
            0.,
        ];
        let (width, height) = (size.width.0 as u64, size.height.0 as u64);
        let divisors: &[u64] = if display_scale > 1.5 {
            &[1, 2, 8, 16, 16, 16]
        } else {
            &[1, 4, 8, 8, 8]
        };
        let reusable = backdrop.textures.len() == divisors.len()
            && (backdrop.textures[0].width(), backdrop.textures[0].height()) == (width, height);
        if !reusable {
            backdrop.textures = divisors
                .iter()
                .enumerate()
                .map(|(level, divisor)| {
                    texture(
                        device,
                        width.div_ceil(*divisor),
                        height.div_ceil(*divisor),
                        if level == 0 {
                            MTLPixelFormat::BGRA8Unorm
                        } else {
                            INTERMEDIATE
                        },
                        true,
                    )
                })
                .collect();
        }
        Ok(backdrop.textures.first().cloned())
    }

    pub(super) fn draw(&self, commands: &CommandBufferRef, frame: &TextureRef) {
        let [source, reduced @ .., horizontal, blurred] = self.textures.as_slice() else {
            return;
        };
        let mut input = source;
        let reductions = reduced.iter().map(|target| (target, &self.reduce));
        let gaussian = [(horizontal, &self.horizontal), (blurred, &self.vertical)];
        for (target, pipeline) in reductions.chain(gaussian) {
            self.pass(commands, target, pipeline, |pass| {
                pass.set_fragment_texture(0, Some(input));
            });
            input = target;
        }
        self.pass(commands, frame, &self.composite, |pass| {
            pass.set_fragment_texture(0, Some(source));
            pass.set_fragment_texture(2, Some(blurred));
            pass.set_fragment_bytes(
                3,
                size_of_val(&self.dialog) as u64,
                self.dialog.as_ptr().cast(),
            );
        });
    }

    fn pass(
        &self,
        commands: &CommandBufferRef,
        target: &TextureRef,
        pipeline: &RenderPipelineStateRef,
        bind: impl FnOnce(&RenderCommandEncoderRef),
    ) {
        let desc = RenderPassDescriptor::new();
        let attachment = desc.color_attachments().object_at(0).unwrap();
        attachment.set_texture(Some(target));
        attachment.set_load_action(MTLLoadAction::DontCare);
        attachment.set_store_action(MTLStoreAction::Store);
        let pass = commands.new_render_command_encoder(desc);
        pass.set_render_pipeline_state(pipeline);
        pass.set_fragment_sampler_state(1, Some(&self.sampler));
        bind(pass);
        pass.draw_primitives(MTLPrimitiveType::Triangle, 0, 3);
        pass.end_encoding();
    }
}
