use gpui::{Application, GraphicalEnvironment, WindowingRequest};
use serde_json::Value;
use std::process::Command;

pub fn configure(app: Application) -> Application {
    let mut env = GraphicalEnvironment::detect();
    if env.x11_display.as_ref().is_none_or(|d| d.is_empty()) {
        return app;
    }
    if env.wayland_display.is_some()
        && std::env::var_os("HYPRLAND_INSTANCE_SIGNATURE").is_some()
        && std::env::var_os("GPUI_X11_SCALE_FACTOR").is_none_or(|s| s.is_empty())
    {
        let Some(scale) = hyprland_scale() else {
            tracing::warn!("Cannot read Hyprland scale; keeping Wayland and disabling Chromium");
            return app;
        };
        env.x11_scale_factor = Some(scale);
    }
    env.wayland_display = None;
    app.with_windowing(WindowingRequest::Windowed(env))
}

fn hyprland_scale() -> Option<f32> {
    let output = Command::new("hyprctl")
        .args([
            "-j",
            "--batch",
            "getoption xwayland:force_zero_scaling; monitors",
        ])
        .output()
        .ok()?;
    output.status.success().then_some(())?;
    client_scale(&output.stdout)
}

fn client_scale(reply: &[u8]) -> Option<f32> {
    let mut replies = serde_json::Deserializer::from_slice(reply).into_iter::<Value>();
    let option = replies.next()?.ok()?;
    if !option["bool"].as_bool()? {
        return Some(1.0);
    }
    let monitors = replies.next()?.ok()?;
    let focused = monitors.as_array()?.iter().find(|m| m["focused"] == true)?;
    let scale = focused["scale"].as_f64()? as f32;
    (scale.is_normal() && scale > 0.0).then_some(scale)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn uses_the_focused_monitor_only_when_clients_scale_themselves() {
        let monitors = r#"[{"focused":false,"scale":2},{"focused":true,"scale":1.3333334}]"#;
        for (unscaled, expected) in [(true, 4.0 / 3.0), (false, 1.0)] {
            let reply = format!(r#"{{"bool":{unscaled}}} {monitors}"#);
            assert_eq!(client_scale(reply.as_bytes()), Some(expected));
        }
    }

    #[test]
    fn unknown_monitor_scale_keeps_wayland() {
        assert_eq!(client_scale(br#"{"bool":true} []"#), None);
        assert_eq!(
            client_scale(br#"{"bool":true} [{"focused":true,"scale":0}]"#),
            None
        );
        assert_eq!(client_scale(b"unknown option"), None);
    }
}
