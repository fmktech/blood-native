# Metal renderer in Blood (branch `blood-metal`)

Replaces upstream `metal_mac.m` for what Blood Lights draws, and nothing else. Our own Objective-C,
Swift and C stay at zero lines in the app, and `vendor/` is not modified.

## Files

| File | Namespace | Role |
|---|---|---|
| `host/metal.blood` | `bloodhost.metal` | Metal and QuartzCore bindings, and the renderer: device, queue, pipelines, buffers, frame. |
| `host/shaders.blood` | `bloodhost.shaders` | The MSL source as a string. Its MSL lines are counted separately. |
| `text/text.blood` | `bloodtext` | A package of its own: CoreText and CoreGraphics only, so it is tested on the Mac. Interface below. |
| `host/screen.blood` | `bloodhost.screen` | Unchanged in role. It calls `bloodhost.metal` in place of the `ui_metal_*` service. |

## Rules

- **Pixels:** `BGRA8Unorm_sRGB`, sRGB layer colour space, premultiplied source-over, clear to transparent black, as upstream.
- **Ownership:** every object from `new…`, `alloc` or `Create`/`Copy` is owned by the `Renderer` record and released once, in
  `destroy`. Everything else is autoreleased, and each frame runs inside its own autorelease pool.
- **Buffers in use by the GPU:** a ring of 3 slots. A command buffer's completion handler frees its slot. The handler runs on
  Metal's thread, so it only signals a semaphore: a trap there would end the app. The main thread
  checks the command buffer's status when it takes the slot again, and logs a failure then.
- **Waiting on the main thread** is limited to 8 ms for a slot. `nextDrawable` itself can block for up to a second, as
  upstream's does. A frame without a free slot or a drawable counts as
  dropped, and `screen.blood` retries it.
- **Teardown:** `destroy` waits, with a limit, for the slots in flight before it releases buffers.
- **Unsupported commands** (triangles, icons, strokes, images, unknown quad kinds or flags): log once per kind and draw a
  solid magenta box in their place, or fill the screen magenta if they have no box. Never skip them silently.

## Text interface (frozen, second version)

```blood
namespace bloodtext

/// Cached fonts, by size and face. The owner calls `close` once.
pub struct Fonts { .. }
pub fn open() -> Fonts
pub fn close(move f: Fonts)

pub struct Metrics { ascent: f32, descent: f32, leading: f32, cap_height: f32 }
/// In points; `.None` for a size that is not positive and finite.
pub fn metrics(mut f: Fonts, size_pt: f32, face: u32) -> Option<Metrics>
/// Advance width in points; 0 for empty or invalid text.
pub fn measure(mut f: Fonts, text: [u8], size_pt: f32, face: u32) -> f32

/// A line's measurements, in points: all that `place` needs. Cached by (text, size, face).
pub struct Extent {
    advance: f32,
    ink_x: f32, ink_w: f32,        // glyph path bounds, for optical centring
    ascent: f32, descent: f32, cap: f32,
}
/// `.None` when CoreText fails or the text needs more than coverage (colour glyphs).
pub fn extent(mut f: Fonts, text: [u8], size_milli: u32, face: u32) -> Option<Extent>

/// Where the line's pen starts in `rect` (points): whole pixels, plus the fraction of a pixel in x that
/// decides each glyph's rounding. Pure; follows upstream's `single_line_origin`, the 16-byte optical
/// centring rule, and its rounding. `.None` beyond 1,000,000 pixels, or when the run is one upstream would wrap (taller than 2.2
/// times the font without cap trim) or truncate.
pub struct Pen { x: i32, y: i32, frac: f32 }
pub fn place(e: Extent, rect: [f32; 4], size_milli: u32, align: u32, text_len: u64, scale: f32) -> Option<Pen>

/// The line as 8-bit coverage, top row first, with no padding between rows. 0 x 0 for text without ink.
pub struct Line {
    width: u32, height: u32,       // pixels
    left: i32, top: i32,           // the bitmap's top-left from the pen's pixel, y down
    coverage: Vec<u8>,
}
pub fn raster(mut f: Fonts, text: [u8], size_milli: u32, face: u32, scale: f32, frac: f32) -> Option<Line>
```

The renderer caches extents by (text, size, face) and textures by (text, size, face, scale, frac). `place`
runs every frame. CoreText autoreleases objects, so every call runs inside an autorelease pool. Signatures
may gain `needs` clauses. Nothing else in them changes without an edit here.

## Steps

1. Go/no-go: clear the drawable to a colour. 2. Boxes. 3. Text. 4. Drop `metal_mac.m` from the build.
Each step is verified by screenshot. If one hits a compiler or runtime limit, record the exact error and stop.
