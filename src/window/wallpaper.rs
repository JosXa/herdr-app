use super::{Fit, Paint, mods};
use gpui::*;
use std::io::Read;
use std::path::{Path, PathBuf};
use std::process::{Command, Stdio};
use std::sync::Arc;
use std::time::{Duration, Instant};

pub(super) fn poster(image: &str) -> PathBuf {
    let path = mods::app_dir().join(image);
    if image.ends_with(".mp4") {
        path.with_extension("jpg")
    } else {
        path
    }
}

pub(super) fn sync(
    slot: &mut Option<Entity<Wallpaper>>,
    background: Option<&Paint>,
    refresh: bool,
    window: &mut Window,
    cx: &mut App,
) {
    let Some(Paint::Image { image, fit }) =
        background.filter(|bg| matches!(bg, Paint::Image {image, ..} if image.ends_with(".mp4")))
    else {
        *slot = None;
        return;
    };
    let path = mods::app_dir().join(image);
    let still = cx.reduce_motion();
    if !path.is_file() {
        *slot = None;
        return;
    }
    if !refresh
        && slot.as_ref().is_some_and(|v| {
            v.read(cx).image == *image && v.read(cx).fit == *fit && v.read(cx).still == still
        })
    {
        return;
    }
    let path = path.canonicalize().unwrap_or(path);
    let previous = slot
        .take()
        .and_then(|old| old.update(cx, |old, _| old.frame.take()));
    *slot =
        Some(cx.new(|cx| Wallpaper::new(image.clone(), *fit, path, previous, still, window, cx)));
}

#[derive(Clone)]
enum Frame {
    Video(Arc<RenderImage>),
    #[cfg(any(target_os = "linux", target_os = "macos"))]
    Shader(Arc<WallpaperScene>),
}

