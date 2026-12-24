# Status pela auditoria ORIGINAL (26 achados)

Fonte da verdade: a auditoria da sessão `dff1a2ff` (2026-11-21 23:25),
extraída para `build/night-logs/original-audit.md`. Cada subitem que ela
propõe tem um ID estável `A<achado>.<n>`; a coluna "Plano" liga ao ID do
`PERFORMANCE_STATUS.md` (inventário de 81 itens derivado do código) quando os
dois tratam da mesma coisa. Os dois inventários foram fundidos aqui, sem
duplicar: um subitem que aparece nos dois conta uma vez.

Estados:

- `FIXED`: código no branch, com teste/medição.
- `PARTIAL`: parte do que a auditoria propõe está feita; o resto está descrito.
- `UNRESOLVED`: viável neste repositório e não feito.
- `BLOCKED`: depende do Caustic ou do caustic-media, que têm agentes próprios
  (requisitos em §Dependências).
- `NOT_APPLICABLE`: só com medição de que o custo não existe ou de que a
  mudança não teria efeito, nunca por prioridade baixa.

Branch `agent/night-os`, worktree `.agent-night-os`, base `19e1629`.

## Resumo

| Estado | Qtde | % |
|---|---:|---:|
| FIXED | 42 | 61,8% |
| PARTIAL | 3 | 4,4% |
| UNRESOLVED | 2 | 2,9% |
| BLOCKED | 9 | 13,2% |
| NOT_APPLICABLE | 12 | 17,6% |
| **Total** | **68** | |

Tratados (FIXED + PARTIAL + NOT_APPLICABLE): 57 de 68 (83,8%). Resolvidos
(FIXED + NOT_APPLICABLE): 54 de 68 (79,4%). Contagem feita por script sobre
as linhas `A*` abaixo. Os achados novos (N1–N18) estão fora dessa conta; todos
foram corrigidos ou registrados.

Na reconciliação anterior eram 64 subitens: 24 FIXED, 2 PARTIAL, 9 UNRESOLVED,
9 BLOCKED e 20 NOT_APPLICABLE. A lista cresceu para 68 porque alguns itens
foram separados. Exemplos: 5 virou leitura, escrita, readahead e
`BlockRequest`; 10 virou leituras, divisões, TSC e página de relógio. Vários
NOT_APPLICABLE antigos foram reabertos porque não tinham medição de que o
custo não existe (G2.2, G11.1, G11.2, G12.1, G22.1, G19.2). Desses, G2.2,
G11.2 e G22.1 foram corrigidos nesta rodada.

## Inventário

### 1. Desktop animado

| ID | Subitem | Estado | Plano | Evidência / próximo passo |
|---|---|---|---|---|
| A1.1 | Backdrop em meia resolução + mapa `x→sx` | FIXED | G1.2 | `bc66b6d`, como modo opcional (decisão do dono): `wallpaper_quality adaptive` no `wm.conf` (`DESK_ADAPTIVE`). A resolução cheia continua o padrão, e um quadro parado é a cópia em tamanho cheio nos dois modos (parado, a meia resolução era +23% pior). Em movimento, o horizonte é desenhado em 640×360 sobre a foto reduzida 2×2 e ampliado por bilinear inteiro exato em lanes empacotadas, com cache de duas linhas; as estrelas são desenhadas em tamanho cheio depois da ampliação (era nelas a perda do protótipo). O recorte da janela vale também em meia resolução (borda alargada de 1 px, buraco encolhido de 1). `[MEDIDO]` `hzb` na foto real (KVM, -O2): **em movimento 25,2 → 10,6–10,7 ms por quadro (−58%)**, PSNR ~42 dB, máximo 110, 0,32% das amostras mais de 16 níveis fora, `clipped_wrong=0`; os hashes do modo cheio não mudaram. `bench-desktop.sh` A/B 2+2, CPU do backdrop: vazio **404–420 → 212–252 ms/s**, janela 187–204 → 117–138, launcher 379–418 → 178–221, com mais quadros (~16,7 → ~19/s). Oráculo: o `scenet` repete as 10 caixas e os 9 buracos de recorte no modo adaptativo (byte a byte entre recortado e inteiro) e limita a diferença média contra o cheio (≤ 300/100 de nível; medido 53); um mutante com o buraco em meia resolução grande demais falha. Ocioso: o quadro parado é o mesmo código de antes |
| A1.2 | Base estática + só a luz por quadro; parallax como offset no blit | PARTIAL | G1.2 | `[MEDIDO]` perfil de um quadro de 1280×720 (KVM): imagem 12,9 ms em movimento e 0,26 ms parada (parada, já é a base estática copiada), luz **11,6 ms nos dois casos**, estrelas 0,5 ms. `f6b8a58`, só mudanças exatas (o hash do quadro inteiro, em movimento e parado, não muda): cópia por palavras, bilinear com B e R em pistas de 32 bits, e o halo pulado onde não consegue mudar um pixel. Em movimento **25,6 → 23,5 ms (−8%)**, parado **15,1 → 10,6 ms (−30%)**. O parallax como deslocamento de blit muda o visual (a deriva varia por pixel com `lw`), e o resto do custo é o laço de ponto flutuante da luz, escalar no codegen do Caustic. **Mais um corte exato (2026-11-24), `1540dd4`:** na luz, tudo o que depende só da coluna (u, a altura da borda, a distância ao centro do clarão, o decaimento horizontal do clarão e os termos de coluna do spot e do halo, cinco divisões e uma `expneg`) sai de uma tabela calculada uma vez por quadro, e o termo de linha do halo uma vez por linha, com as mesmas operações na mesma ordem. Hashes do quadro iguais, em movimento e parado; `scenet` PASS em smp1/2. `[MEDIDO]` `hzb` (KVM, -O2, 2 rodadas): em movimento **27,7 → 25,5–26,2 ms**, parado **12,3–13,3 → 11,3–11,5 ms**. O que sobra por pixel são as divisões e `expneg` que dependem de linha e coluna juntas, e a amostra bilinear da imagem; reduzir isso exatamente pediria SIMD no codegen (Caustic) ou mudar o visual padrão (o parallax por offset), que o dono quer preservado. O modo `adaptive` do A1.1 é a opção que troca visual por custo |
| A1.3 | Região exposta do WM para o backdrop | FIXED | G1.2 | `c61a21b` (`_covered` real), `bc90d82`, `b58e24b`. O compositor manda, a cada quadro do fundo, o retângulo envolvente do desktop exposto e o retângulo da maior janela opaca (as duas coisas que `desk_vis` já calculava). O horizonte não é desenhado sob a janela, e é desenhado inteiro a cada 0,5 s e quando o ponteiro move a cena: o escondido nunca fica mais velho que isso (a deriva sozinha é < 0,5 px). `scenet` (57 casos, na suíte) confere byte a byte que o recortado é igual ao inteiro e que fora do recorte nada muda; dois mutantes falham. `[MEDIDO]` `bench-desktop.sh` A/B na fase `window` (terminal no tamanho padrão): CPU do backdrop 374 → 225 ms/s (−40%), custo por quadro ~25 → ~12,7 ms, com mais quadros (14,9 → 17,7/s). Inspeção visual ao fechar a janela: o fade já desenha o fundo inteiro sob ela; sem emenda |
| A1.4 | Troca R/B por palavra no `desk_blit` 1:1 | FIXED | G7.5 | `9e24797`, `4d07e2a`; `blitt` confere pixel a pixel (`e1c51c4`) |
| A1.5 | Present direto do backdrop sem janelas | UNRESOLVED | — | `[MEDIDO]` desktop vazio: o compositor compõe ~14,8 Mpx/s do fundo; depois de N11 isso custa 87–91 ms/s (antes 148–153), mais ~5 ms/s de present. O present direto pularia a composição, mas a troca de canais e o night light continuariam por pixel em algum lugar (o backdrop desenha RGBA sem gama), e o buffer passaria a ser lido pelo scanout enquanto o backdrop escreve o próximo. Exige definir o dono do buffer, o formato e o tearing; não feito. **Investigação (2026-11-24):** `[MEDIDO]` bench temporário (`build/night-tmp/dbb.cst`, flags do compositor, KVM, 3 rodadas): `desk_blit` de um quadro 1280×720 com o night light custa **4,9–5,1 ms**, e uma cópia por palavras dos mesmos bytes **1,1–1,5 ms**. Cerca de 3,7 ms por quadro são a LUT do night light e a troca de canais. O night light fica ligado a qualquer hora depois que o relógio responde, então esse custo não some com o present direto, só passa para o backdrop. Sem flip de scanout (o framebuffer do bootloader tem endereço fixo e o kernel não troca a página mostrada), todo present ainda escreve no FB. O que o present direto poupa de fato é uma passada de memória (~1,1 ms por quadro) mais o present (~5 ms/s): a ~15 quadros/s, **~20 ms/s dos 87–91 ms/s (≈22%, ~2% de um núcleo)**, com o desktop vazio. Para isso, o backdrop teria de escrever no FB (posse do scanout), aplicar o night light ele mesmo e deixar o compositor desenhar o cursor por cima sem rasgar. Ganho pequeno e mudança grande de posse; fica aberto com esse teto e esses requisitos. **Decisão (2026-11-24, arquitetura autorizada):** o flip de página não existe no framebuffer do GOP/Limine (endereço fixo, sem registrador de scanout); só o Bochs VBE (offset Y) e o virtio-gpu (`SET_SCANOUT`) teriam, e seriam drivers novos só de VM. O teto medido continua ~2% de um núcleo com o desktop vazio, e o modo adaptativo do A1.1 já corta o custo do backdrop pela metade. Não implementado: o ganho não justifica trocar o dono do buffer |
| A1.6 | `_covered` congela o fundo com a janela em snap | FIXED | — | `c61a21b`; `test-snap-desk` falhou na base e passou 2/2 com a correção (`0beb425`, na suíte) |

