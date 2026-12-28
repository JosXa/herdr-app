use super::*;
use x11rb::protocol::xproto::ImageFormat;

#[derive(Default)]
pub(super) struct Corner {
    region: Rectangle,
    pixels: Vec<u8>,
}

impl Corner {
    pub(super) fn refresh(corner: &Mutex<Self>, c: &RustConnection, child: u32) -> bool {
        let r = corner.lock().unwrap().region;
        if r.width == 0 {
            return false;
        }
        let Ok(request) = c.get_image(
            ImageFormat::Z_PIXMAP,
            child,
            r.x,
            r.y,
            r.width,
            r.height,
            u32::MAX,
        ) else {
            return false;
        };
        let Ok(image) = request.reply() else {
            return false;
        };
        let mut current = corner.lock().unwrap();
        if r != current.region || current.pixels == image.data {
            return false;
        }
        current.pixels = image.data;
        true
    }

    pub(super) fn paint(
        &mut self,
        w: &mut Window,
        holes: &mut Vec<Rectangle>,
        frame: Rectangle,
        side: Edge,
        corner: pane_sidebar::BottomCorner,
    ) {
        let scale = w.scale_factor();
        let border = if corner.border > px(0.0) {
            (f32::from(w.pixel_snap(corner.border)) * scale).max(1.0)
        } else {
            0.0
        };
        let radius = (f32::from(corner.radius) * scale - border)
            .clamp(0.0, f32::from(frame.width.min(frame.height)));
        let extent = radius.ceil() as u16;
        let region = Rectangle {
            x: if side == Edge::Left {
                0
            } else {
                (frame.width - extent) as i16
            },
            y: (frame.height - extent) as i16,
            width: extent,
            height: extent,
        };
        if self.region != region {
            self.region = region;
            self.pixels.clear();
        }
        let pixel = px(1.0 / scale);
        let origin = point(
            px(f32::from(frame.x) / scale),
            px(f32::from(frame.y) / scale),
        );
        clip(region, side, radius, holes, |x, y, coverage| {
            let local_x = (x - region.x) as usize;
            let local_y = (y - region.y) as usize;
            let index = 4 * (local_y * usize::from(extent) + local_x);
            if let Some(&[b, g, r, _]) = self.pixels.get(index..index + 4) {
                let mut color = rgb(u32::from_be_bytes([0, r, g, b]));
                if border == 0.0 {
                    color.a = coverage;
                }
                let pos = origin + point(pixel * f32::from(x), pixel * f32::from(y));
                w.paint_quad(fill(Bounds::new(pos, size(pixel, pixel)), color));
            }
        });
    }
}

fn clip(
    region: Rectangle,
    side: Edge,
    radius: f32,
    holes: &mut Vec<Rectangle>,
    mut underpaint: impl FnMut(i16, i16, f32),
) {
    let x = |col: u16| {
        if side == Edge::Left {
            region.x + col as i16
        } else {
            region.x + (region.width - 1 - col) as i16
        }
    };
    let distance = |n: u16| (radius - f32::from(n) - 0.5).max(0.0);
    for row in 0..region.height {
        let y = region.y + (region.height - 1 - row) as i16;
        let dy = distance(row);
        let mut width = 0;
        for col in 0..region.width {
            let coverage = radius + 0.5 - distance(col).hypot(dy);
            if coverage >= 1.0 {
                break;
            }
            width += 1;
            if coverage > 0.0 {
                underpaint(x(col), y, coverage);
            }
        }
        if width > 0 {
            holes.push(Rectangle {
                x: x(0).min(x(width - 1)),
                y,
                width,
                height: 1,
            });
        }
    }
}

#[cfg(test)]
mod tests {
    use super::{Edge, Rectangle, clip};

    #[test]
    fn both_ends_of_the_arc_preserve_the_page_under_the_native_stroke() {
        let region = Rectangle {
            x: 17,
            y: 29,
            width: 11,
            height: 11,
        };
        for side in [Edge::Right, Edge::Left] {
            let mut holes = Vec::new();
            let mut painted = Vec::new();
            clip(
                region,
                side,
                8.0 * 1.1 * 4.0 / 3.0 - 1.0,
                &mut holes,
                |x, y, _| painted.push((x, y)),
            );
            let at = |col: i16, row: i16| {
                (
                    if side == Edge::Left {
                        17 + col
                    } else {
                        27 - col
                    },
                    39 - row,
                )
            };
            for (x, y) in [at(0, 9), at(9, 0), at(2, 4)] {
                assert!(
                    holes
                        .iter()
                        .any(|r| r.y == y && r.x <= x && x < r.x + r.width as i16)
                );
                assert!(painted.contains(&(x, y)));
            }
            assert!(!painted.contains(&at(0, 0)));
        }
    }
}
