# PERFORMANCE_STATUS — inventário item a item

Branch: `agent/night-os`
Worktree: `/home/caua/Documentos/Projetos-Pessoais/.agent-night-os`
Base: `19e1629`
Plano: `PERFORMANCE_MASTER_PLAN.md`
Data: 2026-11-22

Este arquivo é o inventário de acompanhamento. Cada subitem do plano tem uma
linha. Os estados permitidos são exatamente:

- `TODO` — não iniciado.
- `IN_PROGRESS` — iniciado, sem evidência final.
- `VERIFIED_DONE` — código no branch + correção verificada + evidência
  registrada.
- `BLOCKED` — depende de repositório externo, hardware, decisão de produto ou
  pré-requisito que não está disponível.
- `NOT_APPLICABLE` — a medição/código mostra que o custo não existe ou que a
  mudança não se aplica ao escopo.

`VERIFIED_DONE` só foi usado depois de reler o código atual e a evidência dos
commits. Nenhum item foi marcado por memória ou por suposição.

## Resumo

| Estado | Quantidade |
|---|---:|
| TODO | 0 |
| IN_PROGRESS | 0 |
| VERIFIED_DONE | 34 |
| BLOCKED | 8 |
| NOT_APPLICABLE | 39 |
| **Total** | **81** |

Observação: os 26 grupos do levantamento original estão cobertos. O documento
completo da auditoria não está disponível; ver §0.1 do plano. Os subitens foram
derivados do código, não recuperados do texto original.

## Commits de código existentes

| Commit | Assunto | Itens | Estado |
|---|---|---|---|
| `f6d5bdd` | perfil só mede com `PROF=1` | G9.1 | VERIFIED_DONE |
| `eb2001a` | RTC 1×/s | G8.1 | VERIFIED_DONE |
| `318b22f` | wterm TEXT sem flush de pixels | G3.1 | VERIFIED_DONE |
| `4b0358e` | ASCII = 1 célula | G3.2 | VERIFIED_DONE |
| `e696c56` | shell 4096/um present por bloco | G4.1, G18.1 | VERIFIED_DONE |

Os commits `5b57d44`, `be974a5` e `af1d7e0` são documentação e não alteram
código. A instrução fala em "sete commits"; o branch tem oito desde a base —
cinco de código e três de docs.

## Inventário

### G1 — Desktop animado

| ID | Subitem | Estado | Evidência | Próxima ação |
|---|---|---|---|---|
| G1.1 | Re-bake do wallpaper + `damage_all` 1×/s | NOT_APPLICABLE | Só existe com `wallpaper image` sem imagem no disco (gradiente gerado): `wp_anim_tick` retorna 0 com o fundo vivo (`desk_on=1`, padrão `wallpaper horizon`). Estimativa: 1 repaint de 922 kpx/s × 9,7 µs/kpx ≈ 9 ms/s (~0,9%) | Nenhuma |
| G1.2 | Backdrop desenha coberto; `_covered` só maximizada | BLOCKED | `[MEDIDO]` `scripts/bench-desktop.sh` (PROF=1): o backdrop custa ~26 ms por quadro (passe da imagem/chão 13,3 ms, luz 11,7 ms, estrelas 0,6 ms) a ~13 quadros/s ≈ 35% de CPU, coberto ou não (exceto maximizado). Cópia de linhas por palavra: idêntica byte a byte (golden 12 casos) mas −5%, dentro do ruído — não commitada | Decisão de produto: (a) desenhar só retângulos visíveis (protocolo WM→backdrop + clip; faixa revelada fica 1 quadro atrasada ao mover janela), (b) luz em meia resolução (perda visual), (c) fps menor quando quase coberto |
| G1.3 | Parallax full-damage + fundo por retângulo | NOT_APPLICABLE | Idem G1.1: `wp_parallax` retorna 0 com `desk_on=1`; o fundo vivo segue o ponteiro dentro do backdrop | Nenhuma |

### G2 — Scheduler/context switch

| ID | Subitem | Estado | Evidência | Próxima ação |
|---|---|---|---|---|
| G2.1 | Alocações sob `sched_lock`; `pick_home_cpu` O(n) | NOT_APPLICABLE | `[MEDIDO]` build MEAS-TEMP (TSC 3,693 GHz): `create_user_thread_ex` = 11 chamadas, 1,3–2,0 M ciclos no total (~33–54 µs/thread); o spawn de 28 ms–2,4 s era carga da imagem do disco (resolvido por G5.1) | Nenhuma: a parte do scheduler é <0,1% do spawn |
| G2.2 | `pick_next`/runqueue/balance varrem bandas/árvore | NOT_APPLICABLE | `[MEDIDO]` rodada 2: `pick_next` ~1,6–1,8 mil ciclos (0,45 µs) sob carga; 30 k escolhas em 21 s = 14 ms (0,07%) | Nenhuma |
| G2.3 | Latência de IPC (parking) | VERIFIED_DONE | Pré-existente; comentário `channel.cst:20-30` (5.38 ms → 52–890 µs) | Nenhuma; não regredir |

### G3 — Terminal

| ID | Subitem | Estado | Evidência | Próxima ação |
|---|---|---|---|---|
| G3.1 | Flush de pixels em TEXT | VERIFIED_DONE | `318b22f`; `wterm_grid.cst:187-195`; clip-focus PASS | Nenhuma |
| G3.2 | ASCII = 1 célula sem tabela | VERIFIED_DONE | `4b0358e`; `repl.cst:263-272`; testes PASS | Nenhuma |
| G3.3 | wterm lê 256 B e `show` por leitura | VERIFIED_DONE | `228d518`; `scripts/test-wterm-output.sh` PASS 8/8; A/B `seq 1 100000`: 4096 mediana 0,63 s vs 256 1,47 s | Nenhuma |
| G3.4 | Scrollback repinta tela inteira | BLOCKED | `[CÓDIGO]`; `../Caustic/std/causticos/term.cst:320-360` | Autorização para repo externo |

### G4 — Shell fullscreen

| ID | Subitem | Estado | Evidência | Próxima ação |
|---|---|---|---|---|
| G4.1 | 256 → 4096, um present/bloco | VERIFIED_DONE | `e696c56`; `shell.cst:418-426`; shell-interaction PASS | Nenhuma |

### G5 — FAT32

| ID | Subitem | Estado | Evidência | Próxima ação |
|---|---|---|---|---|
| G5.1 | Um cluster por I/O + cópia byte a byte | VERIFIED_DONE | `b550fdd`: rajadas de clusters contíguos num `read_lba` (buffer DMA 64 KiB). A/B AHCI: posse `fs_lock` 12,3/11,5 s → 1,26/2,2 s; leitura máx 2,25/1,25 s → 77/32 ms; spawn total 3,9/2,95 s → 0,10/0,26 s. `test-fs-read` (novo) PASS 11/11 leitura, `verify.sh` 2/2, `power-button`/`clip-focus`/`tty-hold` PASS (0 janelas mortas; antes 3/3 FAIL) | Nenhuma |
| G5.2 | Cache FAT/hint/batch | VERIFIED_DONE | Pré-existente; `fat32_vol.cst:106-118`, `:459-527` | Nenhuma |
| G5.3 | `count_free` em páginas | VERIFIED_DONE | Pré-existente; `fat32_vol.cst:700-735` | Nenhuma |
| G5.4 | Escrita read-modify-write por cluster | VERIFIED_DONE | `3e236c3`: clusters inteiros contíguos num `write_lba` (buffer de rajada; respeita o gancho `fail_write_in`); `cp` 1 MiB no guest 2,13/2,42 s → 1,44/1,35 s; cópias idênticas byte a byte (contígua e de origem fragmentada); gauntlet FAT32 + `vfs.test` ALL PASS; `shell-net`, `fat-two`, `verify` PASS | Custo restante: writeback do setor FAT por syscall |

### G6 — Operações de memória do kernel

