# full — everything an image can carry: the desktop, with caustic-media's
# programs and their fonts, and the toolchain with its own sources (dev).
#
#   caustic-mk run run -- --profile full

include dev

# Twenty landscape photos to try the image viewer on, when assets/photos has
# been filled (they are not in the repository: CREDITS.tsv says whose they are).
opt mirror assets/photos /photos