### 2. Troca de contexto e IPC

Base de medição: `ipct` (`fc1c584`, `ebb0b52`, na suíte), com 10.000 round
trips de 8 B entre dois processos e depois entre duas threads, sob KVM.

| ID | Subitem | Estado | Plano | Evidência / próximo passo |
|---|---|---|---|---|
| A2.1 | `band_avg_vruntime`/`update_band_min_vruntime` O(n) com `thr_get` por nó | NOT_APPLICABLE | G2.2 | `3adf5e9` tirou o hash e o preempt por nó (a varredura lê a Thread pelo nó; `pick` 822 → ~500 ciclos). A árvore aumentada (`sum_w`/`sum_wv`) não compensa: `[MEDIDO]` contador temporário em `band_avg_vruntime`, desktop smp2 (boot + 5 fases do `bench-desktop`, ~60 s): 53.666 chamadas percorreram 36.637 nós, **0,68 por chamada**, máximo 4 (0 nós: 22.107; 1: 26.660; 2: 4.725; 3: 167; 4: 6). Manter somas incrementais custaria trabalho em todo insert/remove para poupar menos de uma leitura de nó |
| A2.2 | `rb_find_by_val` O(n) na remoção | FIXED | G2.2 | `7d30a1a`: nó embutido na Thread, remoção sem busca. `rlrem` caiu de 755 para ~450 ciclos. `rb_smoke` (200 nós, invariantes a cada passo) passa e falha com um mutante (fixup removido) |
| A2.3 | `kmalloc`/`kfree` de nó RB por insert/remove | FIXED | G2.1 | `7d30a1a`: `rb_insert_node`/`rb_delete_node` não alocam |
| A2.4 | `thr_get` → `thread_ptr` (hash + preempt) em todo acesso; cache do thread atual por CPU | FIXED | — | `08196d5`: `PerCpu.current_ptr` (gs:0xC8, conferido em `check_offsets`), mantido pelo `set_current_tid`. A thread acha o próprio registro com um load via gs e confere o `tid` dentro dele. `[MEDIDO]` ~287 chamadas de `thread_ptr` por round trip de IPC, a maioria para a própria thread; `ipct` smp1, melhor caso: 9,68–9,77 → 9,28–9,31 µs (−4%). A tabela de tids continua para as outras threads. Depois, o wake, o switch e a run queue passaram a buscar o registro de outras threads uma vez por função (`d9e8052`, `aee66de`): `ipct` smp1 4,57–4,58 → 4,31–4,35 µs depois de N12 |
| A2.5 | Wake path (`place_vruntime` → média da banda) | NOT_APPLICABLE | — | A mesma varredura de A2.1, com a mesma medida: 0,68 nó por chamada, máximo 4 |
| A2.6 | Switch direto | UNRESOLVED | — | A auditoria põe "só depois". Metade do piso de ~20 µs era a reescrita do timer da LAPIC a cada `schedule()` (N6, corrigido). Um trace por TSC do round trip (marcas temporárias em `dispatch`, `schedule`, `chan_read`/`chan_write`, `poll_wake_key`) achou o resto: 4 trocas por round trip em vez de 2 (N12, corrigido) e uma busca na tabela de tids por campo no wake e no switch (`d9e8052`). `ipct` smp1, melhor caso: **9,7 → 4,6 µs** entre processos e 4,4 µs entre threads. Restam 2 trocas, o mínimo de um pedido/resposta numa CPU. `[MEDIDO]` por troca: `pick` ~400 ciclos, `runlist_remove` ~540, `runlist_insert` ~750, `account_runtime` ~960. O switch direto pouparia o `pick` e o `remove` nas duas e um insert: ~2,6k de ~17k ciclos (TSC de 3,7 GHz), **teto de ~15%**. Falta o desenho: entregar a CPU ao acordado só quando o EEVDF o escolheria de qualquer jeito. Depois disso, mais três cortes no mesmo caminho. `aee66de`: insert e remove da run queue buscam o registro uma vez. `8da8cc8`: a contabilidade não calcula mais um lag que nada lia (uma varredura da banda e uma divisão por cobrança). `607cac0`: com um só candidato na banda, o `pick` não calcula a média, porque ele é a escolha de qualquer jeito, e esse é exatamente o caso da troca em que o `prev` bloqueia. `ipct` smp1: **4,6 → 4,09–4,15 µs** entre processos e 4,00–4,01 µs entre threads. Um trace agregado (10.000 trocas) dá por troca: `pick` 433, `remove` 392, insert do `prev` 455, contabilidade 380, TSS/CR3/FS 596 ciclos. Testei trocar os acessores do rbtree por acesso direto e não mudou nada mensurável; revertido. O teto que sobra para o switch direto é ~0,8k ciclos por troca, **~10% do round trip**. **Protótipo testado (2026-11-24), revertido:** um slot de entrega por CPU. A thread acordada por quem roda na própria CPU contava como enfileirada mas ficava fora da árvore; o `pick_next` a pegava direto quando era a única candidata e, nos outros casos, todo leitor da árvore (pick, média e piso da banda, roubo de trabalho) a inseria antes, então nenhuma decisão do EEVDF mudava. `ipct` A/B 2+2, smp1 melhor caso: 4,14–4,17 → 4,22–4,27 µs (nada). Contadores temporários explicam: de 16.384 entregas adiadas, 16.147 foram desfeitas e só 236 (1,4%) foram usadas. O wake liga `need_resched`, então quem acordou é preemptado na saída do syscall ainda RUNNABLE, e a troca tem dois candidatos. Um switch direto que preserva as escolhas do EEVDF não tem o que pular aqui. O ganho só viria mudando a política: preempção no wake só quando o acordado é elegível e tem deadline mais cedo (como o `check_preempt_wakeup` do Linux), deixando o waker seguir até bloquear. Isso troca latência de wake (entrada, compositor) por throughput, então não foi feito sem um teste de latência de entrada que mostre o custo **Latência primeiro (2026-11-24):** antes de mexer na política, o teste determinístico `latt` (`e88eca2`, na suíte) mede quanto um thread acordado espera pela CPU com quem o acordou girando, e com um sleep de 1 ms ao lado de outro thread girando. A política atual reprovou: smp1, waker girando, p50 202 µs, p99 3,4–4,3 ms. A causa (N16) era a volta do syscall não olhar `need_resched`; o acordado esperava o próximo tique. Com `e17e4bf`: p50 3 µs, p99 6–8 µs, e o `ipct` não mudou. Com a preempção no wake garantida, o switch direto que preserva as escolhas do EEVDF não tem o que pular (o protótipo de entrega usou 1,4% das vezes, sem ganho), e a única fonte de ganho que sobra é deixar o waker seguir até bloquear, que é justamente o que o `latt` reprova e o dono vetou ("não sacrificar a latência do teclado e do compositor"). Correção: a política de preempção por elegibilidade/deadline não foi implementada nem medida, então o item segue aberto. Sem mudança de política até aqui, com esse teto (~10% do round trip) e o `latt` como guarda para quem retomar |

