-- Extra autostart processes.
-- o.launch_on_start("my-service")

-- RP4 Pro: the on-screen keyboard, hidden until Y on the gamepad shows it. The gamepad as mouse and keys
-- (rp4-padmouse: Start = Omarchy menu, Home = close window, L1/R1 = workspaces) comes with teknix-desktop-session.
o.launch_on_start("wvkbd-mobintl --hidden -L 260")
