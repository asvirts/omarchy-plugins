# omarchy-plugins

Plugins for [Omarchy](https://omarchy.org/)'s shell.

| Plugin | What it does |
|--------|--------------|
| [app-switcher](app-switcher/) | macOS-style Alt+Tab app switcher |

## Install

```bash
git clone https://github.com/asvirts/omarchy-plugins.git
cd omarchy-plugins
./install.sh app-switcher
```

`install.sh` copies the plugin into `~/.config/omarchy/plugins/`, enables it,
adds any key bindings it needs to `~/.config/hypr/bindings.lua` (between
marker comments, after backing the file up), and restarts the Omarchy shell.

To update, `git pull` and run `./install.sh <plugin>` again.
To uninstall, run `./install.sh --remove <plugin>`.
`./install.sh --list` lists the plugins.

> Plugins run as unsandboxed code inside the Omarchy shell. Read the code
> before installing — that goes for these too.

Why not `omarchy plugin add`? That command installs one plugin per repository,
and this repository holds several.

## Requirements

A recent Omarchy (the Lua-configured Hyprland and Quickshell-based
`omarchy-shell`). Built and tested on Hyprland 0.56.2. These plugins rely on
parts of the Omarchy shell that aren't a stable API, so an Omarchy update can
break them; open an issue if one does.

## License

[MIT](LICENSE)