### 3. Terminal

| ID | Subitem | Estado | Plano | Evidência / próximo passo |
|---|---|---|---|---|
| A3.1 | `_glyph_c`/`_cursor` chamam `_putpix` 144×/caractere em modo TEXT | BLOCKED | G3.1 | `../Caustic/std/causticos/term.cst` (`_glyph_c` ainda faz o laço). `318b22f` tirou só o flush de pixels do wterm, que é outra coisa. Conserto já existe no Caustic, branch `agent/night-caustic` (`0d2b6a1`), sem merge no main e sem instalar. Integração verificada (ver §Bloqueios) |
| A3.2 | Divisão por acesso ao grid (`_grid_get`/`_grid_set`/`_live_phys`) | BLOCKED | — | Caustic `term.cst`. `wterm_grid.cst:flatten_rows` é deste repo e repete a divisão por linha, não por caractere. Conserto já existe no Caustic, branch `agent/night-caustic` (`0d2b6a1`), sem merge no main e sem instalar. Integração verificada (ver §Bloqueios) |
| A3.3 | `cp_width` sem caminho rápido ASCII | PARTIAL | G3.2 | `4b0358e`: o repl (deste repo) trata ASCII sem a tabela. `cpwidth.cst` (Caustic) não tem o fast path. O fast path do `cpwidth.cst` também já está em `0d2b6a1` (agent/night-caustic), integração verificada |
| A3.4 | Cache ASCII de `font.glyph_index` | BLOCKED | — | Caustic `font.cst`. Conserto já existe no Caustic, branch `agent/night-caustic` (`0d2b6a1`), sem merge no main e sem instalar. Integração verificada (ver §Bloqueios) |
| A3.5 | Primitivo de scroll | BLOCKED | G3.4 | O lado deste repo está feito, como patch de integração: `33ffd48` (`integration/caustic-std/wterm-scroll-shift.patch`) + `scripts/test-wterm-scroll.sh` (`5158bcb`). O wterm pede a dica (`term.set_scroll_hint`), e a cada `take_scroll` move as linhas já desenhadas com o `OP_MOVE_REGION` do toolkit (`tree.shift_request`, já no caustic-media `12761b8`), só quando é seguro: a vista no fim, sem camadas, a janela no lugar, e o deslocamento menor que a tela. Senão, repinta tudo como antes. O compositor recorta e trata a sobreposição (contrato do agente do Caustic). Oráculo: A/B de pixels contra um wterm de referência em 7 casos (rajada `seq 1 300`, linhas soltas, linha quebrada de 200 caracteres, `clear`, `seq 1 45`, saída em segundo plano), grade comparada pixel a pixel. O controle com o wterm antigo passou 2/2, o novo também 2/2 (`rows moved=31 kept=372/341`), e um mutante que move uma linha a mais falha 4 de 7. Integração com o Caustic `700a4cc`: verify 6/6 ×3, suíte 37/37, `wterm-output`, `tty-hold` e `clip-focus` PASS. Bloqueado só pela instalação do std (`set_scroll_hint`/`take_scroll` não estão no std instalado) |

### 4. Shell fullscreen

| ID | Subitem | Estado | Plano | Evidência / próximo passo |
|---|---|---|---|---|
| A4.1 | `term.flush` apresenta a tela inteira, ignora `take_dirty` | BLOCKED | — | Caustic `term.cst:1212`. Present cheio ≈ 0,4 ms (G7.7). Conserto já existe no Caustic, branch `agent/night-caustic` (`0d2b6a1`), sem merge no main e sem instalar. Integração verificada (ver §Bloqueios) |
| A4.2 | `pump_job` apresenta a cada leitura | FIXED | G4.1 | `e696c56` |
| A4.3 | Ler 4 KiB em vez de 256 B | FIXED | G4.1, G18.1 | `e696c56`, `228d518` (wterm: 2,3× no A/B) |
| A4.4 | `_scroll` em modo pixel faz memmove de quase a tela | BLOCKED | — | Caustic `term.cst`. Conserto já existe no Caustic, branch `agent/night-caustic` (`0d2b6a1`), sem merge no main e sem instalar. Integração verificada (ver §Bloqueios) |

### 5. FAT32 / disco

| ID | Subitem | Estado | Plano | Evidência / próximo passo |
|---|---|---|---|---|
| A5.1 | Leitura: clusters contíguos numa requisição | FIXED | G5.1 | `b550fdd`; `test-fs-read` byte a byte (PASS de novo nesta rodada) |
| A5.2 | Escrita: run contíguo num comando | FIXED | G5.4 | `3e236c3` |
| A5.3 | Readahead assíncrono com os vários slots do AHCI | FIXED | — | `1330490`: read-ahead síncrono no run buffer (754 leituras do `fs-read`: 760 → **118 comandos**; 2 MiB em pedaços de 4 KiB: 43–59 → ~9 ms, ~3,8 ms com a janela de FAT de N10). `86ec2de` + `95ace6b`: a parte assíncrona. `io.read_submit`/`read_wait` e dois campos opcionais no `StorageDevice` (só o AHCI tem; o `ram0` não). Depois de uma leitura sequencial, a run seguinte da cadeia vai para um segundo buffer de 64 KiB enquanto o chamador copia; a leitura que chega nela espera e troca os buffers. Com isso há dois comandos em slots diferentes ao mesmo tempo. Uma escrita na faixa espera a leitura e a descarta. Oráculo: o `vfs.self_test` reescreve um pedaço da faixa do prefetch; num `/` em AHCI (`root=ahci-p0`, o único dispositivo com leitura assíncrona) o kernel sem o descarte falha em KVM smp1/2 e TCG. `[MEDIDO]` 2 MiB em pedaços de 4 KiB: 33 de 33 prefetches usados; a espera dentro do guest por 64 KiB caiu de ~250k ciclos (a leitura síncrona) para ~12k. O tempo de relógio não muda aqui (~3,6–3,9 ms), porque a thread de I/O do QEMU, que emula o disco, divide com a vCPU o teto de 100% de CPU; num disco real os dois andam em paralelo |
| A5.4 | `BlockRequest` alocado por requisição em `io.run_sync` | NOT_APPLICABLE | — | `[MEDIDO]` com A5.1 sobra ~1 requisição por 64 KiB contíguos, e o heap inteiro (todas as alocações do kernel) recebe ≤ ~340 aquisições/s no desktop, sem contenção (A12.1). Um `kmalloc`/`kfree` de ~100 ciclos por requisição de disco não aparece |

### 6. Cópias e zeros byte a byte

| ID | Subitem | Estado | Plano | Evidência |
|---|---|---|---|---|
| A6.1 | `copy_from_user`/`copy_to_user` | FIXED | G6.1 | `6680b91` |
| A6.2 | `fat32.cst` cluster→destino | FIXED | G6.2 | `0c32dae` |
| A6.3 | `fat32_file.cst` | FIXED | G6.2 | `0c32dae` |
| A6.4 | Zero de página no pmm/pzero | FIXED | G6.1, G23.1 | `e8519e3` (`memzero_asm`) |
| A6.5 | Anéis de canal | FIXED | G17.1 | `34041ae` |
| A6.6 | `netbuf.copy`/`sum16` | FIXED | G14.1 | `cad5451`, `nett` 127 checks |
| A6.7 | `netdev` `rx_push`/`rx_pop` | FIXED | G14.3 | `284ac40` |
| A6.8 | `imgcache` cópia por página | FIXED | — | `fea9f43`: `_lay_pages` 76–180 M → 2,2–2,6 M ciclos |
| A6.9 | Zero seguido de overwrite (`_lay_pages` `ALLOC_ZERO`, `acquire_fb` 4 MiB) | NOT_APPLICABLE | — | `[MEDIDO]` o `_lay_pages` inteiro (zero + cópia) custa 2,2–2,6 M ciclos (~0,7 ms) por boot do desktop (`fea9f43`): o zero é parte disso. O do `acquire_fb` acontece uma vez por surface e é obrigatório: sem ele o cliente leria memória de outro processo antes do primeiro compose |

