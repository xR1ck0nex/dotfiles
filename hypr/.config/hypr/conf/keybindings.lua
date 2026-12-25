-- ~/.config/hypr/conf/keybindings.lua

---------------------
---- KEYBINDINGS ----
---------------------

local v = require("conf/programs")
local mainMod = "SUPER"

-- See https://wiki.hypr.land/Configuring/Basics/Binds/
--     https://wiki.hypr.land/Configuring/Basics/Dispatchers/

---- applications ----
hl.bind(mainMod .. " + Return", hl.dsp.exec_cmd(v.terminal), { description = "Terminal" })
hl.bind(mainMod .. " + E", hl.dsp.exec_cmd(v.fileManager), { description = "Files (yazi)" })
hl.bind(mainMod .. " + R", hl.dsp.exec_cmd(v.menu), { description = "App launcher" })
hl.bind(mainMod .. " + B", hl.dsp.exec_cmd(v.browser), { description = "Browser" })

---- window management ----
hl.bind(mainMod .. " + X", hl.dsp.window.close(), { description = "Close window" })
hl.bind(mainMod .. " + V", hl.dsp.window.float({ action = "toggle" }), { description = "Toggle floating" })
hl.bind(mainMod .. " + M",   hl.dsp.window.fullscreen(), { description = "Fullscreen" })
hl.bind(mainMod .. " + Tab", hl.dsp.layout("togglesplit"), { description = "Toggle split direction" })
hl.bind(mainMod .. " + G",   hl.dsp.group.toggle(), { description = "Group or ungroup windows" })
hl.bind(mainMod .. " + bracketright", hl.dsp.group.next(), { description = "Next window in group" })
hl.bind(mainMod .. " + bracketleft",  hl.dsp.group.prev(), { description = "Previous window in group" })

---- focus ----
hl.bind(mainMod .. " + left",  hl.dsp.focus({ direction = "left" }), { description = "Focus left" })
hl.bind(mainMod .. " + right", hl.dsp.focus({ direction = "right" }), { description = "Focus right" })
hl.bind(mainMod .. " + up",    hl.dsp.focus({ direction = "up" }), { description = "Focus up" })
hl.bind(mainMod .. " + down",  hl.dsp.focus({ direction = "down" }), { description = "Focus down" })

hl.bind(mainMod .. " + h", hl.dsp.focus({ direction = "left" }), { description = "Focus left" })
hl.bind(mainMod .. " + j", hl.dsp.focus({ direction = "down" }), { description = "Focus down" })
hl.bind(mainMod .. " + k", hl.dsp.focus({ direction = "up" }), { description = "Focus up" })
hl.bind(mainMod .. " + l", hl.dsp.focus({ direction = "right" }), { description = "Focus right" })

---- workspaces ----
-- 1..9 then 0, matching the number-row order.
for i = 1, 10 do
	local key = i % 10
	hl.bind(mainMod .. " + " .. key,           hl.dsp.focus({ workspace = i }), { description = "Go to workspace" })
	hl.bind(mainMod .. " + SHIFT + " .. key,   hl.dsp.window.move({ workspace = i }), { description = "Move window to workspace" })
end

-- scratchpad
hl.bind(mainMod .. " + Q", hl.dsp.workspace.toggle_special("magic"), { description = "Toggle scratchpad" })
hl.bind(mainMod .. " + SHIFT + Q", hl.dsp.window.move({ workspace = "special:magic" }), { description = "Move window to scratchpad" })

---- audio (wireplumber) ----

local function notify_volume()
	local p = io.popen("wpctl get-volume @DEFAULT_AUDIO_SINK@")
	if not p then return end
	local out = p:read("l") or ""
	p:close()

	local vol = tonumber(out:match("Volume:%s*([%d%.]+)"))
	if not vol then return end

	local muted = out:find("%[MUTED%]") and " (muted)" or ""
	hl.exec_cmd(string.format("notify-send -h string:x-canonical-private-synchronous:volume 'Vol: %d%%%s'", math.floor(vol * 100 + 0.5), muted))
end

local function wpctl(args)
	os.execute("wpctl " .. args)
end

hl.bind("XF86AudioRaiseVolume", function()
	wpctl("set-volume -l 1.0 @DEFAULT_AUDIO_SINK@ 5%+")
	notify_volume()
end, { locked = true, repeating = true, description = "Volume up" })

hl.bind("XF86AudioLowerVolume", function()
	wpctl("set-volume @DEFAULT_AUDIO_SINK@ 5%-")
	notify_volume()
end, { locked = true, repeating = true, description = "Volume down" })

hl.bind("XF86AudioMute", function()
	wpctl("set-mute @DEFAULT_AUDIO_SINK@ toggle")
	notify_volume()
end, { locked = true, description = "Mute" })

hl.bind("XF86AudioMicMute", hl.dsp.exec_cmd("wpctl set-mute @DEFAULT_AUDIO_SOURCE@ toggle"), { locked = true, description = "Mute microphone" })

---- brightness ----
hl.bind("XF86MonBrightnessUp", hl.dsp.exec_cmd("brightnessctl set 1+"), { locked = true, repeating = true, description = "Brightness up" })
hl.bind("XF86MonBrightnessDown", hl.dsp.exec_cmd("brightnessctl set 1-"), { locked = true, repeating = true, description = "Brightness down" })

---- media ----
hl.bind("XF86AudioPlay", hl.dsp.exec_cmd("playerctl play-pause"), { locked = true, description = "Play / pause" })
hl.bind("XF86AudioNext", hl.dsp.exec_cmd("playerctl next"),       { locked = true, description = "Next track" })
hl.bind("XF86AudioPrev", hl.dsp.exec_cmd("playerctl previous"),   { locked = true, description = "Previous track" })

