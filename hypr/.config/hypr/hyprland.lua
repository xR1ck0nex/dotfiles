-- ~/.config/hypr/hyprland.lua

require("conf/hyprland-session")
local theme = require("conf/rose-pine")


------------------
---- MONITORS ----
------------------

-- See https://wiki.hypr.land/Configuring/Basics/Monitors/
hl.monitor({
	output	= "",
	mode	= "highrr",
	position	= "auto",
	scale	= "1",
	vrr	= 1,
})


-------------------------------------
---- GENERAL / LOOK AND FEEL --------
-------------------------------------

-- See https://wiki.hypr.land/Configuring/Variables/ 

-- waybar's hover border is the same fade
local active_border   = { colors = { theme.iris, theme.highlightMed }, angle = 45 }
local inactive_border = theme.highlightMed

hl.config({
	general = {
		gaps_in = 6,    -- each side, so 12 between windows
		gaps_out = 12,  -- waybar's side margin
		border_size = 2,

		col = {
			active_border   = active_border,
			inactive_border = inactive_border,
		},

		resize_on_border = false,
		allow_tearing = true,
		layout = "dwindle",
	},

	group = {
		col = {
			border_active   = active_border,
			border_inactive = inactive_border,
		},

		groupbar = {
			height          = 15,
			font_size       = 11,
			gradients       = false,
			text_color      = theme.text,

			col = {
				active   = theme.iris,
				inactive = theme.overlay,
			},
		},
	},

	-- flat, solid slabs like waybar's groups
	decoration = {
		rounding = 12,
		dim_inactive = true,
		dim_strength = 0.3,

		shadow = { enabled = false },

		blur = {
			enabled = true,
			size = 3,
			passes = 2,
			vibrancy = 0.1696,
			new_optimizations = true,
		},
	},

	dwindle = {
		preserve_split = true,
	},

	master = {
		new_status = "master",
	},

	misc = {
		force_default_wallpaper = 0,
		disable_hyprland_logo   = true,
	},

	animations = {
		enabled = true,
	},

	quirks = { skip_non_kms_dmabuf_formats = false }
})


-------------------
---- MODULES -----
-------------------

require("conf/programs")
require("conf/environment")
require("conf/keybindings")
require("conf/input_gestures")
require("conf/animations")
require("conf/rules")
require("conf/gamemode")
