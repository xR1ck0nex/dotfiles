#!/usr/bin/env bash
# install.sh — bring an Arch machine up to this configuration.
#
# Asks its questions first and remembers the answers. After that only sudo, a
# package that fails to install, or the AUR review if you chose it, stops it.
# Idempotent: safe to re-run.
#
#   ./install.sh              all the stages below, in this order
#   ./install.sh packages     install the package lists (re-run after a git pull)
#   ./install.sh dirs         create the directories configs expect
#   ./install.sh stow         symlink the config packages, backing up what is in the way
#   ./install.sh post         login shell, wallpapers, bat cache, GTK and Heroic themes,
#                             gamemode group
#   ./install.sh services     enable system + user units
#   ./install.sh greeter      set up greetd for the next boot
#
#   ./install.sh ask          change this machine's answers
#   ./install.sh check        list what the package lists have and this machine lacks

set -euo pipefail

DOTFILES="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$DOTFILES"

say() { printf '\n\033[1;35m==>\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33m !\033[0m %s\n' "$*" >&2; }
die() { warn "$*"; exit 1; }

[[ $EUID -ne 0 ]] || die "Do not run as root. It uses sudo where needed."
command -v pacman >/dev/null || die "This needs Arch Linux, or a distribution based on it."

ME=$(id -un)
NOW=$(date +%Y%m%d-%H%M%S)

# --------------------------------------------------------------- questions
# One "name=y" or "name=n" line per question. Names are the package groups,
# "aur_review" and "greeter".
ANSWERS=${XDG_STATE_HOME:-$HOME/.local/state}/dotfiles/answers
declare -A answer=()

package_groups() {
	local file
	for file in packages-*.txt; do
		file=${file#packages-}
		echo "${file%.txt}"
	done
}

# yes_no <question>: Enter means yes
yes_no() {
	local reply
	while true; do
		read -rp "$1 [Y/n] " reply || die "No answer; run this in a terminal."
		case $reply in
			''|[yY]|[yY]es) return 0 ;;
			[nN]|[nN]o)     return 1 ;;
		esac
	done
}

# ask <name> <question>: does nothing if this machine has already answered
ask() {
	[[ -z ${answer[$1]:-} ]] || return 0
	[[ -t 0 ]] || die "Unanswered: $2 Run ./install.sh ask in a terminal first."
	if yes_no "$2"; then answer[$1]=y; else answer[$1]=n; fi
}

questions() {
	local name value group
	if [[ -f $ANSWERS ]]; then
		while IFS='=' read -r name value; do
			if [[ -n $name && $value == [yn] ]]; then answer[$name]=$value; fi
		done < "$ANSWERS"
	fi

	for group in $(package_groups); do
		ask "$group" "Install $group: $(sed -n '1s/^# *//p' "packages-$group.txt")?"
	done
	ask aur_review "Review the build files of AUR packages before they are installed?"
	if [[ -z $(other_login_manager) ]]; then
		ask greeter "Use greetd as the login screen from the next boot?"
	fi

	mkdir -p "$(dirname "$ANSWERS")"
	for name in "${!answer[@]}"; do
		echo "$name=${answer[$name]}"
	done | sort > "$ANSWERS"
}

chosen() { [[ ${answer[$1]:-n} == y ]]; }

