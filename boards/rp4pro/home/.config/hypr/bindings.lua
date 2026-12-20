-- Keep only your personal keybinding overrides here. Add new bindings with
-- o.bind or replace defaults with o.rebind.

-- See current bindings and descriptions:
--   omarchy menu keybindings --print

-- Change an existing binding. o.rebind takes the same arguments as o.bind.
-- o.rebind("SUPER + SHIFT + F", "File manager", { launch = "flea" })

-- Disable a default binding without replacing it.
-- hl.unbind("SUPER + SHIFT + B")

-- RP4 Pro: a tap on the power button suspends, handled system-wide by teknix-powerkey.service so it
-- works the same in handheld mode. Omarchy opens its power menu on the key; drop that so a tap
-- doesn't also leave the menu open on wake. The menu is still Super+Escape (or Start > System).
hl.unbind("XF86PowerOff")
