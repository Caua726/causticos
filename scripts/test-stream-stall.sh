#!/bin/bash
# test-stream-stall.sh — test-stream.sh against a source that goes quiet once
# for 300 ms: longer than the ring, shorter than the player's reserve.
STREAM_SRC=stream-stall.wav exec bash "$(dirname "$0")/test-stream.sh"
