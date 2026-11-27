-- macOS-style app switcher (asvirts.app-switcher).
-- Hold Alt, tap Tab (Shift+Tab goes back), release Alt to switch.
-- Replaces Omarchy's ALT+TAB / ALT+SHIFT+TAB window cycling.
local app_switcher = "omarchy-shell -q shell call asvirts.app-switcher "
o.rebind("ALT + TAB", "App switcher: next app", app_switcher .. "next x")
o.rebind("ALT + SHIFT + TAB", "App switcher: previous app", app_switcher .. "prev x")
o.bind("ALT_L", "App switcher: switch on Alt release", app_switcher .. "commit x",
  { release = true, transparent = true, ignore_mods = true, non_consuming = true })
o.bind("ALT_R", "App switcher: switch on Alt release", app_switcher .. "commit x",
  { release = true, transparent = true, ignore_mods = true, non_consuming = true })
