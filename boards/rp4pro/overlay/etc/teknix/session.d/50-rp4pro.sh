# Retroid Pocket 4 Pro: handheld session environment (sourced by teknix-handheld-session).
. /etc/profile.d/valkyrie-gl.sh
# Valkyrie GL ships EGL only; GLX would fall back to system Mesa (zink). Make SDL use EGL under Xwayland.
export SDL_VIDEO_X11_FORCE_EGL=1 SDL_VIDEO_FORCE_EGL=1
# Panel is 750x1334 portrait, mounted sideways; the frontend renders landscape.
GS_OUT=${GS_OUT:--W 750 -H 1334}
GS_GAME=${GS_GAME:--w 1334 -h 750}
# Qt 5 (Pegasus) under Xwayland: use EGL, as Valkyrie GL has no GLX.
export QT_XCB_GL_INTEGRATION=xcb_egl