# ---------------------------------------------------------------- packages
# gpu_drivers <lspci -nn lines>: packages for every GPU listed, one per line.
# Laptops often have two, so each vendor is checked on its own.
gpu_drivers() {
	local gpus=$1 kernels drivers=(mesa vulkan-mesa-layers vulkan-icd-loader)
	if [[ $gpus == *AMD* ]]; then drivers+=(vulkan-radeon); fi
	if [[ $gpus == *Intel* ]]; then drivers+=(vulkan-intel); fi

	# The open kernel module needs a GTX 16xx / RTX 20xx or newer: device ids
	# from 1e00 up.
	if [[ $gpus =~ \[10de:(1[ef]|[2-9a-f][0-9a-f])[0-9a-f]{2}\] ]]; then
		drivers+=(nvidia-utils)
		mapfile -t kernels < <(cat /usr/lib/modules/*/pkgbase | sort -u)
		if [[ ${kernels[*]} == linux ]]; then
			echo nvidia-open
		else
			printf '%s\n' nvidia-open-dkms "${kernels[@]/%/-headers}"
		fi
	elif [[ $gpus == *'[10de:'* ]]; then
		warn "This NVIDIA card is too old for nvidia-open. It will run on nouveau;"
		warn "for the legacy driver see https://wiki.archlinux.org/title/NVIDIA"
	fi

	printf '%s\n' "${drivers[@]}"
	if chosen gaming; then printf 'lib32-%s\n' "${drivers[@]}"; fi
}

has_snapper() { [[ -f /etc/snapper/configs/root ]]; }

# packages that depend on the machine and not on a choice, one per line
detected_packages() {
	gpu_drivers "$(lspci -nn | grep -Ei 'vga|3d|display' || true)"
	if has_snapper && command -v limine >/dev/null; then echo limine-snapper-sync; fi
}

# every package this machine should have, one per line
wanted_packages() {
	local group lists=(packages.txt)
	for group in $(package_groups); do
		if chosen "$group"; then lists+=("packages-$group.txt"); fi
	done
	grep -hv '^#' "${lists[@]}" | awk 'NF {print $1}'
	detected_packages
}

# not_installed <name>...: the ones that are missing, one per line
not_installed() { pacman -T "$@" || true; }

from_repos() { sudo pacman -S --needed "$@"; }

# Anyone can publish to the AUR, and a build file is a script that runs here.
from_aur() {
	local review=--skipreview
	if chosen aur_review; then
		review=--review
		if [[ $1 == --noconfirm ]]; then shift; fi   # it would skip the review
	fi
	paru -S --needed --removemake "$review" "$@"
}

# install_missing <from_repos|from_aur> <name>...: install what is not there
# yet, then offer to retry.
# pacman installs a batch all or nothing, so one failed download or conflict
# loses all of it. Going one by one gets everything but the culprit.
# A retry is not --noconfirm: that answers no to replacing a conflicting package.
install_missing() {
	local missing p reply from=$1
	shift
	mapfile -t missing < <(not_installed "$@")
	(( ${#missing[@]} )) || return 0
	"$from" --noconfirm "${missing[@]}" || true

	while mapfile -t missing < <(not_installed "$@"); (( ${#missing[@]} )); do
		warn "${#missing[@]} not installed: ${missing[*]}"
		read -rp "Retry [a]ll together, [o]ne by one, or [s]kip? " reply || return 0
		case $reply in
			[aA]*) "$from" "${missing[@]}" || true ;;
			[oO]*) for p in "${missing[@]}"; do "$from" "$p" || true; done ;;
			*) return 0 ;;
		esac
	done
}

# also useful on its own after a git pull, which installs nothing
check() {
	local wanted missing
	mapfile -t wanted < <(wanted_packages)
	mapfile -t missing < <(not_installed "${wanted[@]}")
	if (( ${#missing[@]} )); then
		warn "Wanted here but not installed:"
		printf '    %s\n' "${missing[@]}"
		warn "Run ./install.sh packages to install them."
	else
		say "Every package wanted here is installed."
	fi
}

has_multilib() { pacman-conf --repo-list | grep -x multilib >/dev/null; }

# Steam and every lib32-* package need it
enable_multilib() {
	has_multilib && return
	say "Enabling multilib"
	sudo sed -i".bak-$NOW" '/^#\[multilib\]$/,/^#Include/ s/^#//' /etc/pacman.conf
	has_multilib || die "Could not enable [multilib]; uncomment it in /etc/pacman.conf."
}

bootstrap_paru() {
	paru --version &>/dev/null && return   # also false if an update broke it
	say "Bootstrapping paru"
	local tmp
	sudo pacman -S --needed --noconfirm base-devel git
	tmp=$(mktemp -d)
	git clone https://aur.archlinux.org/paru-bin.git "$tmp/paru-bin"
	if chosen aur_review; then
		cat "$tmp/paru-bin/PKGBUILD"
		yes_no "Build and install paru from this?" || die "The AUR packages need paru."
	fi
	( cd "$tmp/paru-bin" && makepkg -si --noconfirm )
	rm -rf "$tmp"
}

packages() {
	if chosen gaming; then enable_multilib; fi

	say "Updating the system"
	# installing on top of an old package database breaks things
	sudo pacman -Syu --noconfirm

	local wanted repos aur
	mapfile -t wanted < <(wanted_packages | sort -u)
	mapfile -t repos < <(comm -12 <(printf '%s\n' "${wanted[@]}") <(pacman -Slq | sort -u))
	mapfile -t aur < <(comm -23 <(printf '%s\n' "${wanted[@]}") <(printf '%s\n' "${repos[@]}"))

	say "Installing from the repositories"
	install_missing from_repos "${repos[@]}"
	if (( ${#aur[@]} )); then aur_packages "${aur[@]}"; fi
	check
}

# aur_packages <name>...
aur_packages() {
	local known unknown
	bootstrap_paru
	say "Installing from the AUR"
	mapfile -t known < <(paru -Si "$@" 2>/dev/null | awk '/^Name / {print $3}' | sort -u)
	(( ${#known[@]} )) || die "The AUR did not answer. Run this again later."
	mapfile -t unknown < <(comm -23 <(printf '%s\n' "$@") <(printf '%s\n' "${known[@]}"))
	if (( ${#unknown[@]} )); then
		warn "Skipping these: packages get renamed and dropped. Fix the package lists."
		printf '    %s\n' "${unknown[@]}"
	fi
	install_missing from_aur "${known[@]}"
}

# -------------------------------------------------------------------- dirs
dirs() {
	say "Creating directories the configs expect"
	# Each of these fails SILENTLY if missing: screenshot binds write nowhere,
	# mpd refuses to start, compinit complains.
	mkdir -p ~/Pictures/Screenshots ~/Music ~/.config/mpd/playlists \
	         ~/.cache/zsh ~/.local/bin ~/.config/gtk-4.0
	# Programs write here too. Without a real directory stow links the whole
	# of it, and they would write into the repo.
	mkdir -p ~/.config/librewolf/librewolf ~/.config/systemd/user \
	         ~/.local/share/applications
}

# -------------------------------------------------------------------- stow
# in_the_way <package> <file in it>: what stops stow from linking that file, if
# anything. A symlink is reported itself, never something behind it.
in_the_way() {
	local package=$1 path='' part parts
	IFS=/ read -ra parts <<< "$2"
	for part in "${parts[@]}"; do
		path+=/$part
		if [[ $HOME$path -ef $package$path ]]; then return; fi   # linked already
		if [[ -L $HOME$path ]]; then break; fi
		if [[ ! -e $HOME$path ]]; then return; fi
		if [[ ! -d $HOME$path ]]; then break; fi
	done
	echo "${path#/}"
}

back_up_conflicts() {
	local file path backup=$HOME/.dotfiles-backup/$NOW
	while read -r file; do
		path=$(in_the_way "${file%%/*}" "${file#*/}")
		[[ -n $path ]] || continue
		mkdir -p "$(dirname "$backup/$path")"
		mv -n "$HOME/$path" "$backup/$path"
		warn "Moved ~/$path to $backup/"
	done < <(find -- */ -type f)
}