| ID | Subitem | Estado | Evidência | Próxima ação |
|---|---|---|---|---|
| G6.1 | Zeroing do PMM byte a byte | VERIFIED_DONE | `8bcd092` + `60dc7b8`; `memzero` → `rep stosb`; `pmm.pzero_smoke: PASS`; kernel build rc=0 | A/B de throughput de zeroing (não medido; ganho estático) |
| G6.2 | `copy_*_user`/netbuf/FAT/canais byte a byte | VERIFIED_DONE | `6680b91` (`copy_*_user`), `34041ae` (rings), `0c32dae` (FAT `vfs_read`/`file_read`, loader ELF), `284ac40` (rede); smoke 56 PASS + `vfs.test: ALL PASS`; `verify.sh` 2/2; `test-httpd`, `test-shell-net` PASS | A/B de throughput não medido (ganho = mecanismo `rep movsb`) |
| G6.3 | Inicialização redundante (backbuffer) | NOT_APPLICABLE | `[MEDIDO]` build MEAS-TEMP (TSC 3,693 GHz): zeroing custa 0,6 µs/página (root em disco) a 12 µs (first-touch no boot live); o backbuffer de 1024 páginas = 0,6–12 ms uma vez por boot | Não remover: o ganho não paga o risco de lixo na tela |

### G7 — Compositor

| ID | Subitem | Estado | Evidência | Próxima ação |
|---|---|---|---|---|
| G7.1 | Fundo sob janelas opacas em dano normal | NOT_APPLICABLE | `[MEDIDO]` `scripts/bench-desktop.sh` (PROF=1): fundo pintado sob janelas opacas = 47–650 kpx/s (cota superior) × 9,7 µs/kpx ≤ 6,3 ms/s (≤0,6% de CPU) | Nenhuma |
| G7.2 | Janelas inferiores cobertas ainda pintadas | NOT_APPLICABLE | `[MEDIDO]` `scripts/bench-desktop.sh` (PROF=1): com terminal maximizado / saída de texto o compose inteiro custa 2,5–4,5 ms/s | Revisitar só com muitas janelas sobrepostas medidas |
| G7.3 | >8 danos → full-screen | NOT_APPLICABLE | `[MEDIDO]` `scripts/bench-desktop.sh` (PROF=1): `full=0` (nenhuma recomposição de tela inteira por estouro dos 8 retângulos) em todas as fases de 6 execuções | Nenhuma |
| G7.4 | Sombras/chamfrado/texto por célula | NOT_APPLICABLE | `[MEDIDO]` `scripts/bench-desktop.sh` (PROF=1): fase "output" (seq no terminal maximizado) = 3,1–4,5 ms/s de compose para 146–217 kpx/s | Nenhuma |
| G7.5 | `desk_blit` palavra a palavra 1:1 sem gamma | VERIFIED_DONE | `4d07e2a` corrige e substitui `9e24797`: o fast path de `9e24797` TROCAVA vermelho e azul (a fonte é R,G,B,A na memória; ler como u32 dá B<<16) — a "equivalência estática" registrada antes estava errada; quase não rodava porque o night light liga a gama em toda hora. Agora: 1 load de 32 bits por pixel com canais na ordem certa e a LUT por ponteiro local. Oráculo novo `userspace/tests/blitt.cst` (16 casos, pixel a pixel): código antigo FAIL nos 4 casos 1:1 sem gama (407/407 pixels errados), novo ALL PASS. Compose: 10,9–12,9 → 9,7–9,8 µs/kpx (−15 a −25%) | Nenhuma |
| G7.6 | `_vis_cut` para em 64 peças | NOT_APPLICABLE | Com ≤2 janelas o recorte gera ≤9 peças; o limite de 64 exige ~15 janelas opacas sobre o fundo e, quando ocorre, só compõe um retângulo a mais (correto) | Nenhuma |

### G8 — RTC

| ID | Subitem | Estado | Evidência | Próxima ação |
|---|---|---|---|---|
| G8.1 | RTC por frame | VERIFIED_DONE | `eb2001a`; 18 vs 223/20 s | Nenhuma |

### G9 — Profiling

| ID | Subitem | Estado | Evidência | Próxima ação |
|---|---|---|---|---|
| G9.1 | `time_ns` com `PROF=0` | VERIFIED_DONE | `f6d5bdd`; 60 vs 0 linhas/15 s | Nenhuma |

### G10 — Clocksource

| ID | Subitem | Estado | Evidência | Próxima ação |
|---|---|---|---|---|
| G10.1 | HPET 3 MMIO/chamada; TSC não usado | VERIFIED_DONE | `74ea943` (milestone a): 1 leitura MMIO de 32 bits + extensão 64 bits por CAS. `current_time_ns`: ocioso 5,3→3,2 µs; wterm AHCI 31→12,9 µs (20%→7,7% do tempo); fs-read 45→12,2 µs (18,5%→5,3%). `hpet.ext_smoke` PASS smp1/2/4 (9 casos de fronteira); boot de 103 s em smp2 cruzando 2 voltas reais: razão TSC/relógio 3,692–3,694 GHz em 51 intervalos, 0 recuos; `verify.sh` smp1+smp2 2/2; suíte 30/31 (a falha, `record`, passou 3/3 isolado) | Milestone b (TSC) BLOCKED: KVM `-cpu host` não expõe TSC invariante; em hardware real o ganho estimado é ~0,5% e calibração/sincronia só se validam em hardware real |
| G10.2 | `busy_wait_ns` no boot | NOT_APPLICABLE | `[CÓDIGO]`; `hpet.cst:144-153` | Nenhuma |
| G10.3 | Conversão com divisão | NOT_APPLICABLE | `[MEDIDO]` rodada 2: a conversão (2 divisões, ~dezenas de ciclos) some diante de 11–45 mil ciclos por chamada, dominados pela leitura MMIO | Nenhuma |

### G11 — TLB/PCID/global

| ID | Subitem | Estado | Evidência | Próxima ação |
|---|---|---|---|---|
| G11.1 | PCID/ASID ausente | NOT_APPLICABLE | `[MEDIDO]` rodada 2: 335–1300 trocas de CR3/s nos workloads; o reenchimento de TLB evitado por PCID é limitado a esse ritmo (estimativa <1%); sem contadores de PMU no guest para medir misses; risco muito alto | Revisitar só com PMU/hardware real |
| G11.2 | `PTE_GLOBAL` definido e não usado | NOT_APPLICABLE | `[MEDIDO]` rodada 2: mesmo limite de G11.1 (trocas de CR3/s); páginas globais poupariam só o reenchimento das entradas de kernel por troca | Revisitar com PMU |
| G11.3 | `map_range`/flush página a página | NOT_APPLICABLE | `[MEDIDO]` rodada 2: `kvmap` total = 1,4 ms (67 chamadas) em 21 s de workload; shootdowns 37–463 com 0,6–14 k páginas | Nenhuma |

### G12 — Heap do kernel

| ID | Subitem | Estado | Evidência | Próxima ação |
|---|---|---|---|---|
| G12.1 | `heap_lock` global | NOT_APPLICABLE | `[MEDIDO]` build MEAS-TEMP (TSC 3,693 GHz): `heap_lock` ocupado na chegada em 0/27.194 (smp1), 64/25.697 = 0,25% (smp2, boot), 0/246.434 e 0/282.713 (workload wterm) | Revisitar só com carga SMP alta medida |
| G12.2 | Grow de slab fora do lock | VERIFIED_DONE | Pré-existente; `heap.cst:331-393` | Nenhuma |
| G12.3 | Busca linear em large extents | NOT_APPLICABLE | `[CÓDIGO]`; `heap.cst:438-520` | Reavaliar se o conjunto crescer |

### G13 — Timing do scheduler

| ID | Subitem | Estado | Evidência | Próxima ação |
|---|---|---|---|---|
| G13.1 | Cap de 50 ms do poll parking | NOT_APPLICABLE | `[MEDIDO]` build MEAS-TEMP (TSC 3,693 GHz): em 43 s de desktop ocioso, 2555 de 7845 parks acordaram pelo cap de 50 ms (~59/s no sistema todo); custo de um wake ~µs ⇒ <0,1% de CPU | Manter o cap (rede de segurança de liveness) |
| G13.2 | Lista/mínimo de sleepers | VERIFIED_DONE | Pré-existente; `sched.cst:391-545` | Nenhuma |
| G13.3 | `tick_wake` só com deadline vencido | VERIFIED_DONE | Pré-existente; `sched.cst:515-545` | Nenhuma |

