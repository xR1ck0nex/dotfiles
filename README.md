# dotfiles

Arch Linux + Hyprland, rose-pine throughout, TUI-first. Managed with GNU Stow.

It tries to stay as **universal** as possible. Anything that only applies to one
machine is either harmless on the other (touchpad config with no touchpad) or
falls back cleanly (the monitor catch-all with `mode = "highrr"`, the list of
CPU sensors in waybar).

![demo](preview.gif)

---

## Layout

Each top-level directory is a stow **package** whose interior mirrors `$HOME`:

```
foot/.config/foot/foot.ini   ->   ~/.config/foot/foot.ini
home/.zshrc                  ->   ~/.zshrc
bin/.local/bin/network-menu  ->   ~/.local/bin/network-menu
```

| package | holds |
|---|---|
| `hypr` | hyprland (lua), hypridle, hyprlock, hyprpaper, hyprlauncher, hyprtoolkit, hyprqt6engine |
| `home` | `.zshrc`, `.zshenv`; settings for one machine go in an untracked `~/.zshrc.local` |
| `foot` `starship` `bat` `btop` `yazi` `mako` `waybar` `mpd` `nvim` | per-program config |
| `bin` | `network-menu` (nmcli, replaces networkmanager-dmenu), `phone-menu` (kcd), `vim-menu` and `cheatsheet` |
| `systemd` | `hyprland-session.target`, started by hyprland to bring up the user session |
| `xdg` | `mimeapps.list`, `.desktop` files, portal routing |
| `termfilechooser` | yazi as the system file picker |
| `librewolf` | `librewolf.overrides.cfg`: makes LibreWolf use that picker |
| `gtk` | GTK3/GTK4 `settings.ini` |
| `kvantum` | rose-pine-iris theme for Qt, and the setting that selects it |
| `heroic-themes` | Heroic's custom CSS |

---

## Install

```bash
git clone <remote> ~/dotfiles && cd ~/dotfiles
./install.sh
```

It asks a few questions first (which optional packages, whether to review AUR
build files, whether to use greetd as the login screen), then runs on its own.
Only sudo, or a package that fails to install, stops it. Reboot when it is done.

It works on an existing Arch install too:

- files in the way of a config are moved to `~/.dotfiles-backup`, not overwritten
- another login manager or network manager that is already in use is left alone
- GPU drivers, snapper and limine units are only added where they apply

The answers are kept in `~/.local/state/dotfiles/answers`; `./install.sh ask`
changes them. Stages also run individually: `packages`, `dirs`, `stow`, `post`,
`services`, `greeter`. `./install.sh help` describes them.

Anyone can publish to the AUR, and a build file is a script that runs on your
machine. If you choose to review them, the repository packages install on their
own first, then paru shows the build files and waits for you before it builds
anything. Otherwise they install without being shown.

