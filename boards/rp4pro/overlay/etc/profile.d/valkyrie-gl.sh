# Valkyrie GL/EGL/GBM (knows the Mali-G77) from /opt/valkyrie-gl, instead of Arch Mesa 26.3 (llvmpipe here).
export __EGL_VENDOR_LIBRARY_FILENAMES=/opt/valkyrie-gl/share/glvnd/egl_vendor.d/50_mesa.json
export LD_LIBRARY_PATH=/opt/valkyrie-gl/lib${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}
export GBM_BACKENDS_PATH=/opt/valkyrie-gl/lib/gbm
export LIBGL_DRIVERS_PATH=/opt/valkyrie-gl/lib/dri
