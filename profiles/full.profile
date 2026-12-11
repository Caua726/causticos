# full — everything a desktop image can carry: caustic-media's programs and
# their fonts (media), and the toolchain with its own sources (dev).
#
#   caustic-mk run run -- --profile full
#
# Both include desktop; a second include writes the same files again, and later
# writes win, so the overlap costs nothing. media's `memory 256M` is also what
# rebuilding the compiler on the device takes.

include media
include dev
