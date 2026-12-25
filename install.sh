#!/usr/bin/env bash
# install.sh — bring a machine up to this configuration.
#
# Idempotent: safe to re-run. Each stage can be run alone.
#
#   ./install.sh              everything except services
#   ./install.sh packages     install from packages.txt (re-run after a git pull)
#   ./install.sh check        list what packages.txt has and this machine lacks
#   ./install.sh stow         symlink the config packages
#   ./install.sh dirs         create the directories configs expect
#   ./install.sh post         bat cache, gtk4 link
#   ./install.sh services     enable system + user units  (READ THE NOTE)
#   ./install.sh manual       print the steps no script can do

set -euo pipefail

DOTFILES="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$DOTFILES"

[[ $EUID -eq 0 ]] && { echo "Do not run as root. It uses sudo where needed."; exit 1; }

say() { printf '\n\033[1;35m==>\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33m !\033[0m %s\n' "$*"; }

# ---------------------------------------------------------------- packages
# gpu_drivers <lspci lines>: packages for every GPU listed, one per line.
# Laptops often have two, so each vendor is checked on its own.
gpu_drivers() {
	printf '%s\n' mesa lib32-mesa vulkan-mesa-layers lib32-vulkan-mesa-layers \
				  vulkan-icd-loader lib32-vulkan-icd-loader
	if [[ $1 == *AMD* ]]; then
		printf '%s\n' vulkan-radeon lib32-vulkan-radeon
	fi
	if [[ $1 == *Intel* ]]; then
		printf '%s\n' vulkan-intel lib32-vulkan-intel
	fi
	if [[ $1 == *NVIDIA* ]]; then
		# nvidia-open is the kernel module: GTX 16xx / RTX 20xx or newer, and
		# the stock `linux` kernel. Older cards need a legacy driver from the AUR.
		printf '%s\n' nvidia-open nvidia-utils lib32-nvidia-utils
	fi
}

# every package name in packages.txt, one per line
listed_packages() { grep -v '^#' packages.txt | awk 'NF {print $1}'; }

# not_installed <name>...: the ones that are missing, one per line
not_installed() { pacman -T "$@" || true; }

