-- ~/.config/hypr/conf/rules.lua

--------------------
---- WINDOW RULES --
--------------------

-- https://wiki.hypr.land/Configuring/Basics/Window-Rules/

hl.window_rule({
	name  = "yazi-float",
	match = { initial_class = "^(yazi)$" },
	float = true,
	size  = "1400 800",
})

hl.window_rule({
	name           = "suppress-maximize",
	match          = { class = ".*" },
	suppress_event = "maximize",
})

hl.window_rule({
	name     = "no-focus-xwayland-dnd",
	match    = { class = "^$", title = "^$", xwayland = true, float = true },
	no_focus = true,
})

hl.window_rule({
	name      = "steam-games",
	match     = { initial_class = "^(steam_app_.*)$" },
	immediate = true,
})

-- windows that are watched while another one has focus stay bright
local passive = {
	["video"]         = { content = "video" },
	["mpv"]           = { class = "^(mpv)$" },
	["pinned"]        = { pin = true },
	["pip"]           = { title = "^(?i)picture.in.picture$" },
	["browser-video"] = { class = "^(librewolf|chrom.*)$", title = ".*(YouTube|Twitch|Netflix|Prime Video|Disney\\+|Crunchyroll|Vimeo|Jellyfin|Plex).*" },
}
for name, match in pairs(passive) do
	hl.window_rule({ name = "no-dim-" .. name, match = match, no_dim = true })
end


------------------------
---- WORKSPACE RULES --
------------------------

-- https://wiki.hypr.land/Configuring/Basics/Workspace-Rules/


------------------------
---- LAYER RULES ------
------------------------
 
-- https://wiki.hypr.land/Configuring/Basics/Window-Rules/