### 7. Compositor

| ID | Subitem | Estado | Plano | Evidência |
|---|---|---|---|---|
| A7.1 | Overdraw (wallpaper e janelas sob opacas) | NOT_APPLICABLE | G7.1, G7.2 | `[MEDIDO]` `bench-desktop.sh`: fundo sob opacas ≤ 6,3 ms/s (≤ 0,6% de CPU); compose inteiro com terminal maximizado 2,5–4,5 ms/s |
| A7.2 | Swap R/B por palavra | FIXED | G7.5 | = A1.4 |

### 8–10. Relógio

| ID | Subitem | Estado | Plano | Evidência |
|---|---|---|---|---|
| A8.1 | RTC lido a cada quadro | FIXED | G8.1 | `eb2001a` |
| A9.1 | `_prof_rect` com `PROF = 0` | FIXED | G9.1 | `f6d5bdd` |
| A10.1 | HPET: 3 leituras MMIO por chamada | FIXED | G10.1 | `74ea943` (1 leitura) |
| A10.2 | Divisões em `ticks_to_ns` | FIXED | G10.3 | `51d34b7`: o caminho TSC é `mul`+`shrd`. No HPET (fallback) a conversão continua |
| A10.3 | TSC invariante como clocksource | FIXED | — | `51d34b7`, `9800233`. invtsc (calibrado 50 ms contra o HPET), kvmclock com o bit estável, HPET como fallback ou com `clock=hpet`. Leitura: 79–137 ciclos contra ~36.000 do HPET sob KVM; `tscclock_smoke` (monotônico em 100k leituras, ±0,2% do HPET em 20 ms) PASS em TCG, KVM, KVM+invtsc, smp 1/2. IPC: 160 → 22 µs (smp1) e 240 → 35–56 µs (smp2) |
| A10.4 | Página de relógio em userspace | PARTIAL | — | Lado do kernel feito: `993d845`. `SYS_CLOCK_PAGE` (67) mapeia, só-leitura e NX, a página com os parâmetros do relógio; no kvmclock a própria struct pvclock do hipervisor mora nela. Layout em `abi.cst`. O `clockt` (na suíte) é o consumidor de referência e o oráculo: 200.000 leituras cercadas por dois `SYS_TIME_NOW_NS`, sem tolerância, 0 fora e nenhuma para trás, em kvmclock smp1/2 e invtsc smp1/2. No HPET a página diz "use o syscall". Um kernel que publica o `offset` 5 µs errado falha, e um filho que escreve na página morre por fault. `[MEDIDO]` por leitura: kvmclock **104 → 25 ns**, invtsc **91–92 → 12–15 ns**. Falta o consumidor do std: `sys.time_ns` do Caustic ler a página (requisito em §Dependências). **Quanto vale o que falta (2026-11-24):** `[MEDIDO]` contador temporário no `dispatch` (revertido), desktop inteiro pelo `bench-desktop.sh` em KVM smp1: 200–400 chamadas de `SYS_TIME_NOW_NS` por segundo nas fases normais, pico de ~7.500/s numa janela de 2 s. A ~80 ns poupados por chamada no kvmclock, isso dá 16–32 µs/s, e 0,6 ms/s no pico: abaixo de 0,1% de um núcleo. Um consumidor local neste repo seria um segundo leitor do relógio ao lado do std, por um ganho desse tamanho; fica no std |

### 11–12. TLB e heap

| ID | Subitem | Estado | Plano | Evidência |
|---|---|---|---|---|
| A11.1 | `CR4.PGE` + `PTE_GLOBAL` nos mapeamentos estáticos do kernel | FIXED | G11.2 | `e8d914a`: HHDM e imagem do kernel (1.729 folhas); a janela kvmap fica de fora (shootdown por reload de CR3). `nopge` desliga. A/B smp1, 8+8 execuções: melhor 20,3–22,4 µs contra 21,1–28,6 µs, mediana −4% |
| A11.2 | PCID | NOT_APPLICABLE | G11.1 | O PCID só poupa a recarga da TLB do usuário a cada troca de espaço de endereçamento; a troca de CR3 continua. `[MEDIDO]`, `ipct` com tudo desta rodada (`607cac0`, KVM smp1, A/B 2+2): entre processos 4,09–4,15 µs, entre threads do mesmo processo 4,00–4,01 µs. A diferença inteira, CR3 + TLB + o resto que muda entre processos, é **≤ 0,1 µs por round trip, ≤ 50 ns por troca (~2,5%)**. Esse é o teto do PCID. Com as páginas globais (A11.1), o kernel não perde a TLB na troca, e o custo que o PCID ataca está medido como quase ausente. O desenho, se um dia valer, está anotado: uma geração de TLB por aspace; slots de PCID por CPU indexados por um id único de aspace, não pelo ponteiro, por causa de ABA; reload com flush quando a geração mudou; e uma auditoria de que todo mapeamento do kernel é global, porque INVLPG e reload de CR3 não limpam entradas não globais de outros PCIDs |
| A12.1 | `heap_lock` global → magazines por CPU | NOT_APPLICABLE | G12.1 | `[MEDIDO]` contadores temporários no `hirq_save`. Desktop smp2 por ~60 s (boot + as 5 fases do `bench-desktop`): 20.372 aquisições, **2** encontraram o lock ocupado, 1.221 ciclos de espera no total. IPC (10.000 round trips smp2): 612 aquisições, 0 contenção. O caminho de switch e o de canal não alocam (A2.3); magazines por CPU não teriam o que tirar |
| A12.2 | Alocação no caminho de switch | FIXED | G2.1 | = A2.3 (`7d30a1a`) |

### 13–18

| ID | Subitem | Estado | Plano | Evidência |
|---|---|---|---|---|
| A13.1 | Timeout arredondado ao quantum | FIXED | G13.x | `f8ae5a8`, `1f2fbe4`, `3150683`; `sleept` (na suíte). Atraso médio de um sleep de 1 ms: 4,2 ms → 16 µs (smp1) e 8,5 ms → 15–19 µs (smp2); de 3 ms: 22 µs. Antes de N5 o smp2 variava de boot para boot (170 µs a 1 ms) |
| A14.1 | Cópias de rede | FIXED | G14.2, G14.3 | `284ac40` |
| A14.2 | Checksum | FIXED | G14.1 | `cad5451` |
| A14.3 | Anel RX mapeado (zero-copy) | NOT_APPLICABLE | G14.4 | Não feito, mas medido. Um quadro recebido passa por três cópias: o buffer de DMA do driver vai para o ring da porta (`rx_push`), o ring para o `iobuf` do kernel (`rx_pop`) e o `iobuf` para o netd (`copy_to_user` do `read`). `[MEDIDO]` com contadores temporários no `test-shell-net` (KVM, quadros de ~1 KB, 64 seguidos): a cópia 1 custa ~398 ciclos, a cópia 2 ~168, e o `net_read` inteiro ~959 ciclos de CPU por quadro. As cópias são ~59% do `net_read`, sem contar a terceira. Quase todo RX entrou pelo `rx_pump` do próprio `net_read` (3 IRQs em 192 quadros). A cópia 1 é cara porque lê memória que o dispositivo acabou de escrever, fria no cache: um ring mapeado tira as cópias 2 e 3, mas a 1 só vira misses no netd. Falta o desenho: os buffers de RX mapeados no netd (um segmento por porta), índices produtor/consumidor no lugar do `read`, a vida dos buffers quando o netd morre ou outro pega a porta (`grab`), e a escrita que hoje só o kernel faz. Testei esse passo menor: um op opcional `read_user` no KObject, para o `sys_read` copiar do ring direto para o usuário, sem a página de rebote. `[MEDIDO]` `sys_read` inteiro sobre a porta nos primeiros 192 quadros do `test-shell-net` (KVM, A/B 2+2): antes 504–510 mil ciclos, depois 519–594 mil. Nenhum ganho (~2,6k ciclos por quadro no total), então foi revertido. O que pesa por quadro é o syscall, o pump e a primeira cópia, que lê memória fria; o ring mapeado continua sendo o desenho que poderia mudar isso. **Conclusão:** o zero-copy não tem o que ganhar aqui. Das duas cópias por quadro, a 2 (~168 ciclos) foi tirada e o `sys_read` não mudou de forma mensurável. A 1 (~398) custa por ler memória fria que acabou de chegar por DMA, e com o ring mapeado é o netd que leria esses mesmos bytes frios. O teto é ~170 ciclos (<0,05 µs) por quadro, abaixo do ruído de um `sys_read` de ~2,6k. Mapear o ring só trocaria o syscall por índices compartilhados, e isso é outra otimização (lote de leituras), não o zero-copy |
| A15.1 | Damage do toolkit num bbox | BLOCKED | G15.1, G15.2 | caustic-media `backend.cst`. Conserto já existe no `agent/media-perf` (`e1874ce`, damage como lista de retângulos; `90222aa` teste com recorte e teto). O agente do media verificou no CausticOS (clone isolado de `19e1629` com a dependência trocada por `00be77f`): `test-clip-focus` PASS, 0 pixels diferentes entre capturas, área de COMMIT da mesma sessão −31%. Falta merge e release do caustic-media |
| A16.1 | Grade do files: 2 widgets/entrada, recriados por tecla | FIXED | G16.1, G16.2 | `133c74c`, `756b620` |
| A16.2 | Truncamento silencioso em 4096 widgets | FIXED | G16.2 | `756b620`: tiles só das linhas visíveis |
| A16.3 | `set_filter` relê a pasta por tecla | BLOCKED | G16.3 | caustic-media `dirmodel`. Conferido no `agent/media-perf` (`6baa23a`): `set_filter` ainda chama `reload(d)`. Requisito em §Dependências |
| A17.1 | `read` + `poll` por mensagem | NOT_APPLICABLE | G17.2 | `[MEDIDO]` 280–430 `SYS_POLL`/s no sistema todo; sem padrão redundante |
| A18.1 | `pump_job` de 256 B | FIXED | G3.3, G4.1 | = A4.3 |