### G14 — Rede

| ID | Subitem | Estado | Evidência | Próxima ação |
|---|---|---|---|---|
| G14.1 | `netbuf` copy/fill/equal/sum16 | VERIFIED_DONE | `cad5451`; palavra a palavra + `sum16` 4×/iteração sem chamada; `nett` 127 checks ALL PASS (5 novos: referência byte a byte len 0..70 × off 0..7, guardas, shift sobreposto do `tcp_conn`); `tcpt`/`netdt`/`httpt`/`tlst`/`pingt` PASS | Microbenchmark de ciclos não feito |
| G14.2 | TX e1000/vnet com bounce copy | VERIFIED_DONE | `284ac40`: milestone 1 (memcpy no bounce) feito; `test-httpd` (TX guest→host 4096 B byte a byte) PASS | Milestone 2 (zero-copy) não feito: risco alto, exige contrato de vida do buffer — ver relatório final |
| G14.3 | RX netdev byte a byte | VERIFIED_DONE | `284ac40`: `rx_push`/`rx_pop` em ≤2 cópias com wrap; `netdev_smoke` PASS; `test-shell-net` (64 KiB HTTP+HTTPS byte a byte no FAT) PASS; `stream` 120 KiB/s PASS | Nenhuma |
| G14.4 | `Pbuf` 2048 / jumbo | NOT_APPLICABLE | `[CÓDIGO]`; `netbuf.cst:133-170` | Nenhuma na MTU 1500 |

### G15 — Toolkit damage (externo)

| ID | Subitem | Estado | Evidência | Próxima ação |
|---|---|---|---|---|
| G15.1 | Merge de retângulos que se tocam → bbox | BLOCKED | `[CÓDIGO]`; `caustic-media/window/damage.cst:15-120` | Autorização do repo externo; testes do toolkit |
| G15.2 | Frame inteiro com idade desconhecida | BLOCKED | `[CÓDIGO]`; `window/device.cst:604-630` | Autorização; medir `whole` |

### G16 — File manager

| ID | Subitem | Estado | Evidência | Próxima ação |
|---|---|---|---|---|
| G16.1 | `grid_build` destrói/recria tudo | VERIFIED_DONE | `133c74c`; tiles mantidos, `Tile.i` + `label.set_text` religados por posição (o modelo filtrado já dá a ordem; a identidade é o índice no modelo). `[MEDIDO]` pasta de 1000 arquivos, busca digitada: `grid_build` 2,1–23,7 ms → 0,10–0,30 ms; oráculo MEAS-TEMP (índice e texto de cada label contra o modelo) `bad=0` em 18 chamadas; screendumps conferidos | Nenhuma |
| G16.2 | Grid sem virtualização | VERIFIED_DONE | `756b620`; tiles só para as linhas visíveis (+1 acima, +2 abaixo), `_grid_measure` segue com `n`, religação fora do layout por timer, rolagem só religa quando a janela muda. `[MEDIDO]` 1000 arquivos: pool 30–40 tiles (era 1000); `arrange` médio 49,5 ms → 1,8 ms (máx 72,6 → 6,9 ms); `grid_build` 10–46 µs; rolagem por roda até `first=65`: 97 religações, oráculo `bad=0` em todas; screendumps após rolar (file0101–0120) e de volta ao topo (file0001–0020) corretos | 10k entradas não testado (só 1000); o custo restante por tecla é a releitura da pasta (G16.3) |
| G16.3 | `set_filter` relê a pasta por tecla | BLOCKED | `[CÓDIGO]`; `dirmodel.cst:280-406`. Mitigado no kernel: `5e56543` (readdir guarda o cluster de diretório; invalidado em `cluster_write`/`run_write`) — busca em pasta de 1000 arquivos 171–202 ms → 26–38 ms por tecla; selftest fat32/vfs PASS, fs-read (com teste novo lista→cria→lista, `875c392`), fat-two, shell-net, verify PASS | A releitura em si só some com autorização no `caustic-media` |
| G16.4 | Miniaturas/memória | NOT_APPLICABLE | `[MEDIDO]` build MEAS-TEMP, pasta de 60 PNGs 800×600 na grade, rolada até o fim e de volta: paint por tile ~20 µs (200 tiles = 2,5–4,3 ms, com miniaturas); decodificação fora do paint (`kinds.step`, uma por tique, 60 no total — rolar de volta não decodifica de novo); RSS do files 35,6 → 41,5 MB com 60 miniaturas (~0,1 MB cada), limitado a 512 por pasta e liberado ao trocar de pasta. Screendump com as miniaturas certas na grade virtualizada | Ver G29 (latência do `step`) |

### G17 — IPC

| ID | Subitem | Estado | Evidência | Próxima ação |
|---|---|---|---|---|
| G17.1 | Rings byte a byte | VERIFIED_DONE | `7d23a6c`; `ring_pop`/`ring_push` em até dois `memcpy_asm`; `channel_smoke: PASS`, `userspace.chan_smoke: PASS` | `ring_move` (grow, raro) ainda byte a byte; A/B de throughput não medido |
| G17.2 | Read/poll redundantes | NOT_APPLICABLE | `[MEDIDO]` rodada 2: ~280–430 `SYS_POLL`/s no sistema todo, 12–18% vencem por timeout; reads 100–600/s — sem padrão de poll+read redundante | Nenhuma |
| G17.3 | Batching de mensagens do WM | NOT_APPLICABLE | `[CÓDIGO]`; protocolo/ABI | Só com versão nova e clientes |

### G18 — Saída de processos no terminal

| ID | Subitem | Estado | Evidência | Próxima ação |
|---|---|---|---|---|
| G18.1 | Shell 4096 | VERIFIED_DONE | `e696c56`; `shell.cst:418-426` | Nenhuma |
| G18.2 | wterm 256 B + show/leitura | VERIFIED_DONE | `228d518`; mesmo patch/A/B de G3.3 (~2,3× mais rápido) | Nenhuma |
| G18.3 | Guards de drenagem | NOT_APPLICABLE | `[MEDIDO]` `test-wterm-output`: 589 KB drenados em 0,63 s; o guarda do `finish_job` (4096 × 4096 B = 16 MiB) nunca é o limite | Nenhuma |

### G19 — Interrupções

| ID | Subitem | Estado | Evidência | Próxima ação |
|---|---|---|---|---|
| G19.1 | Cadeia de IRQ compartilhada | NOT_APPLICABLE | `[MEDIDO]` build MEAS-TEMP (TSC 3,693 GHz): 1,29 (ocioso smp1), 2,0 (smp2) e 2,56 (disco AHCI ativo) handlers por dispatch ⇒ ~2,8 k chamadas extras/s sob disco; estimativa <1% de CPU | Só via MSI (G19.2) |
| G19.2 | Sem MSI/MSI-X | BLOCKED | `[MEDIDO]` via G19.1: o ganho máximo de MSI é tirar a cadeia compartilhada, <1% de CPU (~2,8 k chamadas extras/s sob disco). Mudança arquitetural (capabilities PCI, alocação de vetores, cada driver, fallback INTx) que o plano lista como “decisão do usuário” (§ abaixo, item 4) e cuja correção só se prova em hardware real | Escopo aprovado + hardware de teste |
| G19.3 | RMW do IOAPIC no boot | NOT_APPLICABLE | `[CÓDIGO]`; `ioapic.cst:82-130` | Nenhuma |

### G20 — Memória virtual/2 MiB

| ID | Subitem | Estado | Evidência | Próxima ação |
|---|---|---|---|---|
| G20.1 | Só páginas de 4 KiB em mapeamentos novos | BLOCKED | `[MEDIDO]` rodada 2: mapear custa pouco (`kvmap` 1,4 ms/21 s); o ganho de 2 MiB seria em misses de TLB, que não dá para medir no guest (sem PMU) — sem como provar benefício para uma mudança de alto risco | Hardware com PMU, ou perf no host com contadores do guest |
| G20.2 | Ordem 9 contígua/fragmentação | BLOCKED | Depende de G20.1 (mesma falta de medição de TLB) | Idem G20.1 |
| G20.3 | Huge pages do Limine preservadas | VERIFIED_DONE | Pré-existente; `vmm.cst:1160-1185` | Nenhuma |
| G20.4 | Backbuffer 4 MiB contíguo | VERIFIED_DONE | Resolvido com G25.2 (`777d40c`): acima de 4 MiB o backbuffer é lista de páginas (`kvmap`), sem pedir bloco contíguo | Nenhuma |

