// Modified for gpui-pre (snapshot of zed@279fe07): the gpui sources it reads are vendored under `vendor/gpui`.
#![allow(clippy::disallowed_methods, reason = "build scripts are exempt")]

fn main() {
    #[cfg(target_os = "macos")]
    {
        wallpapers();
        backdrop();
    }
    #[cfg(any(target_os = "macos", target_os = "ios"))]
    apple_build::run();
}

#[cfg(target_os = "macos")]
fn wallpapers() {
    use std::{env, fs, path::Path};
    let root = Path::new("../gpui-pre-wgpu/src");
    let dir = root.join("wallpaper");
    let out = std::path::PathBuf::from(env::var_os("OUT_DIR").unwrap());
    println!("cargo:rerun-if-changed={}", dir.display());
    println!(
        "cargo:rerun-if-changed={}",
        root.join("wallpaper.wgsl").display()
    );
    let common = fs::read_to_string(dir.join("common.wgsl")).unwrap();
    let mut shaders = String::from("match kind {\n");
    let files = fs::read_dir(dir)
        .unwrap()
        .map(|e| e.unwrap().path())
        .chain([root.join("wallpaper.wgsl")]);
    for path in files {
        if path.extension().is_none_or(|ext| ext != "wgsl") {
            continue;
        }
        let name = path.file_stem().unwrap().to_str().unwrap();
        if matches!(name, "common" | "diorama") {
            continue;
        }
        let mut source = fs::read_to_string(&path).unwrap();
        let variant = match name {
            "wallpaper" => "None".to_string(),
            "bath" => "Some(WarmReboot)".into(),
            "soundings" => "Some(Soundings)".into(),
            "medusa" => "Some(JellyfishPortholeStudy)".into(),
            "pond" => "Some(MidnightKoi)".into(),
            "fireside" => "Some(LofiCorgiFiresideCabin)".into(),
            "aurora" => "Some(AirshipGondolaAurora)".into(),
            "noodle" => "Some(RainHourAtTheNoodleStop)".into(),
            "borrowed-dreams" => "Some(BorrowedDreams)".into(),
            _ => {
                source.insert_str(0, &common);
                let painting = name
                    .split('-')
                    .map(|word| word[..1].to_uppercase() + &word[1..])
                    .collect::<String>();
                format!("Some(Painting(gpui::WallpaperPainting::{painting}))")
            }
        };
        shaders.push_str(&format!("{variant} => {},\n", metal_library(name, &source)));
    }
    shaders.push('}');
    fs::write(out.join("wallpapers.rs"), shaders).unwrap();
}

#[cfg(target_os = "macos")]
fn backdrop() {
    let path = "../gpui-pre-wgpu/src/backdrop.wgsl";
    println!("cargo:rerun-if-changed={path}");
    let source = std::fs::read_to_string(path).unwrap();
    let out = std::path::PathBuf::from(std::env::var_os("OUT_DIR").unwrap());
    std::fs::write(out.join("backdrop.rs"), metal_library("backdrop", &source)).unwrap();
}

#[cfg(target_os = "macos")]
fn metal_library(name: &str, source: &str) -> String {
    use naga::{back::msl, front::wgsl, valid};
    let module = wgsl::parse_str(source).unwrap_or_else(|e| panic!("{name}: {e}"));
    let info = valid::Validator::new(valid::ValidationFlags::all(), msl::supported_capabilities())
        .validate(&module)
        .unwrap_or_else(|e| panic!("{name}: {e:?}"));
    let mut resources = msl::EntryPointResources::default();
    for (_, var) in module.global_variables.iter() {
        let Some(binding) = var.binding else { continue };
        let slot = binding.binding as u8;
        let mut target = msl::BindTarget::default();
        match module.types[var.ty].inner {
            naga::TypeInner::Image { .. } => target.texture = Some(slot),
            naga::TypeInner::Sampler { .. } => {
                target.sampler = Some(msl::BindSamplerTarget::Resource(slot))
            }
            _ => target.buffer = Some(slot),
        }
        resources.resources.insert(binding, target);
    }
    let options = msl::Options {
        lang_version: (2, 4),
        fake_missing_bindings: false,
        per_entry_point_map: module
            .entry_points
            .iter()
            .map(|ep| (ep.name.clone(), resources.clone()))
            .collect(),
        ..Default::default()
    };
    let (metal, translation) =
        msl::write_string(&module, &info, &options, &Default::default()).unwrap();
    let entries: Vec<_> = translation
        .entry_point_names
        .into_iter()
        .map(Result::unwrap)
        .collect();
    let out = std::path::PathBuf::from(std::env::var_os("OUT_DIR").unwrap());
    std::fs::write(out.join(format!("{name}.metal")), metal).unwrap();
    format!("(include_str!(\"{name}.metal\"), &{entries:?}[..])")
}