### 19–26

| ID | Subitem | Estado | Plano | Evidência |
|---|---|---|---|---|
| A19.1 | MSI/MSI-X por dispositivo | FIXED | G19.2 | `d18c512`. O barramento PCI ganhou `setup_msi`/`disable_msi`: MSI-X primeiro (todas as entradas da tabela num vetor), depois MSI (uma mensagem); o `spec` dá um vetor próprio a quem pede `irq: auto` e cai para a linha se não houver MSI, vetor livre ou com `nomsi` no cmdline. O virtio com MSI-X configura `msix_config` e `queue_msix_vector` (confere a leitura de volta) e deixa de ler o ISR. No q35: vnet, vtablet e vsnd em MSI-X, AHCI e HDA em MSI, e1000 (82540EM, sem MSI) sozinho na linha 11. `[MEDIDO]` ciclos por handler no `fs-read` sob KVM: antes, cada IRQ de disco rodava AHCI (~143k) + vnet (~25,5k) + e1000 (~25,5k) ≈ 194k ciclos; o vsnd pagava ~3,9k do vtablet por IRQ. Depois, o AHCI roda sozinho (~128k por IRQ, 5 acessos MMIO que o §10.1.2 exige), **−34% por IRQ de disco**. Ver N7 |
| A20.1 | Páginas de 2 MiB para blocos grandes | NOT_APPLICABLE | G20.1 | `[MEDIDO]` custo de um miss de TLB aqui (KVM com EPT, Ryzen 5600X), com um bench temporário: uma cadeia de ponteiros aleatória, uma linha por página, linhas espalhadas pelos conjuntos do cache, 3 passadas. Com 2.048 páginas (cabe na STLB de 2.048 entradas; linhas no L2) dá ~4,8 ns por salto; com 4.096 páginas (não cabe; linhas ainda no L2) dá 15–18 ns. **Um miss custa ~11–13 ns.** Os blocos grandes daqui (backbuffer, surfaces, o quadro do backdrop) são percorridos em sequência: um miss a cada 1.024 pixels por fluxo, 2–3 fluxos no compose. Isso dá ~0,035 ns por pixel contra ~5,9 ns por pixel do compose (N11), **< 1%**, e ≤ 1,5% mesmo com um miss de 30 ns. O commit de uma surface de 4 MB, ~0,7 ms a ~680 ns por página, só acontece ao criar janela. Mapear PDEs de 2 MiB exigiria tratar folhas grandes em todo walker (`leaf_table`, `copy_*_user`, `key_find`, unmap/free) para ganhar menos de 1% |
| A20.2 | `vmm_map_page` desce a árvore por página | FIXED | G11.3 | `ce19c26`: `commit_locked` já achava a tabela-folha uma vez por 2 MiB para conferir o que estava mapeado; agora escreve cada PTE nela (`vmm.leaf_set`, `back_anon_leaf`) e só faz a descida completa na primeira página de uma folha que ainda não existe. `[MEDIDO]` `mmap` de 64 MiB repetido 6× por boot, A/B intercalado 2+2 boots KVM smp1 (10 amostras quentes de cada): mediana **~780 → ~680 ns por página (−13%)**. O resto é zerar 4 KiB |
| A20.3 | `commit_locked`: duas caminhadas por página | FIXED | — | `bb891b4`: cobertura por VMA, uma descida por 2 MiB. Veja N1 |
| A21.1 | Buffer de escrita único no VFS | NOT_APPLICABLE | G21.1 | `[MEDIDO]` 30.139 writes → 49 flushes (615:1); a troca de arquivo só acontece entre comandos |
| A22.1 | `fs_lock` durante a leitura inteira | FIXED | G22.1 | `1d10ff7`: o lock é tomado a cada 64 KiB; `test-fs-read` PASS, `vfs.test` PASS |
| A23.1 | `pzero_refill_one` zerando byte a byte | FIXED | G23.1 | `e8519e3` |
| A24.1 | 2 MiB de stack commitados por thread (`std/thread.cst`) | BLOCKED | G24.2 | Caustic. N2 foi resolvido lá (`49dc558`, em `700a4cc`): o `spawn` agora funciona no CausticOS, mas reserva **e commita** 2 MiB por thread (`_CAUSTIC_STACK`, "CausticOS has no lazily backed memory"). Requisito: commitar uma pilha inicial pequena e deixar crescer pelos probes de pilha dinâmica (commit explícito, `SYS_COMMIT`, que o kernel já tem para a thread principal), ou aceitar o tamanho como parâmetro. Oráculo: `free`/RSS do processo com 8 threads antes e depois; o `thrt` de integração para correção |
| A25.1 | Backbuffer limitado a 4 MiB (1080p cortado em 546 linhas) | FIXED | G20.4 | `777d40c` |
| A25.2 | `wp_row[2048]` | FIXED | G25.1 | `632408b` |
| A25.3 | Arrays fixos de 80 no WM / `MAX_WIN = 64` | FIXED | — | `5a05e53`, `30127bc`: hoje o conjunto de poll tem 1 + 64 + 1 + 10 = 76 ≤ 80. O WM agora confere isso ao iniciar e para com uma mensagem, em vez de escrever além de `pe`/`pmap`, se `MAX_WIN` ou as watches crescerem |
| A26.1 | Log serial no boot | NOT_APPLICABLE | G26.1 | `[MEDIDO]` 23,5 ms em 43 s de boot (0,05%) |

## Achados novos (fora dos 26)