### G21 — VFS write-behind

| ID | Subitem | Estado | Evidência | Próxima ação |
|---|---|---|---|---|
| G21.1 | Buffer de write-behind único | NOT_APPLICABLE | `[MEDIDO]` rodada 2: `test-fs-read` fez 30.139 writes que viraram 49 flushes do write-behind (615:1); trocas de arquivo só entre comandos | Nenhuma |
| G21.2 | `fs_lock` global | NOT_APPLICABLE | `[MEDIDO]` build MEAS-TEMP (TSC 3,693 GHz): depois de G5.1 a posse total do `fs_lock` caiu para 1,3–2,2 s em 29 s de workload (era 11,5–12,3 s) | Lock por volume não se paga hoje (um volume) |
| G21.3 | Semântica de erro/ordem do write-behind | VERIFIED_DONE | Testes existentes cobrem a semântica e passam: `vfs.test` (O_APPEND, dois handles, escritas sequenciais pequenas, buraco = zeros) e gauntlet FAT32 com injeção de falha (`fail_write_in`), rodados em G5.1/G5.4 | Nenhuma |

### G22 — Lock do FS em leituras longas

| ID | Subitem | Estado | Evidência | Próxima ação |
|---|---|---|---|---|
| G22.1 | `read` segura `fs_lock` por toda a leitura | NOT_APPLICABLE | `[MEDIDO]` build MEAS-TEMP (TSC 3,693 GHz): leitura mais longa sob o lock 2,25 s → 32–77 ms com G5.1 | Fatiar a leitura só se surgir arquivo/medição maior |
| G22.2 | `write`/truncate seguram o lock | NOT_APPLICABLE | `[MEDIDO]` rodada 2: posse máxima do `fs_lock` sob `cp` de 1 MiB = 53 ms (com G5.1/G5.4) | Nenhuma |

### G23 — PMM zeroing/refill

| ID | Subitem | Estado | Evidência | Próxima ação |
|---|---|---|---|---|
| G23.1 | Zeroing byte a byte | VERIFIED_DONE | Mesmo patch de G6.1 (`memzero`/`rep stosb`); smoke PASS | A/B de throughput (não medido) |
| G23.2 | Pool 64 + refill de 1 | NOT_APPLICABLE | `[MEDIDO]` build MEAS-TEMP (TSC 3,693 GHz): pool hit/miss = 88/36.483 (boot smp1), 762/35.815 (smp2), 798/40.341 (workload) — a rajada de ~37 k páginas do boot não cabe em nenhum pool razoável; zeroing sob workload = 26 ms/29 s | Nenhuma |
| G23.3 | Frequência/custo do refill no idle | NOT_APPLICABLE | `[MEDIDO]` build MEAS-TEMP (TSC 3,693 GHz): 152–826 refills em 43 s (um por página zerada no idle) — custo desprezível | Nenhuma |

### G24 — Stacks de thread

| ID | Subitem | Estado | Evidência | Próxima ação |
|---|---|---|---|---|
| G24.1 | `KSTACK_SIZE=32768` | NOT_APPLICABLE | `[MEDIDO]` build MEAS-TEMP (TSC 3,693 GHz): pico de pilha viva **20.104 B** de 32.768 (61%); 16 KiB transbordaria; 24 KiB deixaria 18% de margem (< 25% exigidos pelo plano) para ganhar 8 KiB/thread | Manter 32 KiB |
| G24.2 | Threads de renderização transitórias | NOT_APPLICABLE | `[MEDIDO]` rodada 2: threads criadas = spawns + 1–2 (ocioso 6, wterm 10, fs-read 23 para 21 spawns) — não há thread de render transitória | Nenhuma |
| G24.3 | `kvmap`/guarda por spawn | NOT_APPLICABLE | `[MEDIDO]` rodada 2: `kvmap` ~21 µs por chamada (kstack incluída) sob carga; spawn total pós-G5.1 = 0,10–0,26 s para 8–9 spawns | Nenhuma |

### G25 — Limites de resolução/capacidade

| ID | Subitem | Estado | Evidência | Próxima ação |
|---|---|---|---|---|
| G25.1 | `wp_row[2048]` OOB >2048 px | VERIFIED_DONE | `fe43152`; `wp_row[8192]` + `wp_row_get` (mmap >8192, fallback direto); compositor build rc=0; boot 1280×720 sem faults | Testar 2560/4K quando houver ISO com essa resolução |
| G25.2 | Backbuffer 4 MiB/altura truncada | VERIFIED_DONE | `777d40c` (backbuffer por páginas via `kvmap` + `mmap_pages` quando passa de 4 MiB, fallback truncado se faltar memória) + `adea082` (`mkiso.sh --resolution`). Antes, em 1920×1080 o WM recebia h=546; depois h=1080, metade inferior desenhada no screendump; smoke (inclui `userspace.fb_smoke`) PASS em 1080p e 720p; regressão 720p com verify + clip-focus | 1440p/4K não testados |
| G25.3 | Danos fixos 8/16/32 | NOT_APPLICABLE | Idem G7.3 (`full=0`); o toolkit (16) é G15.1, externo | Nenhuma |
| G25.4 | `IMG_CAP=4 MiB` | NOT_APPLICABLE | `[CÓDIGO]`+`[MEDIDO]`: `IMG_CAP` só limita o `read_file` do wterm, que recusa acima do limite com erro explícito `RF_BADSZ` (`wterm_child.cst:53`), sem corrupção; o maior programa entregue é `caustic.cse` com 2,81 MB | Nenhuma |
| G25.5 | `MAX_WIN=64`, `Ptr[4]`, `vis`, `dmg` | NOT_APPLICABLE | `[CÓDIGO]` auditado: índices de janela validados antes de uso, `stage_n`/`ptr_n` checados contra a capacidade, `vis`/`dmg` com teto que degrada para redesenho maior em vez de escrever fora do array | Nenhuma |
| G25.6 | `Pbuf` 2048/jumbo | NOT_APPLICABLE | `[CÓDIGO]`; `netbuf.cst:133-170` | Nenhuma na MTU 1500 |

### G26 — Boot logging

| ID | Subitem | Estado | Evidência | Próxima ação |
|---|---|---|---|---|
| G26.1 | `serial.print` byte a byte/lock por byte | NOT_APPLICABLE | `[MEDIDO]` build MEAS-TEMP (TSC 3,693 GHz): serial = 23,5 ms em 43 s de boot (0,05%); 202 ms em 29 s sob carga do host (0,7%) | Nenhuma |
| G26.2 | Metodologia para decidir gargalo | VERIFIED_DONE | Metodologia executada: contadores de bytes/ciclos no `flush_locked`, TSC calibrado; conclusão em G26.1 | Nenhuma |
| G26.3 | Buffer/parking/flush de panic | VERIFIED_DONE | Pré-existente; `serial.cst:64-240`, `:330-345` | Nenhuma |

## Itens que precisam de decisão do usuário antes de codar

1. **G3.4, G15.1, G15.2, G16.3** — exigem alterar `../Caustic` ou
   `caustic-media`. Sem autorização, ficam BLOCKED.
2. **G24.1** — reduzir stack de 32 KiB é uma decisão de segurança/memória;
   precisa de watermark e aprovação.
3. **G1.1** — reduzir a frequência da animação de matiz muda o produto; decidir
   antes.
4. **G19.2 (MSI)** e **G20.1 (2 MiB)** — mudanças arquiteturais grandes; só
   iniciar com um escopo aprovado e hardware/QEMU de teste.
5. **G17.3** — batching de protocolo do WM exigiria versão nova e atualização de
   todos os clientes; não fazer por performance sem medição.

