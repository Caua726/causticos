# desktop — the default. The system as it actually is: compositor, window
# manager, terminal, launcher, and the tools.
#
# /init is the COMPOSITOR, not the window manager. The compositor is the
# mechanism half — it owns the framebuffer and the input devices and hands the
# device fds down to /wm.cse through fdacts. The window manager is the policy
# half: geometry, focus, decoration. Installing wm.cse as /init (which one of
# the old seed scripts still did) skips the compositor entirely.

include base

init compositor

bin  wm
bin  launcher
bin  wterm
bin  newterm
bin  open
bin  wmpat
bin  wmprobe

# The window manager's shipped configuration. /var/wm/config.cst — the user's —
# is read after this one and overrides it key by key, and /var/wm also holds the
# saved layout. The directory has to exist for either to work.
file userspace/wm/wm.default.cst  /etc/wm.cst
dir  /var/wm

# Fonts for the programs that lay out text themselves — caustic-media's
# toolkit finds them in /fonts. Noto Sans and Noto Sans Mono, SIL Open Font
# License 1.1 (OFL.txt beside them).
dir  /fonts
file assets/fonts/NotoSans-Regular.ttf     /fonts/NotoSans-Regular.ttf
file assets/fonts/NotoSans-Bold.ttf        /fonts/NotoSans-Bold.ttf
file assets/fonts/NotoSans-Italic.ttf      /fonts/NotoSans-Italic.ttf
file assets/fonts/NotoSans-BoldItalic.ttf  /fonts/NotoSans-BoldItalic.ttf
file assets/fonts/NotoSansMono-Regular.ttf /fonts/NotoSansMono-Regular.ttf
file assets/fonts/OFL.txt                  /fonts/OFL.txt