| ID | Achado | Estado | Evidência |
|---|---|---|---|
| N1 | `commit_locked` desfazia uma falha liberando **todas** as páginas desde o início do range, incluindo as commitadas (e escritas) antes da chamada, sem descontá-las de `committed_bytes` | FIXED | `bb891b4`: o que esta chamada já mapeou fica commitado e contado; quem quer tudo-ou-nada libera o range (o `mmap` já faz isso). Achado na leitura de código; disparar a falha exige uma corrida no alocador |
| N2 | `std/thread.cst` `spawn` falha no CausticOS | FIXED no Caustic (falta instalar) | `49dc558` (agent/night-caustic, contido em `700a4cc`): `spawn` com `THREAD_SPAWN`, `join` esperando o estado zerado. `[MEDIDO]` integração: um teste fora do git (`/var/tmp/cno.QJo1/int/userspace/tests/thrt.cst`, std de `700a4cc`) com 8 threads simultâneas conferindo resultado e 200 ciclos de spawn/join passou em KVM smp1 e smp2 (×2). Antes, o `ipct` com `thread.spawn` imprimia "FAIL thread" |
| N3 | `lapic.icr_wait_idle` lia o HPET antes de olhar o bit (2 exits por IPI) | FIXED | `9800233` |
| N5 | Calibração do timer da LAPIC contava os ticks de um `busy_wait_ns(50 ms)` como se fossem exatamente 50 ms: uma vCPU parada no fim da espera inflava a taxa, e **todo** timer do boot disparava atrasado na mesma proporção (até 2× sob KVM com o host carregado) | FIXED | `1f2fbe4`: três janelas de 20 ms, cada uma medida pelo HPET em volta das leituras do contador, e a mediana das três; a conversão usa ticks/ms (ticks/µs inteiro perdia até 1% a 100 MHz). A/B intercalado smp2, 4+4 boots: sleep de 1 ms com 170–370 µs de atraso (antes) contra 15–19 µs (depois); de 3 ms, 470–1.060 µs contra 22 µs. Taxa medida: 1.000.001–1.000.006 ticks/ms |
| N6 | Todo `schedule()` reescrevia a contagem do timer da LAPIC (um exit por troca sob KVM, quatro por round trip de IPC), quase sempre para mais tarde | FIXED | `3150683`: só rearma quando o próximo tique precisa vir **antes** do armado; um tique adiantado é inofensivo (`on_timer_tick` só preempta depois do quantum). `ipct`: entre processos, 20–23 → **9,7 µs** (smp1) e 31–51 → **17–18 µs** de melhor caso (smp2); entre threads, 19–21 → 9,4 µs |
| N7 | vnet e vtablet faziam DMA (os anéis virtio) sem nunca ligar Bus Master Enable | FIXED | `d18c512`: `vio_setup` liga o BME para todo virtio, e `pci_setup_msi` liga antes de habilitar MSI/MSI-X. Funcionava por acaso: sem `VIRTIO_F_IOMMU_PLATFORM` o QEMU acessa o anel sem o espaço de bus master, mas a mensagem MSI passa por ele. Achado porque, com MSI-X, o tablet parou: o QEMU mostrava `used-idx=60` com tabela e PBA certos e nenhuma interrupção (`clipfocus`, `ttyhold`, `snapdesk` falharam). Em hardware real o anel também falharia |
| N8 | O handler do AHCI custa ~128k ciclos por IRQ sob KVM | Registro | São 5 acessos MMIO (HBA_IS, PxIS lido e escrito, HBA_IS escrito, PxCI na colheita), cada um um exit para o QEMU. A ordem é a que o AHCI §10.1.2 pede; é custo do dispositivo emulado. Um controlador com virtio-blk evitaria |
| N9 | QEMU 11.1.3: `x-query-virtio-status` aborta o processo (`visit_start_struct: Assertion ... failed`) | Registro | Bug do QEMU (comando de depuração), visto ao investigar N7. `x-query-virtio-queue-status` funciona |
| N10 | O cache de FAT guardava **um setor** (128 entradas) numa página DMA de 4 KiB: num volume de clusters de 512 B, cada leitura com seek num arquivo de 2 MiB andava ~2.000 entradas e errava ~18 vezes, um comando de disco por erro | FIXED | `b3c0077`: o cache guarda a página alinhada (8 setores, 1.024 entradas), lida num comando; a sujeira é uma máscara por setor e o writeback grava do primeiro ao último setor sujo num comando por cópia da FAT. `[MEDIDO]` 512 leituras de 4 KiB em posições aleatórias de 2 MiB: **~700 → 147–174 ms (−77%)**; sequencial de 4 KiB, ~9 → ~3,8 ms. `fsck.fat -n` limpo nas imagens do `fs-read` (KVM e TCG) |
| N11 | Com o desktop vazio, o compositor gastava ~150 ms de CPU por segundo compondo o fundo animado: ~14,8 Mpx/s a ~10 ns por pixel (troca de canais e as três tabelas do night light, ligado o dia todo) | FIXED | `ee68866`: desvios fora do laço, tabelas já deslocadas por canal, dois pixels por acesso de 64 bits. Uma checagem temporária contra a fórmula antiga conferiu 489 milhões de pixels, 0 diferenças. `[MEDIDO]` compose por segundo (`bench-desktop` com `PROF=1`, A/B 2+2, smp2): vazio **148–153 → 87–91 ms (−41%)**, launcher 123 → 70 ms, janela 61–63 → 37–38 ms |
| N12 | Toda leitura de canal acordava quem esperava na chave do canal, que é a mesma nas duas direções: o par estacionado lendo a resposta rodava, não achava nada e estacionava de novo. Eram 4 trocas por round trip de pedido/resposta em vez de 2 | FIXED | `13c6a6b`: a leitura só acorda se o ring tinha menos de `POLL_WRITE_UNIT` livres antes do pop, porque só nesse caso há writer estacionado (ring cheio) ou poller esperando espaço. Teste `1a30c1c` no `ipct`: 64 KiB num ring de 8 KiB, com writer bloqueado em `write` e em `poll(WRITABLE)`; o veredito é nenhuma leitura ≥ 25 ms. O mutante que nunca acorda na leitura falha (uma leitura de 45 ms em cada caso, smp1 e smp2); os testes antigos não pegavam, porque o park desiste em 50 ms. `[MEDIDO]` `ipct` smp1: **7,5 → 4,6 µs (−39%)**. Em smp2 não muda (~16,7 µs, ver N13) |
| N13 | Round trip entre CPUs: ~10 µs dos ~16,7 µs são a CPU remota saindo do `hlt` pelo IPI de resched, sob KVM | Registro | `[MEDIDO]` com o idle girando com `pause` em vez de `hlt` (experimento temporário, revertido), smp2 caiu de 16,7 para **7,0 µs**. Esse experimento rodou com `CPUQuota=200%` por ser uma execução curta com as duas vCPUs girando, acima do limite de 100% do goal; não foi repetido. Caminhos: um haltpoll (girar um pouco antes do `hlt` e avisar o waker para pular o IPI) gasta CPU ociosa; MONITOR/MWAIT na flag de resched resolve em hardware real, mas o QEMU padrão não expõe MONITOR, então não dá para medir aqui |
| N14 | Mapeamentos sem endereço pedido (surfaces, segmentos, páginas de imagem, mmap anônimo) iam para o primeiro buraco a partir de **0x1000**: um ponteiro nulo com um offset pequeno podia ler uma página real em vez de dar fault. Apareceu porque a primeira página de relógio caiu em 0x1000 | FIXED | `ed5d4f6`: a busca começa em 64 KiB (`MAP_MIN_VA`, como o `mmap_min_addr` do Linux); mapeamento fixo continua escolha de quem chama. O oráculo linear do `vmatree_smoke` usa o mesmo piso, e o `clockt` confere que a página fica acima de 64 KiB. Gates completos verdes |
| N15 | Um kernel linkado pelo `caustic-ld` de `agent/night-caustic` não boota: nenhum byte no serial | FIXED no Caustic (falta instalar) | **Causa:** caustic-linker `ee91c53` ("keep the R+W segment off the eh_frame_hdr page"). Imagem sem tabelas de unwind (kernel freestanding) faz `rx_end_vaddr()` devolver 0; com `--base=0xFFFFFFFF80000000` o `rodata_vaddr` é negativo como i64, `0 <= rodata_vaddr` dá falso, e `assign_addresses` põe o PT_LOAD R+W em vaddr **0x0** (`readelf`: `LOAD 0x118000 0x0000000000000000 … RW`, antes `0xffffffff80129000`). Bissecção trocando um binário por vez (cópias reais; o `caustic-mk` acha os irmãos pelo caminho real): compilador novo 60/60, assembler novo 60/60, linker novo sem saída, e o mesmo com um linker construído do fonte `2a58d41`. Reprodutor mínimo em `/var/tmp/cno.QJo1/n15/`: 4 linhas de Caustic com um global, `--freestanding --base=0xFFFFFFFF80000000` (RW em 0x0); com `--base=0x400000` os dois linkers acertam. Conserto sugerido ao agente: sair cedo quando não há tabelas e comparar sem sinal. Era uma suspeita errada dizer que o compilador gera o kernel quebrado. **Consertado** pelo agente em caustic-linker `22ca763` / Caustic `700a4cc`, com o teste `tests/ld_highbase.cst`. Conferido aqui: o reprodutor põe o RW em `0xffffffff80003000`; o kernel linkado com o toolchain inteiro de `700a4cc` passa no selftest 60/60, e a integração completa (kernel + 124 programas + o patch do wterm) passa verify 6/6 ×3 e a suíte |
| N16 | Um thread acordado durante um syscall esperava o próximo interrupt para rodar: a volta para o ring 3 não olhava `need_resched`, só a volta de interrupt e o release de lock olhavam. Com quem acordou girando, a espera ia até o fim do quantum | FIXED | `e17e4bf`: `at_user_boundary` chama `schedule()` quando a flag está ligada e a preempção não está segura. `[MEDIDO]` `latt` (`e88eca2`), smp1: p50 **202 → 3 µs**, p99 **3,4–4,3 ms → 6–8 µs**; o kernel antigo reprova o teste. `ipct` A/B 2+2: smp1 4,2–5,4 → 4,2–4,4 µs (sem perda), smp2 dentro do ruído |
| N17 | Paradas de ~50 ms no `latt` em smp2 | Hipótese (throttle do host) | **Medido:** numa rodada o `cpu.stat` do scope da VM deu `nr_throttled` 14 de 30 períodos (614 ms), e o thread que gira viu buracos de ~50 ms no próprio relógio. **Não provado:** não houve controle sem a cota, e o traço (um IPI desde o wake, `schedule` vindo de interrupt) não distingue IPI atrasado de timer. Três mudanças no escalonador feitas nessa investigação foram desfeitas sem commit |
| N18 | Userspace inteiro em `-O1` reprova: `u64t` (`max % 3` em u64 dá -1) e `kabi` (exit 139) | Aberto, reportado ao Caustic | Suíte 36/38 e `verify --kvm --smp 2` 5/6 (causa deste não apurada). Não commitado. O kernel em `-O1` (`19c9a27`) e o compositor/WM em `-O2` (`b30e9cf`) passaram os gates, e `-O2` no kernel não boota. **Reduzido:** nativo, `%` de u64 por constante sai errado em `-O2` (0.1.11 e `700a4cc`); divisão e `%` com operando de execução saem certos, e `-O1` nativo passa. No CausticOS o `u64t` falha já em `-O1` (determinístico; `-O0` passa 59/59). **`kabi` em `-O1`:** o mesmo binário morre no mesmo rip (0x40c75c, busca de instrução no meio de uma string da rodata) no kernel `-O0` e no `-O1`, 3 de 3 em cada, e o `kabi` `-O0` não dá fault no kernel `-O1`: o defeito está no programa compilado, não no kernel. Qual instrução salta para lá não foi achado. **Exposição:** `rg` não acha u64 no `userspace/wm` nem nas libs dele conferidas (o std não foi conferido); no kernel, o único `%` de u64 é `random.below`, chamado só pelo selftest, com 4. O crash do `kabi` não vem de `19c9a27`. Mas a causa no compilador está aberta, e o mesmo defeito pode atingir código do kernel (`-O1`) ou do compositor/WM (`-O2`) que os gates não exercem: os dois commits continuam provisórios |
| N4 | `qemu.sh`/`verify.sh` usam TCG por padrão; o caminho kvmclock/invtsc só roda com `--kvm` ou `+invtsc` | Registro | Matriz desta rodada: TCG (HPET), KVM (kvmclock), KVM+invtsc, KVM com `clock=hpet nopge` |
| G28 | Linha digitada perdida em troca rápida de jobs (1/9) | NOT_APPLICABLE | `[MEDIDO]` Reproduzido 6 de 6: 12 linhas `seq … && touch /gN` digitadas em sequência pelo `sendkey` do monitor; da 6ª em diante saem embaralhadas (Shift preso). A causa é o harness. (1) Sem Enter, sem job nenhum, a linha também para em ~16 caracteres, e o anel do kernel não registra perda: os eventos não chegam ao guest. (2) Com 40 ms entre teclas, 12/12 linhas. (3) A mesma rajada por QMP `input-send-event` (4 ms por evento, ~60 caracteres/s, sem a fila com atraso do `sendkey`), com os jobs começando e terminando no meio: 12/12 linhas e 3.600/3.600 linhas no arquivo, 2 de 2. O shell e o kernel entregam rajadas inteiras; quem perde é a fila do `sendkey` do QEMU. Script em `build/night-tmp/g28.sh` |
| G29 | Miniatura decodificada no laço da UI (~204 ms) | BLOCKED | caustic-media: decode em segundo plano feito no `agent/media-perf` (`6b86c39`, `90222aa`, `load.Job`; `6baa23a` decode progressivo). O decoder progressivo do caustic-image está no branch `agent/progressive-decode` e o agente do media diz que integrar exige merge e release dele. Falta também o app de arquivos usar o `load.Job` |