## Regras de atualização deste arquivo

- Toda mudança de estado deve citar commit, teste e evidência.
- Não marcar `VERIFIED_DONE` sem código no branch e teste/oráculo.
- Não marcar `NOT_APPLICABLE` sem medição ou argumento de código registrado.
- Não usar este arquivo para listar push/commits pendentes; o usuário não quer
  lembretes de push.
- `IN_PROGRESS` só quando houver trabalho efetivamente começado; o estado atual
  é todo `TODO`/`VERIFIED_DONE`/`BLOCKED`/`NOT_APPLICABLE`.

## Limitações deste inventário

- O levantamento original completo não existe; ver §0.1 do plano.
- Vários itens são `[HIPÓTESE]` e podem virar `NOT_APPLICABLE` após medição.
- Não há benchmark de boot, integridade de arquivo, framebuffer ou contenção de
  lock pronto; esses harnesses são pré-requisitos das fases 1–3.
- A contagem de 81 subitens é derivada do código atual; não é a contagem da
  auditoria original.

## Rodada G25.1 — scratch row do wallpaper (2026-11-22 04:36)

- **Commit:** `fe43152` — `wm: the wallpaper scratch row is as wide as the screen`.
- **Mudança:** `wp_row` passou de 2048 para 8192 entradas (32 KiB), cobrindo
  telas até 8192 px; acima disso `wp_row_get` faz `sys.mmap(scr_w * 4)` e
  `wp_blit` escreve direto no framebuffer se o mmap falhar, sem cache de linha.
- **Correção:** a escrita em `s.wp_row[xx]` não pode mais passar do array nas
  larguras suportadas; para >8192 o índice é limitado pelo buffer alocado.
- **Build:** `caustic-mk build compositor -j 1` rc=0.
- **Boot:** ISO `build/g25-1-043609.iso`, `timeout -s TERM 30s bash
  scripts/qemu.sh --no-build --iso ... --headless --smp 1`; log
  `build/night-logs/g25-1-boot.log`: `boot: /init.cse launched pid=1`,
  `comp: wallpaper generated`, `wm: ready`, `background shown`; nenhum
  `EXCEPTION|panic:|#GP|#PF|FATAL|kernel halted`.
- **Limite da verificação:** o QEMU sobe em 1280×720, então o caminho >2048 não
  foi exercitado em runtime; a prova é o limite estático de 8192 e o fallback
  dinâmico. Testar 2560×1440/4K exige uma ISO com `limine.conf` ajustado (o
  `mkiso.sh` fixa 1280×720 hoje).
- **Custo:** +24 KiB de BSS no compositor (8192×4 − 2048×4); nenhuma alocação
  no caminho de 1280×720.

## Rodada G6.1/G23.1 — zeroing do PMM (2026-11-22 04:45)

- **Commits:** `8bcd092` (`pmm: zero pages with the string engine`) e
  `60dc7b8` (`asm: encode the string primitives for caustic-as`; o
  `caustic-as` não conhece o mnemônico `stosb`, então os primitivos usam
  `.byte`).
- **Mudança:** `memzero_asm` (`rep stosb`) em `kernel/random_asm.s`;
  `pmm.memzero` chama o primitivo; `pzero_refill_one` e o zeroing de
  `alloc_pages` deixaram de percorrer byte a byte.
- **Build:** `caustic-mk build kernel -j 1` rc=0.
- **Smoke:** ISO `--cmdline smoke`, boot `smp 1`; log
  `build/night-logs/g6-1-smoke-boot.log`: `pmm.pzero_smoke: start` e
  `pmm.pzero_smoke: PASS`; nenhum `EXCEPTION|panic:|#GP|#PF|FATAL`.
- **Boot normal:** ISO `build/g6-1-044349.iso`, 30 s headless: `boot:
  /init.cse launched pid=1`, `wm: ready`, `comp: wallpaper generated`,
  nenhum fault.
- **Limite:** não houve A/B de tempo de zeroing; a evidência de ganho é o
  mecanismo (`rep stosb` em vez de loop de byte) e o smoke de correção. Uma
  medição de ciclos pode ser feita com TSC quando G10.1 existir.

## Rodada G17.1 — cópia em bloco dos rings de canal (2026-11-22 04:49)

- **Commit:** `7d23a6c` — `ipc: copy channel rings a block at a time`.
- **Mudança:** `ring_pop`/`ring_push` copiam em no máximo dois segmentos
  lineares (`_ring_copy` → `memcpy_asm`/`rep movsb`), em vez de um byte por
  iteração. `ring_move` (usado só no crescimento do ring) continua byte a byte.
- **Build:** `caustic-mk build kernel -j 1` rc=0.
- **Smoke:** ISO `build/g17-1-smoke-044853.iso` com `--cmdline smoke`, boot
  `smp 1`; log `build/night-logs/g17-1-smoke-boot.log`: `channel_smoke: PASS`,
  `userspace.chan_smoke: PASS`, `chan_fdpass_smoke: PASS`; nenhum
  `EXCEPTION|panic:|#GP|#PF|FATAL`.
- **Limite:** o smoke prova ordem/bytes, não throughput. Não houve A/B de
  MB/s de canal; o ganho é o mecanismo (duas cópias de bloco contra N cópias
  de byte). `ring_move` fica para uma rodada posterior se o grow for quente.

## Rodada G3.3/G18.2 — saída do wterm (2026-11-22 04:52)

- **Commit:** `71def97` — `wterm: one read per output block, not per 256 bytes`.
- **Mudança:** `wterm_child.pump_job` passou de buffer/leitura de 256 bytes
  para 4096; continua um `show` por bloco e a mesma lógica de background,
  linha parcial e `want_size`.
- **Build:** `caustic-mk build wterm -j 1` rc=0.
- **Bloqueio de teste:** `KEEP=1 bash scripts/test-clip-focus.sh` foi recusado
  pelo classificador por causa da limpeza de diretórios temporários. Não rodei
  o wterm com 1 MB de saída; o item fica IN_PROGRESS até esse teste.
- **Próximo passo:** rodar o teste sancionado em um modo que não apague estado
  (ou liberar a permissão), digitar `seq 1 200000` no wterm e verificar que a
  tela chega ao fim sem travar; comparar a saída com o shell.

## Rodada G7.5 — desk_blit 1:1 (2026-11-22 04:53)

- Commit `3abd71f`: quando `desk_w==scr_w`, `desk_h==scr_h` e `gam_on==0`, o
  `desk_blit` copia cada pixel `u32` (`& 0x00FFFFFF`, igual ao `r/g/b` antigo)
  em vez de três loads de byte + shifts. Escala e night light ficam no caminho
  genérico.
- Build do compositor rc=0. Boot `build/g7-5-045306.iso` por 30 s: `boot:
  /init.cse launched pid=1`, `comp: wallpaper generated`, `background shown`,
  `wm: ready`; nenhum fault.
- Limite: o boot noturno tem night light ligado, então o fast path pode não ter
  sido exercitado; a equivalência é estática (`sp & 0xFFFFFF` é exatamente
  `(r<<16)|(g<<8)|b`). Falta A/B de tempo e um boot com `gam_on=0`.

## Reaplicação no `agent/night-os` (2026-11-22 19:54)

Às 19:27 outra sessão, com aprovação do usuário, voltou `agent/night-os` para
`af1d7e0` e guardou estes commits em `agent/night-os-extra` (tip `f108e58`).
Perguntado de novo às 19:5x, o usuário escolheu **trazer de volta**. Foram
cherry-picked (sem rebase/force) por cima de `b10d7ff`, sem conflitos; os
commits de docs da outra sessão (`f064b50`, `91acecc`) ficaram de fora porque
`cb9069f`/`b10d7ff` já os substituem. Mapa de hashes (antigo → novo):

| antigo | novo | assunto |
|---|---|---|
| `c71e477` | `b21f0f5` | plano + status |
| `fe43152` | `632408b` | G25.1 wallpaper row |
| `8bcd092` | `e8519e3` | G6.1 memzero |
| `60dc7b8` | `fae6c9d` | asm `.byte` |
| `7d23a6c` | `34041ae` | G17.1 rings |
| `71def97` | `228d518` | G3.3 wterm 4096 |
| `3abd71f` | `9e24797` | G7.5 desk_blit |
| `f108e58` | `6680b91` | G6.2 `copy_*_user` |