#[cfg(any(target_os = "macos", target_os = "ios"))]
mod apple_build {
    use std::{
        env,
        path::{Path, PathBuf},
    };

    use cbindgen::Config;

    pub fn run() {
        let header_path = generate_shader_bindings();

        #[cfg(feature = "runtime_shaders")]
        emit_stitched_shaders(&header_path);
        #[cfg(not(feature = "runtime_shaders"))]
        compile_metal_shaders(&header_path);
    }

    fn generate_shader_bindings() -> PathBuf {
        let output_path = PathBuf::from(env::var("OUT_DIR").unwrap()).join("scene.h");

        let gpui_dir = find_gpui_crate_dir();

        let mut config = Config {
            include_guard: Some("SCENE_H".into()),
            language: cbindgen::Language::C,
            no_includes: true,
            ..Default::default()
        };
        config.export.include.extend([
            "Bounds".into(),
            "Corners".into(),
            "Edges".into(),
            "Size".into(),
            "Pixels".into(),
            "PointF".into(),
            "Hsla".into(),
            "ContentMask".into(),
            "Uniforms".into(),
            "AtlasTile".into(),
            "PathRasterizationInputIndex".into(),
            "PathVertex_ScaledPixels".into(),
            "PathRasterizationVertex".into(),
            "ShadowInputIndex".into(),
            "Shadow".into(),
            "QuadInputIndex".into(),
            "Underline".into(),
            "UnderlineInputIndex".into(),
            "Quad".into(),
            "BorderStyle".into(),
            "SpriteInputIndex".into(),
            "MonochromeSprite".into(),
            "PolychromeSprite".into(),
            "PathSprite".into(),
            "SurfaceInputIndex".into(),
            "SurfaceBounds".into(),
            "TransformationMatrix".into(),
        ]);
        config.no_includes = true;
        config.enumeration.prefix_with_name = true;

        let mut builder = cbindgen::Builder::new();

        let crate_dir = PathBuf::from(env::var("CARGO_MANIFEST_DIR").unwrap());

        // Source files from gpui that define types used in shaders
        let gpui_src_paths = [
            gpui_dir.join("src/scene.rs"),
            gpui_dir.join("src/geometry.rs"),
            gpui_dir.join("src/color.rs"),
            gpui_dir.join("src/window.rs"),
            gpui_dir.join("src/platform.rs"),
        ];

        // Source files from this crate
        let local_src_paths = [crate_dir.join("src/metal_renderer.rs")];

        for src_path in gpui_src_paths.iter().chain(local_src_paths.iter()) {
            println!("cargo:rerun-if-changed={}", src_path.display());
            builder = builder.with_src(src_path);
        }

        builder
            .with_config(config)
            .generate()
            .expect("Unable to generate bindings")
            .write_to_file(&output_path);

        output_path
    }

    /// Locate the gpui crate directory relative to this crate. Resolved at
    /// build-script runtime against this crate's manifest dir, so no checkout
    /// path is baked into a compiled artifact (which corgi rejects).
    fn find_gpui_crate_dir() -> PathBuf {
        PathBuf::from(std::env::var("CARGO_MANIFEST_DIR").unwrap()).join("vendor/gpui")
    }