G28 e G29 vêm do plano de 81 itens e não estão na tabela de 68.

## Bloqueios: o que foi tentado

Um item fica BLOCKED só quando o conserto mora em outro repositório. O goal proíbe editar o Caustic e o caustic-media, então o trabalho daqui é provar o requisito e, quando o outro agente já entregou, provar que a entrega se integra.

- **Integração com o Caustic (`agent/night-caustic`, head `1cd7048`; o commit do terminal é `0d2b6a1`).** Sem escrever no repositório nem no worktree do agente:
  - o `std` e os submódulos fixados pelo branch saíram por `git archive` para `/var/tmp`;
  - o std novo não compila com o compilador instalado (`__opt_level`), então o toolchain do branch foi construído lá, com o binário do agente como estágio 0;
  - o userspace inteiro deste repo (124 programas) compilou contra esse std e esse toolchain;
  - o kernel ficou com o compilador instalado, por causa de N15.
  
  Resultado: `verify` 6/6 em KVM smp1/2 e TCG smp1, suíte **37 passed, 0 failed**, `tty-hold` e `clip-focus` PASS. A3.1, A3.2, A3.3 (parte do Caustic), A3.4, A4.1 e A4.4 estão consertados lá e se integram. O que falta é o merge no main do Caustic e a instalação do toolchain, e N15 impede instalar este. O `wterm-output` drenou em 0,21 s nos dois lados, então esse teste não separa os dois.
- **Alternativas descartadas para o terminal:** copiar `term.cst`, `cpwidth.cst` e `font.cst` para este repo seria um fork do std com duas cópias divergindo. O que era deste repo já foi feito: `318b22f` (o wterm sem flush de pixels) e `4b0358e` (o repl sem a tabela de largura para ASCII).
- **A3.5 (scroll):** a API opt-in já existe no Caustic (`0d2b6a1`), e o uso dela aqui está pronto como patch (`33ffd48`) com teste de pixels; aplicar espera o std instalado.
- **A10.4 (relógio):** o lado do kernel deixou de esperar o consumidor e foi feito (`993d845`, PARTIAL). Falta o `sys.time_ns` do std usar a página.
- **A24.1 e N2 (`std/thread.cst`):** N2 resolvido no Caustic (`49dc558`) e conferido aqui pelo `thrt` de integração. A24.1 continua: o `spawn` commita 2 MiB por thread.
- **A15.1, A16.3 e G29 (caustic-media):** o damage em bbox, o `dirmodel` relendo a pasta por tecla e o decoder PNG no laço da UI são código do toolkit. Este repo não tem cópia dele para consertar.

### Bloqueios por ID