#[cfg(any(target_os = "linux", target_os = "macos"))]
fn load_scene(path: &Path) -> anyhow::Result<Frame> {
    #[derive(serde::Deserialize)]
    #[serde(untagged)]
    enum SceneData {
        WindMap(Vec<[f32; 4]>),
        Cutouts {
            particles: Vec<[f32; 4]>,
            cutouts: Vec<[[f32; 4]; 3]>,
        },
        Mesh {
            opaque: u32,
            period: f64,
        },
        Program {
            program: WallpaperEffect,
            anchor: f32,
        },
    }
    let data = std::fs::read(path.with_extension("scene.json"))?;
    let (particles, cutouts, mesh) = match serde_json::from_slice(&data)? {
        SceneData::Program { program, anchor } => {
            use WallpaperEffect::*;
            anyhow::ensure!((0.0..=1.0).contains(&anchor));
            let wide = path
                .parent()
                .and_then(Path::file_name)
                .is_some_and(|s| s == "ultrawide");
            let assets = if wide || !program.shared_canvas() {
                path.to_owned()
            } else {
                path.with_file_name("ultrawide")
                    .join(path.file_name().unwrap())
            };
            let suffixes: &[&str] = match program {
                MidnightKoi => &["plate.png", "silk.png", "cover.png", "paths.png"],
                WarmReboot | Soundings => &["plate.png", "noise.png"],
                BorrowedDreams => &["base.jpg", "noise.png", "flow.png"],
                JellyfishPortholeStudy => &["plate.png", "layers.png"],
                RainHourAtTheNoodleStop => &["plate.png", "mask.png", "grain.png", "head.png"],
                AirshipGondolaAurora => &["base.jpg", "fields.png", "sky.png"],
                LofiCorgiFiresideCabin => &["base.jpg", "masks.png", "noise.png", "ears.png"],
                Painting(_) => &["base.jpg", "field.png", "layer.png", "detail.png"],
            };
            let layers = suffixes
                .iter()
                .map(|name| image::open(assets.with_extension(name)).map(|im| im.into_rgba8()))
                .collect::<Result<Vec<_>, _>>()?;
            if program == MidnightKoi {
                anyhow::ensure!(layers[3].dimensions() == (291, 840));
            }
            if program == BorrowedDreams {
                anyhow::ensure!(layers[2].dimensions() == (2800, 900));
            }
            let dimensions = match program {
                Painting(_) => [layers[0].width(), layers[0].height()],
                _ if wide => [3840, 1616],
                _ => [3024, 1968],
            };
            return Ok(Frame::Shader(Arc::new(WallpaperScene {
                layers,
                mesh: None,
                particles: vec![],
                cutouts: vec![],
                program: Some(WallpaperProgram {
                    kind: program,
                    anchor,
                    dimensions,
                }),
                started: Instant::now(),
            })));
        }
        SceneData::WindMap(particles) => (particles, Vec::new(), None),
        SceneData::Cutouts { particles, cutouts } => {
            anyhow::ensure!(!cutouts.is_empty());
            (particles, cutouts, None)
        }
        SceneData::Mesh { opaque, period } => {
            anyhow::ensure!(cfg!(target_os = "linux"), "mesh requires the video fallback");
            let vertices = std::fs::read(path.with_extension("mesh"))?;
            anyhow::ensure!(period > 0. && opaque > 0 && opaque % 3 == 0);
            anyhow::ensure!(vertices.len() % 144 == 0 && vertices.len() / 48 >= opaque as usize);
            (
                Vec::new(),
                Vec::new(),
                Some(WallpaperMesh {
                    vertices,
                    opaque,
                    period,
                }),
            )
        }
    };
    anyhow::ensure!(particles.len() <= 64 && cutouts.len() <= 64);
    let load = |name| image::open(path.with_extension(name)).map(|image| image.into_rgba8());
    let layers = if mesh.is_some() {
        vec![load("surface.jpg")?, load("plate.jpg")?]
    } else {
        vec![
            load("base.jpg")?,
            load("motion.png")?,
            load("light.png")?,
            load("plants.png")?,
        ]
    };
    anyhow::ensure!(
        layers
            .iter()
            .all(|l| l.dimensions() == layers[0].dimensions())
    );
    Ok(Frame::Shader(Arc::new(WallpaperScene {
        layers,
        mesh,
        program: None,
        particles,
        cutouts,
        started: Instant::now(),
    })))
}

pub(super) struct Wallpaper {
    image: String,
    fit: Fit,
    anchor: f32,
    frame: Option<Frame>,
    retiring: Option<Frame>,
    failed: bool,
    still: bool,
    _playback: Task<()>,
}