Os hashes antigos citados nas rodadas abaixo continuam válidos em
`agent/night-os-extra`.

Verificação do tree reaplicado (o cgroup da sessão está sem limite desde o
reboot do host, então todo job pesado rodou em `systemd-run --user --scope -p
MemoryMax=2684354560 -p MemoryHigh=2147483648 -p CPUQuota=100%`):

- `caustic-mk build kernel -j 1` rc=0; o mapa `build/kernel.elf.map` contém
  `memzero_asm`, `memcpy_asm`, `_ring_copy`, `_copy_block`.
- `caustic-mk build all -j 1` rc=0, `all: 122 built`.
- ISO `--cmdline smoke`, 70 s `smp 1`: 56 PASS, nenhum `FAIL|EXCEPTION|panic|#GP|#PF`
  (`build/night-logs/reapply-smoke-boot.log`).
- `JOBS=1 bash scripts/verify.sh --live-only --smp 1 --timeout 40 --keep-logs`
  rc=0, **2/2** (live + shell-interaction) com todas as mudanças de kernel.

## Rodada G3.3/G18.2 — teste e A/B do wterm (2026-11-22 20:00–20:20)

- Teste novo `scripts/test-wterm-output.sh` (não altera os sancionados): abre
  um wterm real (Super+Enter, teclado/ponteiro via QMP), digita
  `seq 1 $N && clear && echo hunter2`, mede quando a linha 0 deixa de ser o
  banner e fica estável 2 s (screendump), arrasta sobre `hunter2`, copia e
  confere com `tests/cliprobe` que o foco recebe exatamente `7 bytes: hunter2`.
  Guest `-smp 1` (cota de 1 CPU). Nunca apaga nada.
- A/B com `N=100000` (~589 KB pelo `pump_job`), KVM, carga do host 4–8:
  - **4096 (commitado):** 0,63 / 0,86 / 0,85 / 0,62 / 0,62 s — mediana **0,63 s**;
  - **256 (antigo, edição temporária revertida, `git diff` limpo):**
    1,47 / 1,47 / 1,47 s — mediana **1,47 s**;
  - ~**2,3×** mais rápido; correção (oráculo do clipboard) PASS nas 8 execuções
    + 1 com `N=30000`.
- Logs: `build/night-logs/wterm-output-{4096,256}-*.log`.
- Limite: a resolução do tempo é a cadência de screendump (~0,1–0,25 s).

## Rodada G6.2/G14.2/G14.3 — cópias restantes do kernel (2026-11-22 20:30–20:50)

- Verificado no binário (desmontagem de `build/kernel.elf`) que os shims
  `fn x(...) { asm("call memcpy_asm\n"); }` levam `rdi/rsi/rdx` intactos até o
  `call`: o prólogo só copia os argumentos para registradores callee-saved e
  pilha. Regra adotada: shim sem nenhuma lógica, guardas de tamanho no chamador.
- `0c32dae`: `vfs_read`, `file_read` (FAT) e `copy_segment_into_aspace` (loader).
- `284ac40`: TX do e1000 e do vnet; `rx_push`/`rx_pop` do `netdev` em no máximo
  duas cópias por quadro (o ring dá a volta).
- Testes (todos em scope 2,5 GiB/100% CPU):
  - smoke `--cmdline smoke`: 56 PASS, `vfs.test: ALL PASS`, `netdev_smoke: PASS`,
    `userspace.elf_smoke: PASS`;
  - `scripts/test-httpd.sh` PASS (guest serve 4096 B lidos do FAT; o `curl` do
    host confere byte a byte; 404 e path traversal);
  - `scripts/test-shell-net.sh` PASS (wget digitado: 64 KiB por HTTP e HTTPS
    gravados no FAT e comparados byte a byte, mais 8 casos de erro/recuperação);
  - `verify.sh --live-only --smp 1` 2/2.

## Rodada G14.1 — netbuf (2026-11-22 20:50–21:20)

- `cad5451`: `copy`/`fill`/`equal` de 8 em 8 bytes; `sum16` com quatro palavras
  big-endian por iteração e loads inline (a chamada a `get_be16` por palavra era
  o custo). `copy` continua para frente: o `tcp_conn` desloca `rcv_buf`/`snd_buf`
  para baixo sobre si mesmos (`dst < src` com overlap), e a cópia por palavra
  para frente é correta nesse caso, como o loop de byte era; `dst > src` nunca
  foi suportado e nenhum chamador o usa (verificado nos 20 call sites).
- `nett` ganhou `test_netbuf_bulk`: compara com a implementação byte a byte de
  referência para todo `len` 0..70 × offset 0..7 (sum16, copy com bytes-guarda,
  equal detectando diferença no primeiro/último byte, fill com guarda) e o
  deslocamento sobreposto 1..19. Resultado no guest: `nett: 127 checks`, ALL PASS.
- `scripts/test-userspace.sh` (todos os testes unitários + integração, 301 s):
  **28 PASS, 3 FAIL**. PASS: `u64t kabi nett tcpt cryptot x509t appt pingt netdt
  httpt tlst kmapt tzt globt regext pagert cmdt imgt linkt httpd cseforms shellnet
  runallwait ahcitwo audio stream(120 KiB/s) soundd record`.
  FAIL: `clipfocus`, `ttyhold`, `powerbtn` — análise abaixo.

### As três falhas de desktop (pré-existentes, ambientais)

- Assinatura comum: `wm: closed: did not open in time` matando o pid 5 (o
  launcher que o WM abre no boot) e às vezes o terminal (pid 7) — o prazo de
  HELLO de 5 s (`state.cst:114`) estourando. Os testes rodam guest `-smp 2`, dois
  ao mesmo tempo, numa cota de 1 CPU, com host em carga 4–7 (outras sessões).
- Reexecutados em série e como entregues (`-smp 2`, scripts sem alteração,
  `git diff` limpo): `test-clip-focus.sh` **PASS** (carga 6,5) e
  `test-tty-hold.sh` **PASS** (carga 4,8). Nas execuções que passaram o pid 5
  **também** foi morto: o launcher perde o prazo em todo boot sob esta carga.
- `test-power-button.sh` falha 3/3 na fase "launcher": o teste digita `pow⏎⏎` no
  launcher de boot, que já foi morto, então nada aciona o poweroff. As fases
  desktop/shell/nobody do mesmo teste desligam corretamente
  (`comp: shutdown -> poweroff`, `acpi: poweroff (S5)`).
- O relatório da sessão de limpeza (`b10d7ff`) registrou o launcher perdendo o
  prazo no baseline sem nenhuma mudança deste backlog. Conclusão: não é regressão;
  é o tempo de abertura do launcher (>5 s com 1 CPU) — anotado como achado de
  performance novo (G27 no relatório final), fora dos 26 grupos originais.

## Rodada de medição do kernel (2026-11-22 21:25–22:00)

Build temporário com contadores (`MEAS-TEMP`, módulo `kernel/lib/meas.cst`;
patch guardado em `build/night-logs/meas-instrumentation.patch`; removido —
`grep -r MEAS-TEMP kernel` vazio, `git diff` limpo). TSC calibrado contra o
HPET: 3,693 GHz (5 pares de relatórios, ±0,001). Contadores não atômicos:
em smp2 podem subcontar um pouco.

| Medida | ocioso smp1 (43 s) | ocioso smp2 | workload wterm em AHCI (29 s) |
|---|---|---|---|
| pool pré-zerado hit/miss | 88/36.483 | 762/35.815 | 798/40.341 |
| zeroing inline | 37,7 k pág, 455 ms | 37,0 k pág, 885 ms | 41,6 k pág, 26 ms |
| heap_lock ocupado/aquisições | 0/27.194 | 64/25.697 | 0/246.434 |
| fs_lock ops, posse total, posse máx | 1613, 137 ms, 31 ms | 1613, 154 ms, 103 ms | 3038, **12,3 s, 2,25 s** |
| IRQ handlers/dispatch | 1,29 | 2,0 | 2,56 |
| poll park chave/cap/deadline | 4679/2555/605 | 4691/2557/668 | 4261/1453/284 |
| serial bytes, tempo | 14,7 KB, 23,5 ms | 15,4 KB, 37 ms | 11,5 KB, 202 ms |
| pilha: pico morto/vivo | 3080/17.576 B | — | 6264/20.104 B |
| spawn n, total, máx | 5, 140 ms, 74 ms | 5, 109 ms, 56 ms | 9, **3,9 s, 2,37 s** |
| create_user_thread_ex | — | — | 11, 0,36 ms |

