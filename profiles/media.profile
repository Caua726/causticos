# media — the desktop, and what caustic-media's programs need from the root.
#
# Their toolkit lays out its own text, and finds its fonts in /fonts. About
# 3 MB, held in memory with the rest of the live root: not in every desktop,
# only in an image made for running them.
#
#   caustic-mk run iso -- --profile media

include desktop

# Noto Sans and Noto Sans Mono, SIL Open Font License 1.1 (OFL.txt beside them).
dir  /fonts
file assets/fonts/NotoSans-Regular.ttf     /fonts/NotoSans-Regular.ttf
file assets/fonts/NotoSans-Bold.ttf        /fonts/NotoSans-Bold.ttf
file assets/fonts/NotoSans-Italic.ttf      /fonts/NotoSans-Italic.ttf
file assets/fonts/NotoSans-BoldItalic.ttf  /fonts/NotoSans-BoldItalic.ttf
file assets/fonts/NotoSansMono-Regular.ttf /fonts/NotoSansMono-Regular.ttf
file assets/fonts/OFL.txt                  /fonts/OFL.txt