impl Wallpaper {
    fn new(
        image: String,
        fit: Fit,
        path: PathBuf,
        previous: Option<Frame>,
        still: bool,
        window: &Window,
        cx: &mut Context<Self>,
    ) -> Self {
        let anchor = anchor(&path);
        let (send, frames) = async_channel::bounded(1);
        std::thread::spawn(move || {
            if let Ok(preview) = image::open(path.with_extension("first.jpg")) {
                let mut pixels = preview.into_rgba8();
                for pixel in pixels.pixels_mut() {
                    pixel.0.swap(0, 2);
                }
                if send
                    .send_blocking(Frame::Video(render_frame(pixels)))
                    .is_err()
                {
                    return;
                }
            }
            #[cfg(any(target_os = "linux", target_os = "macos"))]
            if !still && path.with_extension("scene.json").is_file() {
                match load_scene(&path) {
                    Ok(scene) => {
                        let _ = send.send_blocking(scene);
                        return;
                    }
                    Err(error) => eprintln!("{}: {error}", path.display()),
                }
            }
            if !still && let Err(error) = decode(&path, send) {
                eprintln!("{}: {error}", path.display());
            }
        });
        cx.on_release(|this, cx| {
            for frame in this.frame.take().into_iter().chain(this.retiring.take()) {
                if let Frame::Video(image) = frame {
                    cx.drop_image(image, None);
                }
            }
        })
        .detach();
        let playback = cx.spawn_in(window, async move |this, cx| {
            let mut received = false;
            while let Ok(frame) = frames.recv().await {
                let pause_video = !cfg!(target_os = "macos") || (received && matches!(frame, Frame::Video(_)));
                while pause_video && cx.update(|window, _| !window.is_visible()).unwrap_or(false) {
                    cx.background_executor()
                        .timer(Duration::from_millis(500))
                        .await;
                }
                received = true;
                #[cfg(any(target_os = "linux", target_os = "macos"))]
                let shader = matches!(frame, Frame::Shader(_));
                let next = Instant::now() + Duration::from_secs_f64(1.0 / 12.0);
                if this
                    .update_in(cx, |this, window, cx| {
                        if let Some(Frame::Video(old)) =
                            std::mem::replace(&mut this.retiring, this.frame.replace(frame))
                        {
                            let _ = window.drop_image(old);
                        }
                        cx.notify();
                    })
                    .is_err()
                {
                    break;
                }
                #[cfg(any(target_os = "linux", target_os = "macos"))]
                if shader {
                    let _ = this.update_in(cx, |this, window, _| {
                        if let Some(Frame::Video(old)) = this.retiring.take() {
                            let _ = window.drop_image(old);
                        }
                    });
                    #[cfg(target_os = "macos")]
                    {
                        let _ = cx.update(|window, _| animate(this, window));
                        return;
                    }
                    #[cfg(target_os = "linux")]
                    loop {
                        let Ok(rate) = cx.update(|window, cx| {
                            if !window.is_visible() || cx.reduce_motion() {
                                return 2;
                            }
                            window.request_wallpaper_frame();
                            if window.is_window_active() { 120 } else { 30 }
                        }) else {
                            return;
                        };
                        cx.background_executor()
                            .timer(Duration::from_secs_f64(1.0 / rate as f64))
                            .await;
                    }
                }
                cx.background_executor()
                    .timer(next.saturating_duration_since(Instant::now()))
                    .await;
            }
            let _ = this.update_in(cx, |this, window, cx| {
                if let Some(Frame::Video(old)) = this.retiring.take() {
                    let _ = window.drop_image(old);
                }
                if !received {
                    if let Some(Frame::Video(old)) = this.frame.take() {
                        let _ = window.drop_image(old);
                    }
                    this.failed = true;
                }
                cx.notify();
            });
        });
        Self {
            image,
            fit,
            anchor,
            frame: previous,
            retiring: None,
            failed: false,
            still,
            _playback: playback,
        }
    }
}

#[cfg(target_os = "macos")]
fn animate(wallpaper: WeakEntity<Wallpaper>, window: &Window) {
    window.on_next_frame(move |window, cx| {
        if wallpaper.upgrade().is_some() && !cx.reduce_motion() {
            if window.is_visible() {
                window.request_wallpaper_frame();
            }
            animate(wallpaper, window);
        }
    });
}

impl Render for Wallpaper {
    fn render(&mut self, _: &mut Window, _: &mut Context<Self>) -> impl IntoElement {
        let layer = div()
            .absolute()
            .top_0()
            .left_0()
            .size_full()
            .overflow_hidden();
        let fit = self.fit;
        #[cfg(any(target_os = "linux", target_os = "macos"))]
        if let Some(Frame::Shader(scene)) = self.frame.clone() {
            let (dimensions, anchor) = scene.program.as_ref().map_or(
                ([scene.layers[0].width(), scene.layers[0].height()], 0.5),
                |program| (program.dimensions, program.anchor),
            );
            return layer.bg(black()).child(
                canvas(
                    |_, _, _| (),
                    move |bounds, _, window, _| {
                        let artwork = size(dimensions[0].into(), dimensions[1].into());
                        window.paint_wallpaper(fitted(bounds, fit, artwork, anchor), scene);
                    },
                )
                .size_full(),
            );
        }
        if let Some(Frame::Video(frame)) = self.frame.clone() {
            let anchor = self.anchor;
            layer.bg(black()).child(
                div().size_full().opacity(0.39).child(
                    canvas(
                        |_, _, _| (),
                        move |bounds, _, window, _| {
                            let fitted = fitted(bounds, fit, frame.size(0), anchor);
                            let _ = window.paint_image(
                                fitted,
                                fitted,
                                Corners::default(),
                                frame,
                                0,
                                false,
                            );
                        },
                    )
                    .size_full(),
                ),
            )
        } else if self.failed {
            let fit = match fit {
                Fit::Cover => ObjectFit::Cover,
                Fit::Contain => ObjectFit::Contain,
            };
            layer.child(img(poster(&self.image)).size_full().object_fit(fit))
        } else {
            layer
        }
    }
}