# install_missing <name>...: install what is not there yet, then offer to retry.
# pacman installs a batch all or nothing, so one failed download or conflict
# loses all of it. Going one by one gets everything but the culprit.
install_missing() {
	local missing p answer=a
	while mapfile -t missing < <(not_installed "$@"); (( ${#missing[@]} )); do
		case $answer in
			[aA]*) paru -S --needed --sudoloop "${missing[@]}" || true ;;
			[oO]*) for p in "${missing[@]}"; do paru -S --needed --sudoloop "$p" || true; done ;;
			*) return 0 ;;
		esac
		mapfile -t missing < <(not_installed "$@")
		(( ${#missing[@]} )) || return 0
		warn "${#missing[@]} not installed: ${missing[*]}"
		read -rp "Retry [a]ll together, [o]ne by one, or [s]kip? " answer || return 0
	done
}

# also useful on its own after a git pull, which installs nothing
check() {
	local wanted missing
	mapfile -t wanted < <(listed_packages)
	mapfile -t missing < <(not_installed "${wanted[@]}")
	if (( ${#missing[@]} )); then
		warn "In packages.txt but not installed:"
		printf '    %s\n' "${missing[@]}"
		warn "Run ./install.sh packages to install them."
	else
		say "Everything in packages.txt is installed."
	fi
}

packages() {
	say "Checking multilib"
	if ! grep -q '^\[multilib\]' /etc/pacman.conf; then
		warn "[multilib] is not enabled in /etc/pacman.conf."
		warn "Steam and every lib32-* package need it. Uncomment the section, then re-run."
		exit 1
	fi

	if ! command -v paru >/dev/null; then
		say "Bootstrapping paru"
		sudo pacman -S --needed --noconfirm base-devel git
		tmp=$(mktemp -d)
		git clone https://aur.archlinux.org/paru-bin.git "$tmp/paru-bin"
		( cd "$tmp/paru-bin" && makepkg -si --noconfirm )
		rm -rf "$tmp"
	fi

	say "Verifying every package name resolves"
	local wanted=() unknown=() p a
	while read -r p; do
		if paru -Si "$p" >/dev/null 2>&1; then wanted+=("$p"); else unknown+=("$p"); fi
	done < <(listed_packages)

	if (( ${#unknown[@]} )); then
		warn "These names do not resolve — AUR packages get renamed and dropped:"
		printf '    %s\n' "${unknown[@]}"
		warn "Fix packages.txt or continue without them."
		read -rp "Continue? [y/N] " a; [[ $a == [yY] ]] || exit 1
	fi

	say "Choosing GPU drivers based on vendor"
	local gpus drivers=()
	gpus="$(lspci | grep -Ei 'vga|3d|display' || true)"

	if [[ -z "$gpus" ]]; then
		warn "No GPU detected - no drivers will be installed"
	else
		echo "$gpus"
		mapfile -t drivers < <(gpu_drivers "$gpus")
	fi

	say "Installing"
	install_missing "${drivers[@]}" "${wanted[@]}"

	say "Removing orphans"
	local orphans
	mapfile -t orphans < <(paru -Qdtq)
	# with no targets paru fails, and set -e would end the script here
	if (( ${#orphans[@]} )); then
		paru -Rsnu "${orphans[@]}" || warn "Orphans were not removed"
	fi

	check
}

# -------------------------------------------------------------------- dirs
dirs() {
	say "Creating directories the configs expect"
	# Each of these fails SILENTLY if missing: screenshot binds write nowhere,
	# mpd refuses to start, compinit complains.
	mkdir -p ~/Pictures/Screenshots ~/Music ~/.config/mpd/playlists \
	         ~/.cache/zsh ~/.local/bin ~/.config/gtk-4.0
	# LibreWolf keeps its profiles here; stow must link only the overrides file
	mkdir -p ~/.config/librewolf/librewolf
}

# -------------------------------------------------------------------- stow
stow_all() {
	say "Stowing"
	# */ matches directories only, so README.md, install.sh and packages.txt
	# are not treated as packages.
	# --restow unstows first, pruning links to files deleted since last run.
	stow --target="$HOME" --restow */
	say "Symlinks in the repo (should print nothing):"
	find . -path ./.git -prune -o -type l -print
}

# -------------------------------------------------------------------- post
post() {
	say "Rebuilding bat's theme cache"
	# bat will not see a theme in its themes/ dir until this runs
	bat cache --build

	say "Linking the GTK4 stylesheet"
	# GTK4 has no theme-directory mechanism — adwaita is compiled in and the
	# only override is CSS loaded directly. Not tracked in the repo because
	# it is reproducible from the installed theme package.
	local gtk4
	for gtk4 in /usr/share/themes/rose-pine*/gtk-4.0/gtk.css; do
		[[ -f $gtk4 ]] && { ln -sf "$gtk4" ~/.config/gtk-4.0/gtk.css; break; }
	done
	[[ -L ~/.config/gtk-4.0/gtk.css ]] || warn "No rose-pine gtk-4.0/gtk.css found; is the theme installed?"
}

# ---------------------------------------------------------------- services
services() {
	warn "greetd is NOT enabled here."
	warn "A broken greetd config means no way to log in graphically. Test it"
	warn "with 'greetd --config ...' or from a TTY before enabling it by hand."

	say "System units"
	sudo systemctl enable --now NetworkManager bluetooth fstrim.timer snapper-cleanup.timer limine-snapper-sync.service

	say "User units"
	systemctl --user daemon-reload
	systemctl --user enable --now mpd mpd.socket mpd-mpris playerctld syncthing waybar hypridle hyprpolkitagent
}

# ------------------------------------------------------------------ manual
manual() {
	cat <<'EOF'

Steps no script can do — GUI clicks and per-machine values:

  services            ./install.sh services
                      (not part of the full install; without it hypridle,
                       and so the idle lock, never starts)

  tui-greet           edit /etc/greetd/config.toml and enable greetd.service

  nwg-look            pick rose-pine theme, icons, cursor, font -> Apply
                      (writes gtk-3.0/settings.ini AND a binary dconf db,
                       which is why it is not tracked)

  Heroic              Accessibility -> Custom Themes Path ->
                      ~/.config/heroic-themes

  game mode           sudo gpasswd -a "$USER" gamemode, then log in again
                      (lets SUPER+ALT+G switch the CPU governor)

For the OS-level install (partitioning, btrfs subvolumes, limine, snapper,
zram), see arch-install.md.

EOF
}

# -------------------------------------------------------------------- main
case "${1:-all}" in
	packages) packages ;;
	check)    check ;;
	dirs)     dirs ;;
	stow)     stow_all ;;
	post)     post ;;
	services) services ;;
	manual)   manual ;;
	all)      packages; dirs; stow_all; post; manual; check ;;
	*)        sed -n '2,13p' "$0"; exit 1 ;;
esac