stow_all() {
	say "Stowing"
	back_up_conflicts
	# */ matches directories only, so README.md, install.sh and the package
	# lists are not treated as packages.
	# --restow unstows first, pruning links to files deleted since last run.
	stow --target="$HOME" --restow */
	say "Symlinks in the repo (should print nothing):"
	find . -path ./.git -prune -o -type l -print
}

# -------------------------------------------------------------------- post
gtk_theme() {
	say "Applying the GTK theme"
	# GTK4 has no theme-directory mechanism — adwaita is compiled in and the
	# only override is CSS loaded directly. Not tracked in the repo because
	# it is reproducible from the installed theme package.
	local css
	for css in /usr/share/themes/rose-pine*/gtk-4.0/gtk.css; do
		[[ -f $css ]] && { ln -sf "$css" ~/.config/gtk-4.0/gtk.css; break; }
	done
	[[ -L ~/.config/gtk-4.0/gtk.css ]] || warn "No rose-pine gtk-4.0/gtk.css found; is the theme installed?"

	# On Wayland GTK3 reads gsettings and not settings.ini, so copy them over.
	local key value
	while read -r key value; do
		value=$(sed -n "s/^$value=//p" gtk/.config/gtk-3.0/settings.ini)
		gsettings set org.gnome.desktop.interface "$key" "$value" || warn "Could not set the GTK $key"
	done <<-'EOF'
		gtk-theme     gtk-theme-name
		icon-theme    gtk-icon-theme-name
		font-name     gtk-font-name
		cursor-theme  gtk-cursor-theme-name
		cursor-size   gtk-cursor-theme-size
	EOF
}

