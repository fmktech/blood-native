# Blood host design (replaces `host/main.m`, then upstream `BloodViewController.m`)

Probed and known to compile for `ios-sim-arm64` in Blood 0.0.25:
`@export("blood_app_main")` calling `UIApplicationMain`; `objc_allocateClassPair` + `class_addMethod` + `@c_fn` IMPs;
`@objc` calls passing and returning `objc.CgRect` by value; exporting `blood_ui_*` symbols that `ui` imports.

Known limits: `main` is a reserved export name, so the program is linked with `-Wl,-e,_blood_app_main`.
`objc.add_method` needs `std.Unsafe`, which a fetched dependency may not hold, so the app binds `class_addMethod` itself.

Files (package `bloodhost`):
- `host/uikit.blood` (`bloodhost.uikit`): Copy handles `Obj`, `Sel` (`@repr(transparent)`, `priv raw`), one
  `extern service Kit` with only the bindings used, small typed helpers. No app logic.
- `host/host.blood` (`bloodhost.host`): entry point, application and scene delegate class, window.
- `host/screen.blood` (`bloodhost.screen`, stage 2): the UIView subclass and the `blood_ui_*` callbacks.

Stage 2 state: one Copy record `Screen` (view, renderer pointer, display link, session, size, scale, flags) in a
`std.hot` box. Its handle is stored in the view's public `tag` property and is also the `host` handle passed to
`surface.frame`. Callbacks (`blood_ui_present_frame`, ...) run while the session box is borrowed, so they only read
the `Screen` box, never the session, and `Screen` is never held borrowed across a call that can call back.
Renderer: unmodified `mac/metal_mac.m` through `ui_metal_*`.
