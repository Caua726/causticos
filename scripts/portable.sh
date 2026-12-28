# portable.sh — the handful of things that are not the same on every host.
#
# Sourced by the entry scripts. Two differences bite in practice and both have
# an honest answer rather than a workaround:
#
#   PY          Python is `python3` on Linux and in MSYS2, and frequently just
#               `python` on Windows (the python.org installer, and the Store
#               stub). Hardcoding `python3` fails there with "command not found"
#               for a Python that is installed and on PATH.
#
#   qemu_accel  Hardware virtualisation has a different name per host: KVM on
#               Linux, WHPX on Windows (Hyper-V), HVF on macOS. Passing
#               -enable-kvm on Windows is not slower, it is a hard error.
#               Everything falls back to TCG, which for a system this small
#               costs about 20% of boot time — measured, 3.4s vs 2.8s to a
#               ready desktop — so a machine with no acceleration at all is a
#               perfectly usable one.

# Python, by whichever name it has here.
if [ -z "${PY:-}" ]; then
    if command -v python3 >/dev/null 2>&1; then PY=python3
    elif command -v python >/dev/null 2>&1; then PY=python
    else PY=python3   # let it fail by name, so the error says what is missing
    fi
fi
export PY

# Echo the QEMU accelerator to use, and nothing else. `tcg` is always available.
qemu_accel() {
    case "$(uname -s 2>/dev/null || echo unknown)" in
        Linux)
            # WSL2 exposes /dev/kvm when nested virtualisation is on; without it
            # this correctly reports tcg rather than failing at launch.
            [ -w /dev/kvm ] && { echo kvm; return; } ;;
        Darwin)
            echo hvf; return ;;
        MINGW*|MSYS*|CYGWIN*)
            # Hyper-V's platform API. Present when "Windows Hypervisor Platform"
            # is enabled; QEMU refuses at startup when it is not, so ask first.
            if qemu-system-x86_64 -accel help 2>/dev/null | grep -qi whpx; then
                echo whpx; return
            fi ;;
    esac
    echo tcg
}

# True when the host is Windows-with-a-unix-shell (Git Bash / MSYS2). QEMU there
# is a native Windows binary and wants Windows paths, while the shell hands it
# MSYS ones — callers that pass a path to QEMU have to convert.
is_windows_shell() {
    case "$(uname -s 2>/dev/null || echo unknown)" in
        MINGW*|MSYS*|CYGWIN*) return 0 ;;
        *) return 1 ;;
    esac
}

# A path QEMU will accept. On MSYS, `cygpath -w` turns /c/foo into C:\foo;
# everywhere else the path is already right.
hostpath() {
    if is_windows_shell && command -v cygpath >/dev/null 2>&1; then
        cygpath -w "$1"
    else
        printf '%s' "$1"
    fi
}

# qemu_hmp <socket> <command> — one command to a QEMU human monitor on a unix
# socket, and back once QEMU has taken it (its prompt again). Python, which the
# scripts already need, rather than socat: the tests piped into socat with the
# errors thrown away, so on a host without socat every key a test "typed" went
# nowhere, and a shell that never saw its input failed as if the guest were at
# fault. A monitor that is gone (QEMU already quit) is not an error — the last
# command of a test is often `quit`.
qemu_hmp() {
    "$PY" - "$1" "$2" <<'PYEOF'
import socket, sys, time
path, cmd = sys.argv[1], sys.argv[2]
s = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
try:
    s.connect(path)
except OSError:
    sys.exit(0)
s.settimeout(5)
def until_prompt(buf=b""):
    while b"(qemu)" not in buf:
        try:
            chunk = s.recv(4096)
        except OSError:
            return buf
        if not chunk:
            return buf
        buf += chunk
    return buf
until_prompt()
s.sendall(cmd.encode() + b"\n")
if cmd.strip() != "quit":
    until_prompt()
s.close()
PYEOF
}