| ID | Repositório | Requisito exato | Oráculo | Alternativa tentada aqui |
|---|---|---|---|---|
| A3.1 | Caustic `std/causticos/term.cst` | `_glyph_c`/`_cursor` em modo TEXT sem `_putpix` | `test-wterm-output`, suíte | Feito em `0d2b6a1` (agent/night-caustic) e integrado aqui (verify 6/6 ×3, suíte 37/37). O que falta é merge e instalação, e N15 impede instalar. Cópia local do std rejeitada (fork) |
| A3.2 | Caustic `term.cst` | `_grid_get`/`_grid_set`/`_live_phys` sem divisão por acesso | idem | Idem A3.1 |
| A3.4 | Caustic `std/causticos/font.cst` | tabela ASCII para `glyph_index` | idem | Idem A3.1. Do lado daqui, o repl já evita a tabela (`4b0358e`) |
| A3.5 | Caustic `term.cst` + este repo | API de dica de scroll; wterm e compositor movem a região | `scripts/test-wterm-scroll.sh` (A/B de pixels, 7 casos) | API em `0d2b6a1`; uso aqui pronto como patch `33ffd48`, integrado com `700a4cc` (2/2 PASS). Espera o std instalado |
| A4.1 | Caustic `term.cst` | `flush` apresenta só o retângulo sujo | idem A3.1 | Idem A3.1. O wterm daqui já não faz flush de pixels (`318b22f`) |
| A4.4 | Caustic `term.cst` | scroll em modo pixel sem memmove da tela | idem A3.1 | Idem A3.1 |
| A24.1 / N2 | Caustic `std/thread.cst` | `spawn` com caminho CausticOS (feito, `49dc558`) e pilha commitada sob demanda explícita (falta) | `thrt` de integração; RSS com 8 threads | N2 conferido com o std de `700a4cc` (smp1/2). A pilha de 2 MiB commitada continua |
| A15.1 | caustic-media (toolkit) | damage como lista de retângulos, não bbox | contagem de pixels compostos no `bench-desktop` | Feito no `agent/media-perf` (`e1874ce`) e verificado no CausticOS pelo agente do media (−31% de área de COMMIT). Falta merge/release |
| A16.3 | caustic-media (files) | `set_filter` filtra a lista em memória, sem reler a pasta | tempo por tecla no `bench-files` | Idem A15.1. O lado do kernel (`dir_list` em lote) já está feito |
| G29 | caustic-media (files) + caustic-image | decodificar miniaturas fora do laço da UI (thread ou fatias) | latência por tecla com uma pasta de fotos (`bench-pics`) | `load.Job` no `agent/media-perf`; decoder progressivo em `agent/progressive-decode` (caustic-image) sem merge; o app ainda não usa. Medido ~204 ms por miniatura no laço |

## Dependências entre repositórios

Este agente não edita o Caustic nem o caustic-media.

- **Caustic `std/causticos/term.cst`** (A3.1, A3.2, A4.1, A4.4, parte de A3.5):
  - `_glyph_c` e `_cursor` com `present_mode == 2` só chamam `_mark` e retornam;
  - `_grid_get`/`_grid_set`/`_live_phys` trocam a divisão por `if (p >= rows) p -= rows`;
  - `flush` apresenta o retângulo de `take_dirty()`, não a tela;
  - scroll em modo pixel sem memmove da tela.
  
  Teste: `cat` de 1 MB no shell e no wterm, contar `SYS_PRESENT` e o tempo. O `test-wterm-output` (G3.3) é o oráculo de correção.
- **Caustic `std/unicode/cpwidth.cst`** (A3.3): `if (cp < 0x20 || cp == 0x7F) return 0; if (cp < 0x7F) return 1;` no topo. Oráculo: a tabela atual para todo cp < 0x80.
- **Caustic `std/causticos/font.cst`** (A3.4): cache de 128 entradas de `glyph_index`.
- **Caustic `std/os/causticos.cst` `time_ns`** (A10.4): ler o relógio de uma página só-leitura mapeada pelo kernel, sem syscall. Lado do kernel, a fazer quando houver consumidor: mapear a página do kvmclock (ou uma com `tsc0`/`mult`/`offset` do invtsc) só-leitura em todo aspace e informar o endereço no bloco de início do processo. Teste: `ipct` e um microbenchmark de `time_ns` contra o syscall.
- **Caustic `std/os/causticos.cst` `time_ns` sobre a página (A10.4)**: `SYS_CLOCK_PAGE` (67) uma vez, guardado; ler como `userspace/tests/clockt.cst` `page_ns()` (modo 0 → `syscall(1)`). Teste: o próprio `clockt` com o `time_ns` do std no lugar do `page_ns` local.
- **Caustic `std/thread.cst`** (A24.1; N2 já resolvido em `49dc558`): pilha inicial pequena que cresce pelos probes de pilha dinâmica (commit explícito), ou tamanho passado por parâmetro, em vez de 2 MiB commitados. Teste: RSS de um processo com 8 threads antes e depois, e o `thrt` (8 threads + 200 spawn/join, fora do git em `/var/tmp/cno.QJo1/int/userspace/tests/thrt.cst`) para correção.
- **Instalação do toolchain do Caustic** (A3.1–A3.5, A4.1, A4.4, N2): o merge de `agent/night-caustic` no main e a instalação. N15 deixou de impedir (`700a4cc`); com o std instalado, aplicar `integration/caustic-std/wterm-scroll-shift.patch` e rodar `scripts/test-wterm-scroll.sh` com `REQUIRE_MOVE=1`.
- **caustic-media** (A15.1, A16.3, G29): lista de rects no `backend.cst` (feito em `e1874ce`, falta merge); `dirmodel.set_filter` filtrando a lista já lida em vez de `reload` (falta); o app de arquivos decodificar miniaturas por `load.Job` (a API existe no `agent/media-perf`; o decoder progressivo depende de `agent/progressive-decode` do caustic-image). A parte de A3.5 do toolkit (`tree.shift_request`/`OP_MOVE_REGION`) já está na dependência `12761b8`.

## Medições-base desta rodada

- `ipct`, KVM. Round trip entre processos: 160 µs (HPET) → 19–22 µs (TSC) → **9,7 µs** (N6) com smp1; 240 µs → 35–56 µs → **17–18 µs** de melhor caso (31 µs de média) com smp2. Entre threads do mesmo processo: ~9,4 µs (smp1).
- Leitura de relógio: HPET ~36.000 ciclos; kvmclock 107–137; invtsc 79–82.
- Switch (smp2, MEAS-TEMP, não commitado): pick 822 → ~500 ciclos, remoção 755 → ~450, CR3 ~230–280.
- `sleep(1 ms)`: overshoot de 4,2 para 0,28 ms (smp1) e de 8,5 para 0,38 ms (smp2).

## Gates desta rodada

- **Erro no meu gate, corrigido.** O `tsc-matrix.sh` (helper temporário) rodava com `--no-build --iso build/tsc-st.iso` sem refazer a ISO. A ISO era das 03:55, e a `tsc-st-hpet.iso` das 02:51. Por isso, os "selftest 60/60" que reportei para `73cee7a`, `d9e8052`, `13c6a6b` e `aee66de` rodaram um kernel anterior. O verify, o fs-read e a suíte desses commits geram a própria ISO e valeram. O script agora refaz as duas ISOs antes de rodar e imprime as horas do `kernel.elf` e das ISOs. A matriz na ponta (`95ace6b`, que contém os quatro commits) deu 60/60 em TCG smp1, KVM smp1/2 e KVM `clock=hpet nopge nomsi`.
- Selftest com `/` num disco AHCI (`root=ahci-p0`, perfil `verify`): 60/60 em KVM smp1/2 e TCG smp1. A ISO live monta `/` no `ram0`, então até aqui o selftest do VFS nunca tinha rodado sobre o AHCI.

- Selftest `smoke selftest`: 60 PASS / 0 FAIL em TCG smp1, KVM smp1, KVM smp2 e KVM smp2 com `clock=hpet nopge`. Mais 22 PASS em KVM+invtsc, smp1/2, no build do relógio.
- `verify.sh`: 6/6 em TCG smp1 e em KVM smp2, depois de cada commit de kernel.
- `test-fs-read`: PASS (`e8d914a`, `1d10ff7`).
- Suíte do userspace na ponta (`9fa5a84`): **35 passed, 0 failed** (298 s), incluindo os novos `sleept`, `ipct` e `snapdesk`. A passada anterior teve 1 FAIL no `ttyhold`, uma corrida do harness que o boot mais rápido expôs; corrigida em `9fa5a84`, com o log da falha como oráculo.
- `verify.sh` com os commits do timer: 6/6 em KVM smp1, KVM smp2 e TCG smp1.
