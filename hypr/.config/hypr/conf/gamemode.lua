-- ~/.config/hypr/conf/gamemode.lua

-- Gamemode toggle: SUPER + ALT + G
-- On: no visual effects, no waybar, performance CPU governor.
-- Off: a config reload, which any other reload does as well.

-- Runs for as long as the mode is on and then restores the CPU governor.
-- gamemode's helper needs the user in the gamemode group (./install.sh manual).
-- gamemoded itself is not used: it would also block the idle lock.
local unit = [[systemd-run --user --collect --unit=game-mode --expand-environment=no sh -c '
	governor() { pkexec /usr/lib/gamemode/cpugovctl set "$1"; }
	old=$(cat /sys/devices/system/cpu/cpu0/cpufreq/scaling_governor)
	trap : TERM
	governor performance
	sleep infinity & wait
	governor "$old"
']]

hl.on("config.reloaded", function()
	hl.exec_cmd("systemctl --user is-active game-mode && systemctl --user stop game-mode && systemctl --user start waybar")
end)

hl.bind("SUPER + ALT + G", function()
	local game_mode = (hl.get_config("animations.enabled") == false)

	if game_mode then
		hl.exec_cmd("hyprctl reload")
	else
		hl.config({
			general = {
				gaps_in = 0,
				gaps_out = 0,
				border_size = 0,
			},
			animations = { enabled = false },
			decoration = {
				rounding = 0,
				dim_inactive = false,
				blur = { enabled = false },
			},
		})
		hl.exec_cmd("systemctl --user stop waybar")
		hl.exec_cmd(unit)
	end
end, { description = "Toggle game mode" })
