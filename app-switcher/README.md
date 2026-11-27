# App switcher

A macOS-style Alt+Tab app switcher for Omarchy.

![The app switcher](screenshot.png)

- **Tap Alt+Tab** to jump straight back to the app you were just using. No
  switcher appears.
- **Hold Alt and tap Tab** to show your open apps, most recently used first.
  Keep tapping Tab to move right, or press Shift+Tab to go back. Let go of Alt
  to switch.
- **While it's showing:** Escape cancels, the arrow keys move the selection,
  and clicking an icon switches to it.

Windows are grouped by app, like macOS: an app with several windows shows once,
and picking it brings forward its most recently used window. The switcher
follows your Omarchy theme.

## Install

From the repository root:

```bash
./install.sh app-switcher
```

This replaces Omarchy's default Alt+Tab and Alt+Shift+Tab, which cycle through
windows without showing anything. The bindings it adds are in
[`bindings.lua`](bindings.lua). Remove it with `./install.sh --remove
app-switcher` to get Omarchy's default back.

## Limitations

- Minimized windows and windows on special workspaces (like the scratchpad)
  aren't listed.
- There's no shortcut yet for cycling between windows of the same app (macOS's
  Cmd+`).
- Apps without a desktop entry get a generic icon.