# edit_json <file> <jq arguments>...: edit it in place, starting from {}
edit_json() {
	local file=$1 new
	shift
	mkdir -p "$(dirname "$file")"
	[[ -s $file ]] || echo '{}' > "$file"
	new=$(jq "$@" "$file")
	printf '%s\n' "$new" > "$file"
}

heroic_theme() {
	command -v heroic >/dev/null || return 0
	say "Applying the Heroic theme"
	if pgrep -f /opt/Heroic/ >/dev/null; then
		warn "Heroic is running and would undo this. Close it and run ./install.sh post"
		return
	fi
	# Heroic does not fill in the Wine folders if the file exists without them.
	edit_json ~/.config/heroic/config.json \
		--arg themes "$HOME/.config/heroic-themes" --arg wine "$HOME/Games/Heroic/Prefixes" '
		.version //= "v0"
		| .defaultSettings = {
			winePrefix: ($wine + "/default"),
			defaultWinePrefix: $wine,
			defaultWinePrefixDir: $wine
		} + .defaultSettings + { customThemesPath: $themes }'
	edit_json ~/.config/heroic/store/config.json '.theme //= "rose-pine.css"'
}

# The one hyprpaper.conf names is in this collection, and so are others to pick.
wallpapers() {
	local wallpaper
	wallpaper=$(sed -n 's/^[[:space:]]*path = //p' hypr/.config/hypr/hyprpaper.conf)
	wallpaper=${wallpaper/#\$HOME/$HOME}
	[[ ! -f $wallpaper ]] || return 0
	say "Downloading the wallpapers (about 300 MB)"
	git clone --depth 1 https://github.com/rose-pine/wallpapers.git ~/Pictures/Wallpapers || true
	[[ -f $wallpaper ]] || warn "No wallpaper at $wallpaper: put one there or change hyprpaper.conf."
}

post() {
	if [[ $(getent passwd "$ME" | cut -d: -f7) != */zsh ]]; then
		say "Making zsh the login shell"
		sudo chsh -s /usr/bin/zsh "$ME"
	fi

	say "Rebuilding bat's theme cache"
	# bat will not see a theme in its themes/ dir until this runs
	bat cache --build

	gtk_theme
	heroic_theme

	# lets SUPER+ALT+G switch the CPU governor
	if getent group gamemode >/dev/null && [[ " $(id -nG "$ME") " != *' gamemode '* ]]; then
		say "Adding $ME to the gamemode group"
		sudo gpasswd -a "$ME" gamemode
	fi

	wallpapers
}

# ---------------------------------------------------------------- services
# existing_units --system|--user <unit>...: the ones that exist, one per line
existing_units() {
	local scope=$1 unit
	shift
	for unit in "$@"; do
		if systemctl "$scope" cat "$unit" &>/dev/null; then
			echo "$unit"
		else
			warn "No such unit, skipped: $unit"
		fi
	done
}

# the network manager in use, if it is not NetworkManager
other_network_manager() {
	local unit
	! systemctl is-enabled --quiet NetworkManager 2>/dev/null || return 0
	for unit in systemd-networkd dhcpcd connman iwd; do
		if systemctl is-active --quiet "$unit"; then echo "$unit"; return; fi
	done
}

services() {
	local system=(bluetooth fstrim.timer) other
	local user=(mpd mpd.socket mpd-mpris playerctld syncthing kcd waybar hypridle hyprpolkitagent)

	say "System units"
	other=$(other_network_manager)
	if [[ -n $other ]]; then
		warn "$other runs the network here, so NetworkManager is left off: two would fight."
		warn "network-menu needs NetworkManager. To switch, disable $other, then re-run this."
	else
		system+=(NetworkManager)
	fi
	if has_snapper; then
		system+=(snapper-cleanup.timer)
		if command -v limine >/dev/null; then system+=(limine-snapper-sync.service); fi
	fi
	mapfile -t system < <(existing_units --system "${system[@]}")
	sudo systemctl enable --now "${system[@]}" || warn "Not every system unit started."

	say "User units"
	systemctl --user daemon-reload
	mapfile -t user < <(existing_units --user "${user[@]}")
	systemctl --user enable "${user[@]}" || warn "Not every user unit was enabled."
	# most of them need the compositor; otherwise the next login starts them
	if systemctl --user is-active --quiet graphical-session.target; then
		systemctl --user start "${user[@]}" || warn "Not every user unit started."
	fi
}

# ----------------------------------------------------------------- greeter
# the login manager in use, if it is not greetd
other_login_manager() {
	local unit
	unit=$(readlink /etc/systemd/system/display-manager.service) || return 0
	unit=${unit##*/}
	if [[ $unit != greetd.service ]]; then echo "$unit"; fi
}

greeter() {
	local config=/etc/greetd/config.toml battery='' new other tool
	local quiet=/etc/systemd/system/greetd.service.d/quiet-console.conf
	other=$(other_login_manager)
	if [[ -n $other ]]; then
		warn "$other is the login screen here, so greetd is left alone."
		return
	fi
	chosen greeter || return 0

	say "Setting up greetd"
	# a login screen that cannot start its program means no graphical login
	for tool in greetd tuigreet start-hyprland; do
		if ! command -v "$tool" >/dev/null; then
			warn "$tool is missing, so greetd was not enabled."
			return
		fi
	done
	if compgen -G '/sys/class/power_supply/BAT*' >/dev/null; then battery=' --battery'; fi

	new=$(cat <<-EOF
		[terminal]
		vt = 1

		[default_session]
		command = "tuigreet --asterisks$battery --time --user-menu --cmd start-hyprland"
	EOF
	)
	if [[ ! -f $config || $(< "$config") != "$new" ]]; then
		if [[ -f $config ]]; then sudo cp -a "$config" "$config.bak-$NOW"; fi
		sudo mkdir -p "${config%/*}"
		sudo tee "$config" <<< "$new" >/dev/null
	fi
	# systemd prints "[ OK ] Started ..." on the same screen and would write over
	# tuigreet, so it is told to stop just before. The "-" lets greetd start even if that fails.
	sudo mkdir -p "${quiet%/*}"
	sudo tee "$quiet" >/dev/null <<-'EOF'
		[Service]
		ExecStartPre=-busctl call org.freedesktop.systemd1 /org/freedesktop/systemd1 org.freedesktop.systemd1.Manager SetShowStatus s no
	EOF
	sudo systemctl daemon-reload
	# not --now: that would take over the terminal this runs in
	sudo systemctl enable greetd
	if [[ $(systemctl get-default) != graphical.target ]]; then
		sudo systemctl set-default graphical.target
	fi
}

# --------------------------------------------------------------------- all
# keep sudo from asking again after a long build
keep_sudo() {
	sudo -v
	while sleep 60; do sudo -nv || exit; done &>/dev/null &
	# shellcheck disable=SC2064  # this process, now
	trap "kill $! 2>/dev/null || true" EXIT
}

all() {
	cat <<-EOF

		This updates the system, installs the packages, links the configs, and sets
		zsh, the themes, the wallpaper and the services. Files in the way are moved
		to ~/.dotfiles-backup.

	EOF
	if ! chosen aur_review; then warn "AUR packages install without showing their build files."; fi
	yes_no "Start?" || exit 0
	keep_sudo
	packages
	dirs
	stow_all
	post
	services
	greeter

	say "Done. Reboot to finish."
}

# -------------------------------------------------------------------- main
case "${1:-all}" in
	all)      questions; all ;;
	packages) questions; packages ;;
	dirs)     dirs ;;
	stow)     stow_all ;;
	post)     post ;;
	services) services ;;
	greeter)  questions; greeter ;;
	ask)      rm -f "$ANSWERS"; questions ;;
	check)    questions; check ;;
	*)        sed -n '2,/^$/s/^# \{0,1\}//p' "$0"; exit 1 ;;
esac