The wallpapers come from [rose-pine/wallpapers](https://github.com/rose-pine/wallpapers),
cloned into `~/Pictures/Wallpapers` (about 300 MB). The default is
`os/arch-btw.png`; `hypr/.config/hypr/hyprpaper.conf` picks another. If the default is
already there, or the folder holds something else, it is left alone.

For the OS install underneath this (partitioning, btrfs subvolumes, limine,
snapper, zram) see [**arch-install.md**.](https://git.h0stb3rry.org/r1ck/dotfiles/src/branch/main/arch-install.md)

---

## Hand-written scripts (`bin/`)

Everything else in this repo is configuration for software someone else wrote.
These are programs **written for this setup**, and they have no upstream — if
they are lost, they are gone. Treat them as the most valuable files here.

### `network-menu`

Lists NetworkManager connections, VPNs and wifi networks in
`hyprlauncher --dmenu` and acts on the selection with `nmcli`. It also edits
connection settings (IPv4, DNS, MAC, password), starts a hotspot and shares a
network as a QR code. Bound to `SUPER + N` and to a click on
waybar's network module.

It exists because **networkmanager-dmenu does not work with hyprlauncher**. That
script carries a hardcoded table of supported launchers — bemenu, dmenu, fuzzel,
rofi, tofi, walker, wmenu, wofi — and appends per-launcher prompt flags by
binary name. hyprlauncher is not in it, so autodetection fell through to a
binary called `dmenu` that does not exist here (`FileNotFoundError: 'dmenu'`),
and even with a correct `config.ini` naming hyprlauncher explicitly, the menu
came back empty with no error.

Passwords are typed hidden, in a foot terminal, and never appear on a command
line. Anything the menu does not cover opens `nmtui`.

### `phone-menu`

The same idea for a phone paired through `kcd` (KDE Connect): send the clipboard
or files, browse the phone's storage over `sshfs`, control media, ring it. Bound
to `SUPER + T` and to a click on waybar's phone module.

### `vim-menu`

`hyprlauncher --dmenu` with vim keys, used by both menus above: `j` and `k`
move, `l` selects, `q` closes, `/` starts typing a filter. hyprlauncher only
knows the arrow keys, so while the menu is open a Hyprland submap (`menu`, in
`conf/keybindings.lua`) translates them.

### `cheatsheet`

Lists every shortcut in hyprlauncher; type to search. Bound to `SUPER + /`.
Hyprland's come from the running compositor, so **a bind shows up only if it has
a `description`**. Neovim's keymaps and the zsh aliases are read from their
config files. Gestures, yazi and fzf keys are written in the script.

### Adding another

Scripts go in `bin/.local/bin/`, `chmod +x` (git tracks the exec bit, so it
survives a clone). `~/.local/bin` is put on `PATH` by `conf/environment.lua` via
`hl.env` — **not** by `.zshrc`, because Hyprland keybinds, waybar click actions
and systemd user services never read `.zshrc`.

---

## What is NOT in here, and why

**Anything reproducible from a package.** The GTK4 stylesheet is a symlink into
`/usr/share/themes/`, so [`install.sh`](https://git.h0stb3rry.org/r1ck/dotfiles/src/branch/main/install.sh)` post` recreates it rather than tracking a
dangling link. Stow refuses to stow a symlink anyway.

**Anything a program writes.** MPD's `database` and `sticker.sql`, yazi and btop
state. Stow links a whole directory if the target does not exist, and MPD would
then write *into the repo*. `install.sh dirs` creates `~/.config/mpd` first, so
only `mpd.conf` is linked: run `dirs` before `stow`.

**The GTK settings database.** GTK3 on Wayland reads a binary dconf database,
which cannot be tracked. `install.sh post` fills it from
`gtk-3.0/settings.ini`, so change the theme there and not in nwg-look.

---

## Maintenance

```bash
git pull
./install.sh dirs
./install.sh stow                   # also prunes links to deleted files
./install.sh check                  # packages added to the list since; git pull installs nothing
```

Adding a package:

```bash
mkdir -p newpkg/.config/newpkg
mv ~/.config/newpkg/config newpkg/.config/newpkg/
stow newpkg
echo '!newpkg/**' >> .gitignore
```

Checks worth running before a commit:

```bash
find . -path ./.git -prune -o -type l -print      # symlinks moved in by mistake
find . -path ./.git -prune -o -size +100k -print  # something large crept in
git check-ignore -v <path>                        # which rule matches
```

Installed explicitly but listed nowhere:

```bash
comm -13 <(cat packages*.txt | grep -v '^#' | awk 'NF {print $1}' | sort -u) <(pacman -Qeq | sort)
```

`packages.txt` is for every machine. Each `packages-<group>.txt` is an optional
group the installer asks about, described by its first line.

**Every comment in [`packages.txt`](https://git.h0stb3rry.org/r1ck/dotfiles/src/branch/main/packages.txt) and the group files must start at column 0** — indented comments
are not filtered by `grep -v '^#'` and `awk` then emits `#` as a package name.

---
