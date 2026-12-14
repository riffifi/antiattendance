# FlClashX UI

The floating navigation dock, glyphs, shape and surface themes, typography,
switch, segmented control, cursor theme, and glass renderer are from [FlClashX](https://github.com/flclashx/FlClashX/tree/080aa0e27f49ef997bdb3b8f662a231a4c599a9b/lib/ui)
under GPL-3.0. Imports and shader paths point to their AntiAttendance
locations. The local context extension provides the two methods used by
the ported widgets. The shader sources live under `assets/shaders/flclashx`.

The segmented control accepts a disabled callback and respects system text
scaling and reduced motion.

The popup and tonal-button implementations are also from the same commit.
Popup labels use the platform font fallback. The tonal button file carries
over the button and group classes used by the port.

The sidebar, frosted surfaces, checkbox and filled input theme come from the
same source. The popup menu also accepts an app icon widget for feature actions.

The common chip and comet loading indicator also come from upstream. The
indicator pauses when the system requests reduced motion.
