-- Hyprland BEHAVIOUR — what the compositor DOES. Appearance lives in
-- theme/appearance.lua, generated per theme.
--
-- The split exists so switching themes can't silently revert misc/ or debug/ —
-- see themes/README.md.

hl.config({
	general = {
		-- Back to dwindle on 2026-11-01, the layout in use before scrolling
		-- (2026-10-07 to 2026-11-01).
		layout = "dwindle",
		resize_on_border = true,
		-- allow_tearing = false,
	},
})

-- Hover (follow_mouse focus) never moves the scrolling view (2026-10-20).
-- Hyprland 0.56.2 moves the view on a soft (hover) focus only when the window
-- shows at least follow_min_visible x monitor width. 1.0 can never pass because
-- gaps keep every column narrower than the monitor. Keybind, click and new
-- window focus are hard input and skip this check, so they still move the view.
hl.config({
	scrolling = {
		follow_min_visible = 1.0,
	},
})

hl.config({
	dwindle = {
		preserve_split = true,
	},
})

hl.config({
	master = {
		new_status = "master",
	},
})

hl.config({
	misc = {
		force_default_wallpaper = 0,
		disable_hyprland_logo = true,
		disable_splash_rendering = true,
		-- render_unfocused_fps = 60,
	},
})

-- Keep a new bar under an existing fullscreen window (2026-12-17). HDMI-A-1
-- disconnects when DPMS turns it off and on, so Noctalia makes a new bar on wake.
-- With the default (true), Hyprland draws that new bar over the fullscreen window.
-- Overlay-layer surfaces (Noctalia panels, notifications, OSDs) still show.
-- See docs/problems.md, "Bar shows over a fullscreen window after idle".
hl.config({
	layers = {
		allow_new_top_layers_over_existing_fullscreen = false,
	},
})

hl.config({
	debug = {
		vfr = false,
		-- damage_tracking = 0,
	},
})
