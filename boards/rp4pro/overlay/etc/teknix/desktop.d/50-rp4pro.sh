# Retroid Pocket 4 Pro: desktop mode environment for every desktop (sourced by teknix-desktop-session; Omarchy's
# Hyprland also gets it from ~/.config/uwsm/env.d/50-rp4pro).
# Valkyrie GL/EGL/GBM knows the Mali-G77; Arch Mesa falls back to zink/llvmpipe, which cannot allocate the panel's
# buffers ("WSI pitch not properly aligned").
. /etc/profile.d/valkyrie-gl.sh
# Display controller = mediatek-drm (card1); panfrost (card0) only renders. Aquamarine (Hyprland) and wlroots
# (labwc, Sway, niri's smithay reads neither) name it differently.
export AQ_DRM_DEVICES=/dev/dri/card1 WLR_DRM_DEVICES=/dev/dri/card1
# Valkyrie GL has no GLX: SDL and Qt under Xwayland use EGL.
export SDL_VIDEO_X11_FORCE_EGL=1 SDL_VIDEO_FORCE_EGL=1 QT_XCB_GL_INTEGRATION=xcb_egl
# the built-in gamepad as mouse and keys, on every desktop
DESKTOP_HELPERS="rp4-padmouse"
