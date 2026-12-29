# random_asm.s — CPU entropy and identification primitives.
#
# Same discipline as smp_asm.s: caustic-as silently DROPS mnemonics it does
# not recognise, so anything exotic is emitted as raw bytes with the Intel
# mnemonic in the comment beside it. A dropped instruction here would not
# fail to build — it would produce a random number generator that returns
# whatever was in rax, which is exactly the kind of silence this file exists
# to avoid.
#
# These live in a .s rather than inline asm because cpuid clobbers all four
# of eax/ebx/ecx/edx, and rbx is callee-saved: doing that inside a Caustic
# function would corrupt whatever the compiler had parked there.
#
# ABI: SysV AMD64 — args in rdi, rsi, rdx, rcx, r8, r9; return in rax.

.section .text

# void random_cpuid_into(uint32_t leaf /*edi*/, uint32_t subleaf /*esi*/,
#                        uint64_t *out /*rdx*/)
# Writes out[0..3] = eax, ebx, ecx, edx. A 32-bit write zeroes the upper half
# of the destination register, so storing the full 64-bit register yields the
# zero-extended value with no masking needed.
.globl random_cpuid_into
random_cpuid_into:
    .byte   0x53                          # push rbx   (callee-saved; cpuid clobbers it)
    .byte   0x49, 0x89, 0xD0              # mov r8, rdx  (cpuid clobbers rdx)
    .byte   0x89, 0xF8                    # mov eax, edi
    .byte   0x89, 0xF1                    # mov ecx, esi
    .byte   0x0F, 0xA2                    # cpuid
    .byte   0x49, 0x89, 0x00              # mov [r8], rax
    .byte   0x49, 0x89, 0x58, 0x08        # mov [r8+8], rbx
    .byte   0x49, 0x89, 0x48, 0x10        # mov [r8+16], rcx
    .byte   0x49, 0x89, 0x50, 0x18        # mov [r8+24], rdx
    .byte   0x5B                          # pop rbx
    ret

# void random_rdseed_into(uint64_t *out /*rdi*/, uint64_t *ok /*rsi*/)
# RDSEED draws from the raw entropy source behind the DRBG, so it is the
# right primitive for seeding. It legitimately fails when the pool is
# momentarily drained — the carry flag reports that, and the caller retries.
# *ok = 1 on success, 0 on failure.
#
# Both results come back through pointers rather than rax: the Caustic wrapper
# has a prologue, and a function whose value is "whatever the call left in rax"
# is one the compiler is entitled to overwrite. Same shape as smp_asm.s.
.globl random_rdseed_into
random_rdseed_into:
    .byte   0x48, 0x0F, 0xC7, 0xF8        # rdseed rax
    .byte   0x48, 0x89, 0x07              # mov [rdi], rax   (MOV leaves flags alone)
    .byte   0x0F, 0x92, 0xC0              # setc al
    .byte   0x0F, 0xB6, 0xC0              # movzx eax, al
    .byte   0x48, 0x89, 0x06              # mov [rsi], rax
    ret

# void random_rdrand_into(uint64_t *out /*rdi*/, uint64_t *ok /*rsi*/)
# The hardware DRBG. Cheaper and far less likely to fail than RDSEED, and
# still a NIST SP 800-90A generator — the fallback when RDSEED is absent or
# starved. *ok = 1 on success, 0 on failure.
.globl random_rdrand_into
random_rdrand_into:
    .byte   0x48, 0x0F, 0xC7, 0xF0        # rdrand rax
    .byte   0x48, 0x89, 0x07              # mov [rdi], rax
    .byte   0x0F, 0x92, 0xC0              # setc al
    .byte   0x0F, 0xB6, 0xC0              # movzx eax, al
    .byte   0x48, 0x89, 0x06              # mov [rsi], rax
    ret

# void random_rdtsc_into(uint64_t *out /*rdi*/)
# The timestamp counter. Not entropy by itself, but the low bits of the
# interval between unrelated events (an interrupt, a disk completion) carry
# some, which is what the jitter pool collects when no TRNG exists.
.globl random_rdtsc_into
random_rdtsc_into:
    .byte   0x0F, 0x31                    # rdtsc            (edx:eax)
    .byte   0x48, 0xC1, 0xE2, 0x20        # shl rdx, 32
    .byte   0x48, 0x09, 0xD0              # or rax, rdx
    .byte   0x48, 0x89, 0x07              # mov [rdi], rax
    ret

# The kernel's bulk memory primitives. The Caustic compiler emits a byte
# loop for a [u8] loop; these let the hot paths (PMM zeroing, user copies,
# IPC rings) use the CPU's string engine instead.
#
# void memzero_asm(void *dst /*rdi*/, uint64_t n /*rsi*/)
.globl memzero_asm
memzero_asm:
    .byte   0x48, 0x89, 0xF1              # mov rcx, rsi
    .byte   0x31, 0xC0                    # xor eax, eax
    .byte   0xFC                          # cld
    .byte   0xF3, 0xAA                    # rep stosb
    ret