O workload em disco AHCI apontou o gargalo real: cada cluster de 512 B era um
comando AHCI. Isso virou o G5.1 (abaixo) e reclassificou G2.1, G21.2, G22.1.

## Rodada G5.1 — rajadas de clusters contíguos (2026-11-22 21:40–22:30)

- `b550fdd`: cada volume ganha um buffer DMA de 64 KiB (ordem 4, abaixo de
  4 GiB, contíguo — um PRDT do AHCI), alocado no primeiro uso e contado em
  `dma_cache_bytes`. `vfs_read` percorre a cadeia como antes mas junta clusters
  com `fat_read(c) == c+1` (e dentro do volume) até 64 KiB e lê a rajada com um
  `read_lba`; sem buffer ou com cluster > 64 KiB cai no caminho antigo.
- A/B no workload `test-wterm-output` (root AHCI, clusters de 512 B), 2 amostras
  cada, mesmo build de medição:

  | | baseline | G5.1 |
  |---|---|---|
  | posse total `fs_lock` | 12,3 s / 11,5 s | **1,26 s / 2,2 s** |
  | leitura mais longa | 2,25 s / 1,25 s | **77 ms / 32 ms** |
  | spawn total | 3,9 s / 2,95 s | **0,10 s / 0,26 s** |
  | spawn máx | 2,37 s / 1,37 s | **30 ms / 128 ms** |
  | janelas mortas (HELLO 5 s) | 1 / 1 | **0 / 0** |

- Correção:
  - `scripts/test-fs-read.sh` (novo): 13 arquivos de 1 B a 1 MiB+7 nas bordas de
    cluster e de rajada, 2 arquivos fragmentados (3 fragmentos cada, conferido
    na imagem), leitura de offset não alinhado (`tail -c +1001`); md5 no guest
    × host. PASS em 10 de 11 execuções; a falha não foi leitura (o md5 do guest
    era o do disco) — ver G28.
  - self-test FAT32 (`--profile verify --cmdline 'smoke selftest'`):
    `fat32.test: ALL PHASE-6 TESTS PASS`;
  - `test-httpd`, `test-shell-net`, `test-fat-two`, `test-ahci-two` PASS;
  - `verify.sh --live-only --smp 1` 2/2;
  - `test-power-button` **PASS** (falhava 3/3), `test-clip-focus` PASS,
    `test-tty-hold` PASS — com 0 janelas mortas, carga do host 6–8.

## Achados novos fora dos 26 grupos

- **G27 — launcher perdia o prazo de HELLO (5 s).** Causa medida: o spawn
  bloqueava no `fs_lock` atrás de leituras de segundos em disco AHCI. Resolvido
  por G5.1 (0 janelas mortas em todas as execuções seguintes). VERIFIED_DONE
  via `b550fdd`.
- **G28 — linha digitada perdida durante troca rápida de jobs.** Em 1 de 9
  execuções do `test-fs-read` original (comandos digitados via QMP enquanto o
  job anterior começava/terminava), um comando nunca virou processo (11 em vez
  de 12) e outro não chegou ao arquivo. Não é FS (leitura e disco coerentes).
  Suspeita: type-ahead do shell ou fila PS/2. Não reproduziu em 8 execuções
  seguintes. TODO de correção (fora do escopo de performance): reproduzir com
  digitação sobreposta deliberada e capturar a tela.

## Rodada G5.4 — escrita em rajada (2026-11-22 22:30–22:55)

- `fatvol.run_write` + laço de `file_write_chain`: clusters inteiros que já são,
  ou ao serem ligados ficam, consecutivos no disco vão num `write_lba` a partir
  do buffer de rajada. Liga o próximo cluster só enquanto ainda há cluster
  inteiro a escrever (todo cluster ligado é escrito); fragmentos parciais seguem
  no read-modify-write antigo; os loops de byte do staging viraram `_bcopy`.
  Com o gancho de teste `fail_write_in` armado, `run_write` escreve cluster a
  cluster pelo `cluster_write`, mantendo a semântica da injeção de falha.
- A/B (`test-fs-read`, `cp` de 1 MiB no guest, do Enter ao marcador no disco,
  inclui ~0,5 s de digitação via QMP): HEAD 2,13 / 2,42 s → G5.4 **1,44 / 1,35 s**.
- Correção: `/c12.bin` (1 MiB) e `/ca.txt` (origem com 3 fragmentos) idênticos
  byte a byte; self-test `--profile verify --cmdline 'smoke selftest'`:
  `fat32.test: ALL PHASE-6 TESTS PASS` e `vfs.test: ALL PASS`;
  `test-shell-net` (64 KiB HTTP/HTTPS gravados no FAT) PASS; `test-fat-two` PASS;
  `verify.sh --live-only --smp 1` 2/2.

## Rodada de medição 2 do kernel (2026-11-22 23:00–23:20)

Mesmo método da rodada 1 (patch em `build/night-logs/meas2-instrumentation.patch`,
removido depois; `rg MEAS-TEMP kernel` vazio). Novos contadores: `schedule`,
`pick_next` (ciclos), `current_time_ns` (chamadas, ciclos), cargas de CR3,
shootdowns, `kvmap` (chamadas, bytes, ciclos), flushes do write-behind, writes,
`SYS_POLL` (total, retorno 0), `SYS_READ`.

| Medida | ocioso smp1 (43 s) | wterm AHCI (21 s) | fs-read (18 s) |
|---|---|---|---|
| `current_time_ns` chamadas / ciclos | 111.408 / 2,18 G (5,3 µs) | 138.737 / **16,0 G (31 µs; ~20%)** | 75.291 / **12,4 G (45 µs; 18,5%)** |
| `pick_next` n / ciclos | 16.123 / 0,53 G (*) | 29.993 / 50 M | 19.499 / 32 M |
| trocas de CR3 | 14.413 | 12.814 | 6.017 |
| shootdowns / páginas | 221 / 11.160 | 463 / 14.012 | 37 / 611 |
| `kvmap` n / bytes / ciclos | 60 / 42 MB / 566 M (**) | 67 / 9,7 MB / 5,2 M | 79 / 5,6 MB / 2,3 M |
| writes / flushes do write-behind | 2 / 2 | 7 / 5 | 30.139 / 49 |
| poll / poll que venceu / reads | 12.000 / 1432 / 2092 | 9228 / 1633 / 3057 | 12.386 / 81 / 11.130 |

(*) no boot ocioso `pick_next` inclui leituras do relógio (antes do G10.1a).
(**) inclui zerar 42 MB de páginas novas no boot (first-touch).

## Rodada G10.1a — uma leitura de HPET por leitura do relógio (2026-11-22 23:20–23:55)

- `74ea943`: `read_counter` lê só a metade baixa (1 MMIO em vez de 3) e estende
  para 64 bits contra `ext_last`, publicado por CAS (`hpet_cas_into`,
  `lock cmpxchg` codificado à mão e conferido com o GNU as). Volta da metade
  baixa = queda de ≥ 2^31; queda menor = outra CPU publicou leitura posterior →
  devolve a dela (monotônico). Invariante: uma leitura a cada < 2^31 ticks
  (21 s a 100 MHz) — o tick do scheduler lê a cada quantum em toda CPU, ociosa
  ou não (mesmo apoio da extensão de 24 bits do PM timer, 4,7 s). Lógica pura
  em `ext_candidate`, testada por `hpet.ext_smoke` (no `--cmdline smoke`).
