# desktop — the default. The system as it actually is: compositor, window
# manager, terminal, launcher, the tools, and the programs on caustic-media's
# toolkit (the file manager, the image viewer and the text editor) with their
# fonts.
#
# /init is the COMPOSITOR, not the window manager. The compositor is the
# mechanism half — it owns the framebuffer and the input devices and hands the
# device fds down to /wm.cse through fdacts. The window manager is the policy
# half: geometry, focus, decoration. Installing wm.cse as /init (which one of
# the old seed scripts still did) skips the compositor entirely.

include base

init compositor

bin  wm
bin  backdrop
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
# The horizon (the default living background) is shown from this picture,
# and drawn without it when it is missing.
dir  /etc/wallpapers
file assets/wallpapers/horizon.webp  /etc/wallpapers/horizon.webp
dir  /var/wm

# The toolkit's programs keep their windows, fonts and images in memory of
# their own: a 3840x2160 photo is 33 MB decoded. 64 MB is not enough for one of
# them to open.
memory 256M

# Their toolkit lays out its own text, and finds its fonts in /fonts.
# Noto Sans and Noto Sans Mono, SIL Open Font License 1.1 (OFL.txt beside them).
dir  /fonts
file assets/fonts/NotoSans-Regular.ttf     /fonts/NotoSans-Regular.ttf
file assets/fonts/NotoSans-Bold.ttf        /fonts/NotoSans-Bold.ttf
file assets/fonts/NotoSans-Italic.ttf      /fonts/NotoSans-Italic.ttf
file assets/fonts/NotoSans-BoldItalic.ttf  /fonts/NotoSans-BoldItalic.ttf
file assets/fonts/NotoSansMono-Regular.ttf /fonts/NotoSansMono-Regular.ttf
file assets/fonts/OFL.txt                  /fonts/OFL.txt

# The programs on caustic-media's toolkit (userspace/apps/): the file manager,
# the image viewer, the text editor.
bin  files
bin  imgview
bin  texto
bin  thumbgen
bin  wallpaper
bin  config
# Putting the system on a disk (apps/instalar), and its filesystem maker.
bin  instalar
bin  mkfs