---- screenshots ----
hl.bind(mainMod .. " + CTRL + S",           hl.dsp.exec_cmd('area=$(slurp) && grim -g "$area" - | wl-copy'), { description = "Copy a screen area" })
hl.bind(mainMod .. " + S",    hl.dsp.exec_cmd('grim -g "$(slurp)" ~/Pictures/Screenshots/$(date +%d%m%Y-%H%M%S).png'), { description = "Save a screen area" })
hl.bind(mainMod .. " + SHIFT + S",    hl.dsp.exec_cmd('grim ~/Pictures/Screenshots/$(date +%d%m%Y-%H%M%S).png'), { description = "Save the whole screen" })

---- clipboard history via the launcher's dmenu mode ----
-- Esc must not reach wl-copy: with no input it would empty the clipboard.
hl.bind(mainMod .. " + C", hl.dsp.exec_cmd([[item=$(cliphist list | hyprlauncher --dmenu) && [ -n "$item" ] && printf '%s\n' "$item" | cliphist decode | wl-copy]]), { description = "Clipboard history" })
hl.bind(mainMod .. " + SHIFT + C", hl.dsp.exec_cmd("cliphist wipe && notify-send 'Clipboard' 'History wiped'"), { description = "Wipe clipboard history" })

---- notifications ---
hl.bind(mainMod .. " + D", hl.dsp.exec_cmd("makoctl dismiss"), { description = "Dismiss notification" })
hl.bind(mainMod .. " + SHIFT + D", hl.dsp.exec_cmd("makoctl dismiss --all"), { description = "Dismiss all notifications" })
hl.bind(mainMod .. " + CTRL + D", hl.dsp.exec_cmd("makoctl mode -t dnd"), { description = "Toggle do not disturb" })
hl.bind(mainMod .. " + SHIFT + N", hl.dsp.exec_cmd("makoctl restore"), { description = "Restore notification" })

---- network menu ----
hl.bind(mainMod .. " + N", hl.dsp.exec_cmd("network-menu"), { description = "Network menu" })

---- phone menu ----
hl.bind(mainMod .. " + T", hl.dsp.exec_cmd("phone-menu"), { description = "Phone menu" })

---- cheatsheet ----
hl.bind(mainMod .. " + slash", hl.dsp.exec_cmd("cheatsheet"), { description = "This cheatsheet" })

---- session ----
hl.bind(mainMod .. " + P", hl.dsp.exec_cmd("hyprlock"), { description = "Lock screen" })
hl.bind(mainMod .. " + SHIFT + P", hl.dsp.exec_cmd("command -v hyprshutdown >/dev/null 2>&1 && hyprshutdown || hyprctl dispatch 'hl.dsp.exit()'"), { description = "Log out" })

---- move window within the layout ----
-- NOT verified: the directional form of window.move. The workspace form
-- (used above) is documented; check `direction` against the stubs.
hl.bind(mainMod .. " + SHIFT + h", hl.dsp.window.move({ direction = "left" }), { description = "Move window left" })
hl.bind(mainMod .. " + SHIFT + j", hl.dsp.window.move({ direction = "down" }), { description = "Move window down" })
hl.bind(mainMod .. " + SHIFT + k", hl.dsp.window.move({ direction = "up" }), { description = "Move window up" })
hl.bind(mainMod .. " + SHIFT + l", hl.dsp.window.move({ direction = "right" }), { description = "Move window right" })

---- resize with the keyboard ----
local step = 40
local function resize(dx, dy, name)
	return hl.dsp.window.resize({ x = dx, y = dy, relative = true }),
	       { description = "Resize active window " .. name, repeating = true }
end

hl.bind(mainMod .. " + CTRL + h", resize(-step, 0, "left"))
hl.bind(mainMod .. " + CTRL + j", resize(0, step,  "down"))
hl.bind(mainMod .. " + CTRL + k", resize(0, -step, "up"))
hl.bind(mainMod .. " + CTRL + l", resize(step, 0,  "right"))

---- mouse: drag to move, drag to resize ----
-- 272 = LMB, 273 = RMB 
hl.bind(mainMod .. " + mouse:272", hl.dsp.window.drag(),   { mouse = true, description = "Move window" })
hl.bind(mainMod .. " + mouse:273", hl.dsp.window.resize(), { mouse = true, description = "Resize window" })

---- scroll through workspaces ----
hl.bind(mainMod .. " + mouse_down", hl.dsp.focus({ workspace = "e+1" }), { description = "Next workspace" })
hl.bind(mainMod .. " + mouse_up",   hl.dsp.focus({ workspace = "e-1" }), { description = "Previous workspace" })

---- vim keys in menus ----
-- vim-menu turns this submap on while its menu is open. Keys that are not
-- here go to the menu as usual.
local function press(key)
	return hl.dsp.send_shortcut({ mods = "", key = key })
end

hl.define_submap("menu", function()
	hl.bind("j", press("Down"), { repeating = true, description = "Down" })
	hl.bind("k", press("Up"), { repeating = true, description = "Up" })
	hl.bind("l", press("Return"), { description = "Select" })
	hl.bind("q", press("Escape"), { description = "Close" })
	hl.bind("slash", hl.dsp.submap("reset"), { description = "Type to filter" })
	-- also the way out if the submap is ever left on without a menu
	hl.bind("Escape", function()
		hl.dispatch(press("Escape"))
		hl.dispatch(hl.dsp.submap("reset"))
	end, { description = "Close" })
end)