    /// To enable runtime compilation, we need to "stitch" the shaders file with the generated header
    /// so that it is self-contained.
    #[cfg(feature = "runtime_shaders")]
    fn emit_stitched_shaders(header_path: &Path) {
        fn stitch_header(header: &Path, shader_path: &Path) -> std::io::Result<PathBuf> {
            let header_contents = std::fs::read_to_string(header)?;
            let shader_contents = std::fs::read_to_string(shader_path)?;
            let stitched_contents = format!("{header_contents}\n{shader_contents}");
            let out_path =
                PathBuf::from(env::var("OUT_DIR").unwrap()).join("stitched_shaders.metal");
            std::fs::write(&out_path, stitched_contents)?;
            Ok(out_path)
        }
        let shader_source_path = "./src/shaders.metal";
        let shader_path = PathBuf::from(shader_source_path);
        stitch_header(header_path, &shader_path).unwrap();
        println!("cargo:rerun-if-changed={shader_source_path}");
    }

    #[cfg(not(feature = "runtime_shaders"))]
    fn compile_metal_shaders(header_path: &Path) {
        use std::process::{self, Command};

        // Build scripts run on the host, so the target platform must come from
        // Cargo's environment rather than `cfg!`. The target environment, not the
        // target name, identifies simulators: `x86_64-apple-ios` has no `-sim` suffix.
        let target_os = env::var("CARGO_CFG_TARGET_OS")
            .expect("Cargo sets CARGO_CFG_TARGET_OS for build scripts");
        let target_env = env::var("CARGO_CFG_TARGET_ENV")
            .expect("Cargo sets CARGO_CFG_TARGET_ENV for build scripts");
        let (sdk, minimum_version_argument) = match (target_os.as_str(), target_env.as_str()) {
            ("macos", _) => ("macosx", "-mmacosx-version-min=10.15.7"),
            ("ios", "sim") => ("iphonesimulator", "-mios-simulator-version-min=15.0"),
            ("ios", "") => ("iphoneos", "-mios-version-min=15.0"),
            _ => {
                println!(
                    "cargo::error=unsupported Metal shader target: target_os={target_os}, target_env={target_env}"
                );
                process::exit(1);
            }
        };

        let shader_path = "./src/shaders.metal";
        let air_output_path = PathBuf::from(env::var("OUT_DIR").unwrap()).join("shaders.air");
        let metallib_output_path =
            PathBuf::from(env::var("OUT_DIR").unwrap()).join("shaders.metallib");
        println!("cargo:rerun-if-changed={}", shader_path);

        // The metal compiler records the resolved absolute path of its input
        // unconditionally. Compile a copy staged in OUT_DIR so the recorded
        // location is the build's canonical output directory, never the
        // checkout (corgi rejects artifacts that embed the build path).
        let staged_shader_path = PathBuf::from(env::var("OUT_DIR").unwrap()).join("shaders.metal");
        std::fs::copy(shader_path, &staged_shader_path).unwrap();

        let output = Command::new("xcrun")
            .args([
                "-sdk",
                sdk,
                "metal",
                "-gline-tables-only",
                minimum_version_argument,
                "-MO",
                "-c",
            ])
            .arg(&staged_shader_path)
            .args(["-include", header_path.to_str().unwrap(), "-o"])
            .arg(&air_output_path)
            .output()
            .unwrap();

        if !output.status.success() {
            println!(
                "cargo::error=metal shader compilation failed:\n{}",
                String::from_utf8_lossy(&output.stderr)
            );
            process::exit(1);
        }

        let output = Command::new("xcrun")
            .args(["-sdk", sdk, "metallib"])
            .arg(&air_output_path)
            .arg("-o")
            .arg(metallib_output_path)
            .output()
            .unwrap();

        if !output.status.success() {
            println!(
                "cargo::error=metallib compilation failed:\n{}",
                String::from_utf8_lossy(&output.stderr)
            );
            process::exit(1);
        }

        // The .air intermediate records the compiler's working directory in
        // its debug info; the metallib built from it does not. Nothing reads
        // the .air after this point, so drop it rather than leave a
        // checkout-path-bearing file in OUT_DIR.
        std::fs::remove_file(&air_output_path).unwrap();
    }
}