- A/B (mesmo build de medição): ocioso 5,3 → 3,2 µs/chamada; wterm AHCI
  31 → 12,9 µs (20% → 7,7% do tempo); fs-read 45 → 12,2 µs (18,5% → 5,3%).
- Correção: `hpet.ext_smoke: PASS` em smp1/2/4 com o smoke completo (57 PASS);
  boot de 103,5 s em smp2 (duas CPUs disputando o CAS) cruzando 2 voltas
  reais da metade baixa: 51 intervalos de relógio × TSC entre 3,692 e
  3,694 GHz, 0 recuos; `verify.sh --live-only` smp1 e smp2 2/2.
- Suíte `test-userspace.sh` no kernel limpo: **30/31** — `clipfocus`,
  `powerbtn`, `ttyhold` passam agora (falhavam antes do G5.1). A falha,
  `record` (um quadro faltando no byte 2272 do WAV — não é fronteira de
  cluster), passou **3/3** isolado (48.000 quadros iguais à fonte, byte a byte):
  período perdido pela fonte de áudio marcada pelo relógio de parede do host,
  com dois QEMUs em paralelo numa cota de 1 CPU.
- G10.1b (TSC) BLOCKED: o KVM com `-cpu host` não expõe TSC invariante, então
  o caminho não ativaria nos testes; em hardware real o ganho estimado é ~0,5%
  e calibração, deriva e sincronia entre sockets só se validam lá.

## Rodada do desktop/compositor (2026-11-23 00:00–01:10)

Ferramenta: `scripts/bench-desktop.sh` (`492db0b`) — disco AHCI, `smp 1`, fases
de 12 s pelo teclado via QMP: launcher de boot aberto, desktop vazio, terminal
no tamanho padrão (80%×85%), terminal maximizado, `seq` no terminal. Lê o
perfil do compositor (`PROF=1`, build temporário) e um relatório temporário do
backdrop (`bd:`). Instrumentação removida (`rg MEAS-TEMP` vazio).

Baseline (médias por segundo):

| fase | kpx | compose | present | backdrop |
|---|---|---|---|---|
| launcher | 9345 | 100 ms | 181 ms | 14,3 quadros / 391 ms |
| vazio | 12.084 | 131 ms | **250 ms** | 12,5 / **347 ms** |
| terminal 80%×85% | 3831 | 51 ms | 88 ms | 12,2 / 361 ms |
| maximizado | 109 | 2,5 ms | 2,4 ms | 0 / 0 |
| saída de texto | 146 | 3,1 ms | 2,7 ms | 0 / 0 |

### G7.7 (novo) — present do kernel (`468e04d`)

`surface.blit_rect` copiava o retângulo backbuffer→scanout (write-combining)
com um laço de palavras gerado pelo compilador, linha a linha. Agora usa o
`memcpy_asm` (`rep movsb`) e, quando o retângulo tem a largura da tela, faz uma
única cópia das linhas inteiras (mesmo pitch nos dois buffers, padding incluso).
- A/B: present no desktop vazio **250 → 5,3 ms/s** (~47×, mesmos ~12 Mpx/s);
  launcher 181 → 6,1 ms/s; terminal 88 → 2,7 ms/s — ~24% de CPU devolvidos com
  o desktop parado.
- Correção: `surface_smoke: PASS` (confere o pixel no scanout); `verify.sh` 2/2
  com as checagens de cor do `test-shell-interaction` (lidas por screendump do
  scanout); `test-clip-focus` PASS.

### G7.5 corrigido (`4d07e2a`, oráculo `e1c51c4`)

O fast path commitado em `9e24797` trocava vermelho e azul (ver linha G7.5).
O oráculo `blitt` (agora na suíte `test-userspace.sh`) prova a correção e
pega o bug antigo. Compose −15 a −25% por pixel no caminho com gama, que é o
caminho que roda em qualquer hora.

### Backdrop (G1.2) — onde vai o quadro

25,6 ms por quadro: imagem + deriva do chão (bilinear em f64) 13,3 ms; luz
(`exp` por pixel) 11,7 ms; estrelas 0,6 ms. O ritmo é `gap = max(50 ms, 2,5 ×
custo)`, então o backdrop usa até ~40% de uma CPU por desenho, e com uma janela
grande não maximizada continua desenhando o quadro inteiro. As reduções reais
mudam o que se vê ou como se vê (ver linha G1.2) — ficam para decisão.

### Custo do desktop parado, antes × depois desta rodada

| | antes | depois |
|---|---|---|
| present | 250 ms/s | 5 ms/s |
| compose | 131–147 ms/s | 124–126 ms/s |
| backdrop | 347–385 ms/s | 343–385 ms/s (G1.2 pendente) |
| total | ~73% de CPU | ~48% de CPU |

### Rodada final — file manager, limites, MSI

Workload: disco com `/many` de 1000 arquivos; files aberto pelo terminal, grade
(`Ctrl+2`), busca `file1`/`file2` digitada e apagada, rolagem pela roda do mouse.
Medição por timers MEAS-TEMP no serial (removidos antes dos commits).

| | antes | depois |
|---|---|---|
| busca, por tecla | 171–202 ms | 26–38 ms (`5e56543`) |
| `grid_build` | 2,1–23,7 ms | 0,01–0,05 ms (`133c74c`, `756b620`) |
| `arrange` da grade | 49,5 ms médio, 72,6 máx | 1,8 ms médio, 6,9 máx (`756b620`) |
| tiles existentes | 1000 | 30–40 |

- `5e56543`: o readdir lia do disco o mesmo cluster de diretório para cada
  entrada (uma entrada por chamada). Agora o volume guarda o último cluster lido
  numa página DMA própria; `cluster_write`/`run_write` invalidam. O teste novo
  do fs-read (`875c392`) lista, cria um arquivo e lista de novo.
- G16.1/G16.2: oráculo MEAS-TEMP (índice e texto de cada label contra o
  modelo) `bad=0` em 18 + 97 chamadas; screendumps conferidos antes e depois
  de rolar.
- G25.2/G20.4 já estavam commitados (`777d40c`, `adea082`); só a tabela estava
  desatualizada.
- G16.4, G25.4, G25.5: NOT_APPLICABLE por leitura do código (ver linhas).
- G19.2: BLOCKED. O ganho máximo é <1% (G19.1), e é uma mudança arquitetural
  que só se valida em hardware real.

Incidente: o `/tmp` (tmpfs) estourou a cota com 4,7 GB de artefatos guardados
pelos testes desta campanha (`/tmp/causticos-*`). Eles não foram apagados nem
movidos (o move foi negado); as execuções seguintes usaram `TMPDIR` em
`/var/tmp`.

### G29 (novo, achado da medição de G16.4) — miniatura decodificada no laço da UI

Cada `kinds.step` (decodificar o PNG, reduzir a 96 px, subir a textura) leva
~204 ms em média (máx. 265 ms) para uma imagem 800×600, e roda no laço
principal do files: enquanto uma pasta de fotos gera miniaturas, cada tecla ou
clique pode esperar até ~0,25 s. Não está no paint (o que o G16.4 suspeitava),
mas é latência real. Corrigir pede decodificar numa thread à parte, ou de forma
incremental, e o decodificador PNG fica no `caustic-media` (externo).
**BLOCKED** pelo mesmo motivo do G16.3; registrado para decisão. Não conta nos 81
itens do plano.

### Fechamento

- Plano × status cruzados por script: 81 IDs de item no plano, 81 linhas no
  status, nenhum faltando em nenhum dos lados.
- Suíte do userspace numa passada só, depois que os logs dos testes passaram a
  respeitar o `TMPDIR` (`c218524`, `5b84fee`): **32 passed, 0 failed**.
- Revisão independente (Reviewer só leitura) de `5e56543`, `133c74c` e
  `756b620`: nenhum bug. Conferiu todos os caminhos que escrevem cluster de
  diretório, os dois volumes, o `fs_lock`, o scratch e o discard; na grade,
  hit-test/clique/menu por `Tile.i`, a conta da janela (n=0, offset além do
  fim), a troca de colunas e o timer. Uma observação: a grade não rola até o
  cursor quando ele anda pelo teclado, mas isso não existia antes, então não é
  regressão.
