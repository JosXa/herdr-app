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
    #[cfg(target_os = "linux")]
    Shader(Arc<WallpaperScene>),
}

#[cfg(target_os = "linux")]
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
    }
    let data = std::fs::read(path.with_extension("scene.json"))?;
    let (particles, cutouts, mesh) = match serde_json::from_slice(&data)? {
        SceneData::WindMap(particles) => (particles, Vec::new(), None),
        SceneData::Cutouts { particles, cutouts } => {
            anyhow::ensure!(!cutouts.is_empty());
            (particles, cutouts, None)
        }
        SceneData::Mesh { opaque, period } => {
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
        particles,
        cutouts,
        started: Instant::now(),
    })))
}

pub(super) struct Wallpaper {
    image: String,
    fit: Fit,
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
            #[cfg(target_os = "linux")]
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
                received = true;
                while cx.update(|window, _| !window.is_visible()).unwrap_or(false) {
                    cx.background_executor()
                        .timer(Duration::from_millis(500))
                        .await;
                }
                #[cfg(target_os = "linux")]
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
                #[cfg(target_os = "linux")]
                if shader {
                    let _ = this.update_in(cx, |this, window, _| {
                        if let Some(Frame::Video(old)) = this.retiring.take() {
                            let _ = window.drop_image(old);
                        }
                    });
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
            frame: previous,
            retiring: None,
            failed: false,
            still,
            _playback: playback,
        }
    }
}

impl Render for Wallpaper {
    fn render(&mut self, _: &mut Window, _: &mut Context<Self>) -> impl IntoElement {
        let layer = div()
            .absolute()
            .top_0()
            .left_0()
            .size_full()
            .overflow_hidden();
        let fit = match self.fit {
            Fit::Cover => ObjectFit::Cover,
            Fit::Contain => ObjectFit::Contain,
        };
        #[cfg(target_os = "linux")]
        if let Some(Frame::Shader(scene)) = self.frame.clone() {
            return layer.bg(black()).child(
                canvas(
                    |_, _, _| (),
                    move |bounds, _, window, _| {
                        let fitted = fit.get_bounds(
                            bounds,
                            size(
                                scene.layers[0].width().into(),
                                scene.layers[0].height().into(),
                            ),
                        );
                        window.paint_wallpaper(fitted, scene);
                    },
                )
                .size_full(),
            );
        }
        if let Some(Frame::Video(frame)) = &self.frame {
            layer
                .bg(black())
                .child(img(frame.clone()).size_full().object_fit(fit).opacity(0.39))
        } else if self.failed {
            layer.child(img(poster(&self.image)).size_full().object_fit(fit))
        } else {
            layer
        }
    }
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
