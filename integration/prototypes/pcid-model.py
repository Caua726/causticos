#!/usr/bin/env python3
"""Every interleaving of the PCID protocol (vmm.cr3_switch, tlb.tlb_shootdown).

cpu 0 runs address space A, B, A, B, A (tags shared or not), and may fill its
TLB or read through it at any point of a program step; cpu 1 replaces A's page twice: PTE
store, bump, look at cur_pml4, shootdown if cpu 0 shows A, free. A read by
cpu 0 under A that returns a frame already freed is the bug. `python3
pcid-model.py` checks the protocol and that each mutant is caught.
"""
import sys
PROG = 'ABABA'
def explore(mut, tagof):
    # cpu0: (index in PROG, phase, seq read, loaded space)  phases: 0 running, 1 published, 2 seq read
    start = (0, 0, 0, 'A', 'A', 0, 0, 0, frozenset(), (), ((tagof['A'], ('A', 0)),), 0, 0, 0, False)
    # idx ph rseq loaded cur pte seq ipi freed tlb(tag->(space,frame)) slots w(step) round target halted
    seen, todo = {start}, [start]
    while todo:
        st = todo.pop()
        idx, ph, rs, loaded, cur, pte, seq, ipi, freed, tlb, slots, w, rnd, tgt, _ = st
        T, S = dict(tlb), dict(slots); tag = tagof[loaded]; out = []
        def add(**k):
            d = dict(idx=idx, ph=ph, rs=rs, loaded=loaded, cur=cur, pte=pte, seq=seq, ipi=ipi, freed=freed,
                     tlb=tlb, slots=slots, w=w, rnd=rnd, tgt=tgt, h=False); d.update(k); out.append(tuple(d.values()))
        pack = lambda d: tuple(sorted(d.items()))
        # the cpu walks for the loaded space whenever it likes (B's page never changes)
        if tag not in T:
            T2 = dict(T); T2[tag] = (loaded, pte if loaded == 'A' else -1); add(tlb=pack(T2))
        # user code runs only outside a switch
        if ph == 0 and tag in T:
            sp, fr = T[tag]
            if sp != loaded: return 'read of another address space'
            if loaded == 'A' and fr in freed: return 'read of a freed frame'
        # the shootdown is served with interrupts on, under whatever tag is loaded
        if ipi and ph == 0:
            T2 = dict(T); T2.pop(tag, None); add(ipi=0, tlb=pack(T2))
        # the switch (interrupts off)
        if ph == 0 and idx + 1 < len(PROG):
            if mut == 'seq-first': add(ph=1, rs=seq)
            else: add(ph=1, cur=PROG[idx + 1])
        if ph == 1:
            if mut == 'seq-first': add(ph=2, cur=PROG[idx + 1])
            else: add(ph=2, rs=seq)
        if ph == 2:
            n = PROG[idx + 1]; nt = tagof[n]; s = S.get(nt); T2 = dict(T)
            keep = s is not None and (s[0] == n or mut == 'owner') and (s[1] == rs or mut == 'ignore-seq')
            S2 = dict(S)
            if not keep:
                T2.pop(nt, None); S2[nt] = (n, rs)
            add(idx=idx + 1, ph=0, loaded=n, tlb=pack(T2), slots=pack(S2))
        # cpu 1
        if rnd < 2:
            old = pte - 1
            if w == 0: add(pte=pte + 1, w=1)
            elif w == 1:
                if mut == 'look-first': add(tgt=int(cur == 'A'), w=2)
                else: add(seq=seq + (mut != 'no-bump'), w=2)
            elif w == 2:
                if mut == 'look-first': add(seq=seq + 1, w=3)
                else: add(tgt=int(cur == 'A'), w=3)
            elif w == 3: add(ipi=1 if tgt and mut != 'no-ipi' else ipi, w=4)
            elif w == 4 and not ipi: add(freed=freed | {old}, w=0, rnd=rnd + 1)
        for s2 in out:
            if s2 not in seen: seen.add(s2); todo.append(s2)
    return len(seen)
rc = 0
for tags in ({'A': 1, 'B': 2}, {'A': 1, 'B': 1}):
    r = explore('', tags); print('tags', tags, 'protocol:', r); rc |= not isinstance(r, int)
for m in ('no-bump', 'ignore-seq', 'look-first', 'seq-first', 'no-ipi', 'owner'):
    rs = [explore(m, t) for t in ({'A': 1, 'B': 2}, {'A': 1, 'B': 1})]
    caught = any(isinstance(r, str) for r in rs); print('mutant', m, 'caught' if caught else 'NOT caught', [r for r in rs if isinstance(r, str)][:1]); rc |= (not caught)
sys.exit(rc)