fn fitted(
    bounds: Bounds<Pixels>,
    fit: Fit,
    artwork: Size<DevicePixels>,
    anchor: f32,
) -> Bounds<Pixels> {
    match fit {
        Fit::Contain => ObjectFit::Contain.get_bounds(bounds, artwork),
        Fit::Cover => {
            let mut fitted = ObjectFit::Cover.get_bounds(bounds, artwork);
            fitted.origin.x = bounds.origin.x + (bounds.size.width - fitted.size.width) * anchor;
            fitted
        }
    }
}

fn anchor(path: &Path) -> f32 {
    std::fs::read(path.with_extension("scene.json"))
        .ok()
        .and_then(|data| serde_json::from_slice::<serde_json::Value>(&data).ok())
        .and_then(|scene| scene.get("anchor")?.as_f64())
        .map_or(0.5, |anchor| anchor.clamp(0.0, 1.0) as f32)
}

fn render_frame(buffer: image::RgbaImage) -> Arc<RenderImage> {
    Arc::new(RenderImage::new(smallvec::smallvec![image::Frame::new(
        buffer
    )]))
}

fn decode(path: &Path, send: async_channel::Sender<Frame>) -> std::io::Result<()> {
    let probe = Command::new("ffprobe")
        .args([
            "-v",
            "error",
            "-select_streams",
            "v:0",
            "-show_entries",
            "stream=width,height",
            "-of",
            "csv=p=0:s=x",
        ])
        .arg(path)
        .output()?;
    let size = String::from_utf8_lossy(&probe.stdout);
    let (w, h) = size
        .trim()
        .split_once('x')
        .and_then(|(w, h)| Some((w.parse::<u32>().ok()?, h.parse::<u32>().ok()?)))
        .filter(|(w, h)| (1..=4096).contains(w) && (1..=4096).contains(h))
        .ok_or_else(|| std::io::Error::other("invalid wallpaper dimensions"))?;
    let mut child = Command::new("ffmpeg")
        .args([
            "-nostdin",
            "-loglevel",
            "error",
            "-threads",
            "2",
            "-stream_loop",
            "-1",
            "-noautorotate",
            "-i",
        ])
        .arg(path)
        .args([
            "-map",
            "0:v:0",
            "-filter_threads",
            "1",
            "-vf",
            "fps=12",
            "-pix_fmt",
            "bgra",
            "-threads",
            "1",
            "-f",
            "rawvideo",
            "pipe:1",
        ])
        .stdout(Stdio::piped())
        .spawn()?;
    let mut pipe = child.stdout.take().unwrap();
    loop {
        let mut pixels = vec![0; (w * h * 4) as usize];
        if pipe.read_exact(&mut pixels).is_err() {
            break;
        }
        let buffer = image::RgbaImage::from_raw(w, h, pixels).unwrap();
        if send
            .send_blocking(Frame::Video(render_frame(buffer)))
            .is_err()
        {
            break;
        }
    }
    let _ = child.kill();
    child.wait()?;
    Ok(())
}
