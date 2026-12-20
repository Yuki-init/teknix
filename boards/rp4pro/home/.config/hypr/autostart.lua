-- Extra autostart processes.
-- o.launch_on_start("my-service")

-- RP4 Pro: built-in gamepad as mouse/keys (/usr/local/bin/rp4-padmouse: Start = Omarchy menu,
-- Home = close window, L1/R1 = workspaces, Y = on-screen keyboard), on-screen keyboard hidden.
o.launch_on_start("rp4-padmouse")
o.launch_on_start("wvkbd-mobintl --hidden -L 260")

-- RP4 Pro: built-in panel off while a USB-C monitor is connected (/usr/local/bin/rp4-panel-auto).
o.launch_on_start("rp4-panel-auto")
