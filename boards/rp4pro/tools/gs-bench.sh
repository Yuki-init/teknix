#!/bin/sh
# gs-bench.sh [present_mode] [frames] [extra gamescope args...]: run vkcube under gamescope as alarm,
# print vkcube fps and the KMS primary-plane flip rate.
PM=${1:-2}; N=${2:-600}; shift 2 2>/dev/null; ARGS=${*:--W 750 -H 1334}
cat > /tmp/gs-bench-inner.sh <<EOS
#!/bin/sh
read a b < /proc/uptime
vkcube --present_mode $PM --c $N >/tmp/vkcube.log 2>&1
read c d < /proc/uptime
echo "\$a \$c" > /tmp/vk.t
EOS
chmod 755 /tmp/gs-bench-inner.sh; rm -f /tmp/vk.t
su alarm -s /bin/sh -c "cd /tmp; XDG_RUNTIME_DIR=/run/user/1000 LIBSEAT_BACKEND=seatd timeout 60 gamescope --backend drm $ARGS -- /tmp/gs-bench-inner.sh > /tmp/gs-bench.log 2>&1" &
sleep 8; fbwatch /sys/kernel/debug/dri/1/state 4; wait
if [ -s /tmp/vk.t ]; then
	awk -v pm=$PM -v n=$N '{d=$2-$1; printf "present_mode %s: vkcube %d frames in %.1f s = %.1f fps\n", pm, n, d, n/d}' /tmp/vk.t
else
	echo "vkcube failed:"; tail -5 /tmp/vkcube.log
fi