# void memcpy_asm(void *dst /*rdi*/, const void *src /*rsi*/, uint64_t n /*rdx*/)
#
# rep movsb, except when the destination is a little ahead of the source in
# the 4 KiB page (1 to 511 bytes, modulo 4096). Then every store has the same
# low 12 address bits as a load the copy makes a few bytes later; the CPU
# cannot tell them apart in time (4K aliasing), takes each load as dependent on
# the store, and the copy crawls: 4 KiB from a page-aligned buffer to one 8
# bytes in (a heap block past its header) measured 3600-19000 cycles against
# 250-340 when both are aligned. Copied from the end down, a store only ever
# matches a load already done, so the body goes backwards in 32-byte blocks
# and the few bytes in front of them forwards. Buffers that overlap are not
# memcpy's case, as before.
#
# Clobbers rax, rcx, rdx, rsi, rdi, r8-r11 (caller-saved; every caller is a
# function whose body is this one call).
.globl memcpy_asm
memcpy_asm:
    mov rcx, rdx
    cmp rdx, 256
    jb .Lmc_fwd
    mov rax, rdi
    sub rax, rsi
    and rax, 4095
    cmp rax, 0
    je .Lmc_fwd
    cmp rax, 512
    jae .Lmc_fwd
    mov r8, rdx
    and r8, 31                            # bytes in front of the blocks
    mov r9, rsi
    add r9, rdx                           # source end
    mov r10, rdi
    add r10, rdx                          # destination end
    shr rcx, 5                            # 32-byte blocks
.Lmc_back:
    mov rax, QWORD PTR [r9-8]
    mov rdx, QWORD PTR [r9-16]
    mov rsi, QWORD PTR [r9-24]
    mov r11, QWORD PTR [r9-32]
    mov QWORD PTR [r10-8], rax
    mov QWORD PTR [r10-16], rdx
    mov QWORD PTR [r10-24], rsi
    mov QWORD PTR [r10-32], r11
    sub r9, 32
    sub r10, 32
    sub rcx, 1
    jne .Lmc_back
    mov rcx, r8
    mov rdi, r10
    sub rdi, r8
    mov rsi, r9
    sub rsi, r8
.Lmc_fwd:
    .byte   0xFC                          # cld
    .byte   0xF3, 0xA4                    # rep movsb
    ret

# void hpet_cas_into(int64_t *p /*rdi*/, int64_t expect /*rsi*/,
#                    int64_t new /*rdx*/, int64_t *out /*rcx*/)
# *p = new if *p still holds expect; *out = what *p held. The extended HPET
# count (hpet.read_counter) is published with it, lock-free.
.globl hpet_cas_into
hpet_cas_into:
    .byte   0x48, 0x89, 0xF0              # mov rax, rsi
    .byte   0xF0, 0x48, 0x0F, 0xB1, 0x17  # lock cmpxchg QWORD PTR [rdi], rdx
    .byte   0x48, 0x89, 0x01              # mov QWORD PTR [rcx], rax
    ret

# void memset_asm(void *dst /*rdi*/, int v /*rsi*/, uint64_t n /*rdx*/)
.globl memset_asm
memset_asm:
    .byte   0x48, 0x89, 0xF0              # mov rax, rsi
    .byte   0x48, 0x89, 0xD1              # mov rcx, rdx
    .byte   0xFC                          # cld
    .byte   0xF3, 0xAA                    # rep stosb
    ret

# The TSC clock (tscclock.cst).
#
# void clock_rdtsc_into(uint64_t *out /*rdi*/)
# rdtsc after an lfence, so the reading is not hoisted above the loads that
# precede it (the pvclock fields, read under their version number).
.globl clock_rdtsc_into
clock_rdtsc_into:
    .byte   0x0F, 0xAE, 0xE8              # lfence
    .byte   0x0F, 0x31                    # rdtsc            (edx:eax)
    .byte   0x48, 0xC1, 0xE2, 0x20        # shl rdx, 32
    .byte   0x48, 0x09, 0xD0              # or rax, rdx
    .byte   0x48, 0x89, 0x07              # mov [rdi], rax
    ret

# void clock_mulshr32_into(uint64_t a /*rdi*/, uint64_t b /*rsi*/, uint64_t *out /*rdx*/)
# *out = (a * b) >> 32 over the full 128-bit product: a tick count scaled by a
# 32.32 fixed-point rate, which overflows 64 bits after a few milliseconds of
# ticks if multiplied in 64.
.globl clock_mulshr32_into
clock_mulshr32_into:
    .byte   0x49, 0x89, 0xD0              # mov r8, rdx      (mul clobbers rdx)
    .byte   0x48, 0x89, 0xF8              # mov rax, rdi
    .byte   0x48, 0xF7, 0xE6              # mul rsi          (rdx:rax = rax * rsi)
    .byte   0x48, 0x0F, 0xAC, 0xD0, 0x20  # shrd rax, rdx, 32
    .byte   0x49, 0x89, 0x00              # mov [r8], rax
    ret
