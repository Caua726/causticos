# PERFORMANCE_MASTER_PLAN — CausticOS

Branch: `agent/night-os`
Worktree: `/home/caua/Documentos/Projetos-Pessoais/.agent-night-os`
Base: `19e1629` (mesmo commit de `main` no início do trabalho noturno)
Data deste plano: 2026-11-22
Escopo desta tarefa: **somente documentação**. Nenhum arquivo de código-fonte foi
alterado para produzir este plano, e nenhum merge/rebase/push foi feito.

Este documento é uma especificação de execução, não um resumo. Ele cobre os 26
grupos do levantamento original, com 81 subitens derivados do código atual. Cada
subitem tem os 12 campos pedidos. Onde o levantamento original não existe, isso
está declarado explicitamente abaixo; nenhum detalhe foi inventado a partir de
memória.

---

## 0. Material de origem: o que existe e o que falta

### 0.1 O levantamento completo **não está disponível**

Foi procurado em:

- `/home/caua/.claude/paste-cache/5a64f315abbf5fa7.txt` — contém o texto do
  `/goal` que lista **apenas os títulos dos 26 grupos**. Não contém achados,
  subitens, arquivos, medições nem propostas.
- `/home/caua/.claude/paste-cache/ff675c5039ff7747.txt` — contém apenas o
  **prompt** que pediu a auditoria ("Perform an exhaustive, evidence-based
  performance audit..."). Não contém a resposta da auditoria.
- `/home/caua/.claude/paste-cache/0994d1d74f327828.txt` — contém a instrução de
  planejamento atual.
- Todo o `/home/caua/.claude/projects/...` — a única ocorrência da expressão
  "Animated desktop: excessive..." é o próprio texto do `/goal` desta sessão.
- O checkout principal, o worktree e a raiz do usuário — não existe
  `AUDIT_MASTER.md`, `AUDIT_FINAL_REPORT.md`, `*performance*audit*` nem
  `PERFORMANCE_MASTER_PLAN.md` anterior.

**Conclusão obrigatória para qualquer agente novo:** o documento completo da
auditoria original é material ausente. Os 26 títulos sobreviveram; os subitens
abaixo foram derivados por inspeção do código atual e dos relatórios anteriores,
não recuperados do texto original. Não trate a numeração `Gx.y` como a numeração
da auditoria original.

### 0.2 O que foi lido para produzir este plano

- Código atual do worktree: kernel (`arch/`, `drivers/`, `fs/`, `ipc/`, `lib/`,
  `mm/`, `sys/`, `task/`, `time/`, `test/`) e userspace (`wm/`, `shell/`,
  `lib/`, `apps/files/`).
- Dependências externas somente para leitura: `userspace/.caustic/deps/...`
  (caustic-media, caustic-compact, caustic-crypto) e
  `../Caustic/std/causticos/term.cst`.
- `NIGHT_TASKS.md`, `NIGHT_PROGRESS.md`, `NIGHT_REPORT.md` (todos commitados).
- `git log --stat 19e1629..HEAD` e os diffs dos cinco commits de código.

### 0.3 Relação dos commits existentes

`19e1629..HEAD` tem **oito** commits, não sete. Cinco mudam código; três são
documentação. A instrução fala em "sete"; a diferença é o commit `af1d7e0`, que
foi adicionado depois e só altera `NIGHT_PROGRESS.md`/`NIGHT_REPORT.md`.

| Commit | Conteúdo | Grupo/subitem | Evidência verificada |
|---|---|---|---|
| `f6d5bdd` | perfil do compositor só mede com `PROF=1` | G9.1 | diff e código em `comp_scene.cst`; `NIGHT_REPORT.md` registra 60 linhas `prof:`/15 s com `PROF=1` e 0 com `PROF=0` |
| `eb2001a` | RTC lido no máximo 1×/s | G8.1 | `comp_fx.cst:104-107`; `NIGHT_REPORT.md` registra 18 vs 223 chamadas/20 s |
| `318b22f` | wterm TEXT não chama flush de pixels | G3.1 | `wterm_grid.cst:187-195`; `test-clip-focus.sh` PASS; argumento estático de que `_putpix` retorna cedo em TEXT |
| `4b0358e` | ASCII imprimível = 1 célula sem tabela | G3.2 | `repl.cst:263-272`; `test-clip-focus.sh` e `test-shell-interaction.sh` PASS |
| `e696c56` | shell lê 4096 e apresenta 1×/bloco | G4.1, G18.1 | `shell.cst:418-426`; `test-shell-interaction.sh` PASS |
| `5b57d44` | docs `NIGHT_TASKS/PROGRESS/REPORT` | — | `git show --stat` |
| `be974a5` | docs de medição/reverificação | — | `git show --stat` |
| `af1d7e0` | docs do veredito do Reviewer | — | `git show --stat`; sem código |

**Regra:** `VERIFIED_DONE` só foi atribuído aos cinco commits de código depois de
reler o código atual e a evidência registrada. Nenhum item foi marcado como
resolvido por lembrar do commit.

---

## 1. Regras de execução

Valem para qualquer rodada futura:

1. Trabalhar somente no worktree `.../.agent-night-os`, branch `agent/night-os`.
2. Nunca merge/rebase/push/force-push; nunca alterar `main`.
3. Não criar outra branch sem pedido explícito.
4. Preservar arquivos não rastreados e alterações do usuário.
5. Um job pesado por vez; build com `-j 1` ou `-j 4` no máximo; QEMU TCG é o
   gargalo e não deve rodar em paralelo com build.
6. Não rodar `sudo`; para root, `pkexec`.
7. Não apagar/mover/reorganizar arquivos sem pedido.
8. Para save/config fora do git, `cp -n` para `.bak-antes-<mudança>`.
9. Não usar `--no-verify`, `PRECOMMIT_SKIP` ou qualquer bypass de gate.
10. Não mascarar falha com pipeline: usar `set -o pipefail`, capturar `$?` real e
    validar o artefato/saída esperada. Nunca marcar PASS por status de wrapper.
11. Teste de área gráfica/terminal: exercitar pela UI real (QEMU com teclado,
    mouse e screenshots), não só por script de unidade. Os testes sancionados
    atuais são `test-shell-interaction.sh`, `test-clip-focus.sh` e
    `verify.sh --live-only`.
12. Medição sem A/B não é prova de melhoria. Registrar antes/depois, mesma
    máquina, mesmo perfil, mesmo tempo de execução, e distinguir contagem de
    eventos de estimativa.

### 1.1 Limites de recurso observados

O cgroup da sessão foi verificado antes dos builds anteriores:

- `memory.max = 2684354560` (2.5 GiB)
- `memory.high = 2147483648` (2 GiB)
- `memory.swap.max = max`
- `cpu.max = 100000 100000` (1 CPU)
- `pids.max = max`

Um agente novo deve reconferir o cgroup em que está rodando antes de build/QEMU;
se os limites não estiverem aplicados, reportar e não continuar como se estivessem.
O host tem 15 GB de RAM; builds e QEMU não podem rodar juntos sem necessidade.

---

## 2. Taxonomia de evidência

Cada subitem usa uma destas etiquetas:

- **[MEDIDO]** — número obtido nesta branch ou em relatório anterior verificável,
  com comando e resultado registrados.
- **[CÓDIGO]** — comportamento e custo inferidos do código atual, com arquivo e
  linha; a existência do custo é certa, a magnitude não foi medida.
- **[HIPÓTESE]** — plausível, mas sem medição; a primeira tarefa é medir, não
  implementar.
- **[EXTERNO]** — a correção exigiria alterar um repositório fora deste worktree
  (`../Caustic`, `caustic-media` etc.). Sem autorização explícita, fica BLOCKED.

O plano mantém separado "o que foi medido", "o que foi lido no código" e "o que
ainda precisa ser provado". Nenhum item abaixo afirma ganho percentual sem A/B.

---

## 3. Harness de verificação e benchmark

### 3.1 Comandos existentes, usados e registrados

Estes comandos existem no repositório e foram usados nos relatórios anteriores.
Não são invenção deste plano.

- Build completo:
  `caustic-mk run build -- --profile desktop`
- Build de um alvo:
  `cd userspace && caustic-mk build <alvo> -j 1`
- ISO sem sobrescrever a padrão:
  `bash scripts/mkiso.sh --profile desktop --out build/<nome>.iso`
- Gate live:
  `JOBS=1 bash scripts/verify.sh --live-only --smp 1 --timeout 40 --keep-logs`
- Boot direto headless:
  `timeout -s TERM 30s bash scripts/qemu.sh --no-build --headless --smp 1`
- Interação de shell:
  `KEEP=1 bash scripts/test-shell-interaction.sh`
- Foco/clipboard/wterm:
  `KEEP=1 bash scripts/test-clip-focus.sh`

Observação registrada em `NIGHT_REPORT.md`: alguns scripts apagam/recriam
`build/verify` ou o próprio diretório temporário; em sessões com classificador de
permissão restritivo, isso pode ser recusado. Não contornar: usar o teste
sancionado equivalente ou reportar BLOCKED.

### 3.2 Como medir sem inventar números

Para cada mudança proposta, o ciclo mínimo é:

1. **Baseline**: rodar o workload escolhido 3 vezes, registrar contagem de
   eventos (não só tempo de parede) e mediana/min/max.
2. **Patch mínimo**: uma mudança reversível, sem refatoração lateral.
3. **A/B**: mesmo host, mesmo ISO base, mesmo tempo, mesma quantidade de SMP;
   alternar baseline/patch para reduzir deriva térmica.
4. **Correção**: além do ganho, provar equivalência (pixels, bytes de arquivo,
   saída de terminal, contagem de interrupções etc.).
5. **Regressão**: `verify.sh --live-only` em `smp 1`, e `smp 2`/`smp 4` quando a
   mudança tocar scheduler, memória, TLB, IPC ou fs.
6. **Registro**: comando exato, commit, resultado bruto e conclusão. Se o ganho
   não aparecer, registrar "sem ganho medido" e reverter.

Instrumentação temporária (contadores, marcadores seriais) deve ficar atrás de
uma constante de compilação desligada por padrão, como já acontece com `PROF`.
Não deixar custo de medição no caminho quente.

### 3.3 Oráculos existentes

- **Terminal/shell**: `test-shell-interaction.sh` verifica telas por análise de
  pixels; `test-clip-focus.sh` usa o clipboard como oráculo e abre um wterm real.
- **Boot**: marcadores seriais (`boot: /init.cse launched`, `vfs: mounted /`,
  `ramvol: live root ready`, `comp: wallpaper generated`, `wm: ready`) e ausência
  de `EXCEPTION|panic:|#GP|#PF|FATAL|kernel halted`.
- **Arquivos**: não há, hoje, um teste de integridade de conteúdo de arquivo
  equivalente ao do host. Qualquer mudança em FAT32/VFS precisa criar um teste
  que grave, releia e compare hashes antes de ser considerada verificada.
- **Pixels do compositor**: `test-shell-interaction.sh` cobre o shell; não há
  oráculo geral de framebuffer documentado. Mudanças de composição precisam de um
  harness novo de captura/ comparação, ou de um argumento estático de equivalência
  pixel a pixel quando a captura não for possível.

---

## 4. Grupos e subitens

### G1 — Desktop animado: renderização de tela cheia, passes de memória, escala de wallpaper e redraw desnecessário

#### G1.1 — Wallpaper procedural re-bakado e `damage_all` a cada segundo

1. **Problema/causa.** `wp_anim_tick` re-bakeia o tile procedural 96×54 a cada
   segundo (`wp_generate`) e devolve 1; `comp_fx.tick` então chama
   `dmg.damage_all()`. Um segundo depois, `compose_rect` escala o tile para a tela
   inteira e recompõe todas as janelas. O custo é O(tela) por segundo mesmo quando
   a mudança visual é só de matiz.
2. **Arquivos/funções.** `userspace/wm/comp_wallpaper.cst:112-142`
   (`wp_generate`, `wp_anim_tick`), `:213-300` (`wp_blit`),
   `userspace/wm/comp_fx.cst:108-109` (`damage_all`),
   `userspace/wm/comp_state.cst:188-194` (`wp_gen`, `wp_gen_next`, `wp_row`).
3. **Evidência/confiança.** `[CÓDIGO]` para o fluxo; `[CÓDIGO]` para o custo de
   escala por pixel. O comentário em `wp_blit:220-227` registra "full-screen
   repaint medido 12.4 ms", mas essa medição é do autor do código, não foi
   reproduzida nesta branch. Não há A/B desta sessão.
4. **Benefício/workloads.** Desktop parado com wallpaper procedural; qualquer
   sessão em que o usuário não interage. Se o repaint de 12 ms ocorre 1×/s, o
   ganho é de até ~1% de CPU, mas o pico de 12 ms sem servir input é perceptível.
   Medir antes de afirmar ganho.
5. **Implementação.** Separar "re-bakear o tile" de "redesenhar a tela". Opções:
   (a) manter a fase de matiz e atualizar apenas as colunas cuja cor mudou,
   gerando uma lista de retângulos de dano em vez de `damage_all`; (b) reduzir a
   frequência do re-bake (ex.: 4 s) e manter o parallax; (c) pré-computar a linha
   escalada (`wp_row`) e reutilizá-la entre frames. A opção (a) exige mapear a
   mudança de `hue` por coluna para pixels; a (b) é a mais simples e mensurável,
   mas altera a animação (aceitável? decidir com o usuário). Não chamar helper no
   loop interno (o codegen quebra).
6. **Invariantes/regressões.** O wallpaper continua visível e animado; o parallax
   continua respondendo; o night light continua aplicado; nenhum pixel fica preso
   de um frame anterior. Se o dano for subestimado, aparecem faixas antigas.
   `damage_all` também cobre mudanças de janela; não removê-lo sem substituir por
   dano correto.
7. **Testes.** Existentes: boot visual e `test-shell-interaction.sh` (não cobre
   wallpaper animado). Necessário: teste que boote com wallpaper procedural,
   capture dois frames separados por >1 s e compare a região do desktop; e um
   teste de estresse de 60 s que verifique ausência de faixas e de picos de
   input.
8. **Verificação/benchmark.** Contar chamadas de `wp_generate` e pixels
   compostos por segundo via marcador serial temporário; comparar baseline e
   patch no mesmo boot de 30 s. Para latência de input, medir o intervalo entre
   um evento sintético e o frame que o reflete (harness de input existente).
   Aceitar ganho só se a contagem de pixels/s cair e o frame continuar correto.
9. **Dependências.** Oráculo de framebuffer (G7/§3.3); decisão de produto sobre
   manter animação de matiz.
10. **Risco/complexidade/prioridade.** Risco médio (visual), complexidade média,
    prioridade P2. Não é dos primeiros: exige oráculo visual.
11. **Status.** TODO. Nada foi implementado para este item; `44f63e6` é anterior
    à base e trata da composição do backdrop, não deste re-bake.
12. **Critério de aceite.** Em 30 s de desktop parado, a contagem de pixels
    compostos/s cai mensuravelmente; a comparação de frames não mostra regiões
    obsoletas; `verify.sh` e o teste de interação passam; nenhum `#PF`/panic.

#### G1.2 — Backdrop continua desenhando quando está coberto (detecção só de maximizada)

1. **Problema/causa.** `desk._covered()` retorna 1 apenas se houver janela
   `ROLE_TOPLEVEL` maximizada e visível. O `backdrop.cst` só desenha quando
   `covered == 0`. Uma janela grande, opaca, não maximizada, que cobre 90% do
   desktop, não ativa `covered`; o backdrop continua renderizando o quadro
   inteiro no seu buffer e apresentando. `flush_desk` já recorta a composição para
   as regiões visíveis, mas o trabalho de desenho do backdrop não é recortado.
2. **Arquivos/funções.** `userspace/wm/desk.cst:113-122` (`_covered`),
   `userspace/wm/backdrop/backdrop.cst:193-207` (condição `covered == 0`),
   `userspace/wm/comp_scene.cst:387-421` (`flush_desk`, recorte de visibilidade).
3. **Evidência/confiança.** `[CÓDIGO]`. O recorte de composição existe e foi
   adicionado em `44f63e6` (antes da base); o recorte do *desenho do backdrop*
   não existe. Não há medição de quanto o backdrop custa coberto.
4. **Benefício/workloads.** Sessões com uma janela grande (navegador, terminal
   maximizado manualmente, imagem) sobre o backdrop animado. Se o backdrop é
   caro (cena com muitos elementos), o ganho é proporcional à área coberta.
5. **Implementação.** Enviar ao backdrop, junto de `MSG_STATE/STATE_COVERED`, os
   retângulos visíveis (ou uma lista de oclusão) e fazer o desenho respeitar um
   clip. Alternativa conservadora: calcular a fração coberta; se 100%, parar
   (comportamento atual); se > um limiar (ex.: 95%), pausar e mostrar o último
   quadro, desde que a parte visível não precise animar. Para preservar
   cobertura parcial, o correto é clip por retângulos, não pausar. O protocolo
   WM↔backdrop é interno; verificar se cabe em `MSG_STATE` sem quebrar ABI.
6. **Invariantes/regressões.** A parte visível do backdrop continua animando;
   redimensionar/mover a janela revela conteúdo atualizado, não um quadro velho;
   uma janela com alpha < 256 não conta como cobertura opaca; a barra de tarefas
   não é coberta. Se o clip for errado, aparecem buracos ou desenho fora da
   janela.
7. **Testes.** Existentes: boot com backdrop e testes de interação. Necessário:
   teste com janela opaca não maximizada cobrindo parcialmente o desktop,
   arrastar a janela e verificar que a região revelada tem o quadro atual; teste
   com janela translucent para garantir que o backdrop continua atrás.
8. **Verificação/benchmark.** Contar frames desenhados pelo backdrop e pixels
   desenhados por frame (marcador temporário no backdrop); comparar com a janela
   cobrindo 0%, 50%, 95%. A/B no mesmo cenário. Se o custo do backdrop já for
   baixo, o item vira NOT_APPLICABLE e não deve ser implementado.
9. **Dependências.** Protocolo WM↔backdrop (interno), oráculo visual, G7.1/7.2
   para não duplicar recorte.
10. **Risco/complexidade/prioridade.** Risco médio, complexidade média-alta
    (protocolo + clip), prioridade P2. Medir primeiro.
11. **Status.** TODO. `_covered` por maximizada é o estado atual; nada foi feito
    para cobertura parcial.
12. **Critério de aceite.** Com uma janela opaca cobrindo ≥90% do desktop, o
    número de pixels desenhados pelo backdrop cai proporcionalmente à área
    coberta; ao arrastar, a região revelada está correta; nenhum frame obsoleto;
    testes de interação passam.

#### G1.3 — Parallax dispara `damage_all` e o fundo é repintado por retângulo de dano

1. **Problema/causa.** `wp_parallax()` retorna 1 quando o offset quantizado muda;
   `comp_fx.tick` chama `damage_all()`. Cada `compose_rect` começa com
   `wp.desk_blit()`/`wp.wp_blit()` no clip retangular; com vários retângulos de
   dano no mesmo frame, o fundo é recalculado em cada um (não necessariamente
   pixels disjuntos, mas o trabalho de escala/LUT se repete nas bordas e em
   retângulos sobrepostos). `damage()` não funde retângulos que se tocam; só
   funde sobreposição.
2. **Arquivos/funções.** `userspace/wm/comp_wallpaper.cst:199-209`
   (`wp_parallax`), `userspace/wm/comp_fx.cst:108`,
   `userspace/wm/comp_scene.cst:190-206` (blit do fundo no início de
   `compose_rect`), `userspace/wm/comp_damage.cst:7-50` (`damage`).
3. **Evidência/confiança.** `[CÓDIGO]`. O comentário de `wp_parallax` diz que o
   full-damage ocorre "nas poucas travessias", mas cada travessia ainda custa uma
   tela. Não há contagem de quantas vezes isso ocorre por segundo.
4. **Benefício/workloads.** Movimento contínuo do mouse sobre o desktop com
   parallax. Se o usuário move o mouse em uma diagonal, o offset muda algumas
   vezes por segundo; cada mudança é uma tela. O ganho é reduzir a área
   danificada ao deslocamento real (faixas nas bordas) em vez da tela inteira.
5. **Implementação.** Para parallax, calcular o delta de offset e danificar
   apenas as faixas de pixels que mudam (esquerda/direita/topo/baixo), não a
   tela. Para múltiplos retângulos, manter um "fundo já composto neste frame" ou
   ordenar/fundir retângulos antes de compor; alternativa: compor o fundo uma vez
   em um buffer de frame e copiar os retângulos. Cuidado: janelas com alpha
   precisam do fundo correto por baixo; um cache de fundo por frame é seguro se
   for invalidado quando o offset/gamma muda.
6. **Invariantes/regressões.** O parallax continua suave; não aparecem faixas
   horizontais/verticais; janelas translúcidas continuam vendo o fundo certo;
   night light/gamma continua aplicado. Se o dano for subestimado, ficam bordas
   antigas.
7. **Testes.** Existentes: `test-shell-interaction.sh` (não cobre parallax).
   Necessário: mover o mouse por trajetórias conhecidas e comparar frames;
   teste de janela translúcida sobre o desktop em movimento.
8. **Verificação/benchmark.** Contar pixels de fundo compostos por segundo e
   número de `compose_rect` por frame, com e sem parallax. A/B de 20 s de
   movimento sintético. Medir latência de input durante o movimento.
9. **Dependências.** Oráculo visual; G7.1 (recorte de fundo) e G7.3 (dano).
10. **Risco/complexidade/prioridade.** Risco médio, complexidade média,
    prioridade P2.
11. **Status.** TODO.
12. **Critério de aceite.** Movimento de mouse que muda o offset danifica apenas
    as faixas deslocadas (contagem de pixels cai vs. baseline); frames
    equivalents; sem artefatos; testes passam.

---

### G2 — Scheduler/context switch: varreduras O(n), runqueue, alocações e latência de IPC

#### G2.1 — Criação de thread aloca e insere sob `sched_lock`; `pick_home_cpu` varre todas as CPUs

1. **Problema/causa.** `create_thread` e `create_user_thread_ex` fazem, na mesma
   passada: `kpool_alloc_ensure` para Thread, `vmm.kvmap` de 32 KiB de kstack com
   guarda, `kpool_alloc_ensure` para FPU, `qos.place_vruntime` e inserção na
   runqueue, com `sched_lock` da CPU de destino adquirido em volta de parte
   disso. `pick_home_cpu` varre `n` CPUs para escolher a menos carregada. Em
   `smp 1` o custo é pequeno; em `smp 4` e com muitos spawns (abrir apps) o
   custo aparece.
2. **Arquivos/funções.** `kernel/task/sched.cst:152-239` (`create_thread`),
   `:264-347` (`create_user_thread_ex`), `:1018-1032` (`pick_home_cpu`),
   `:157-159`, `:280-282` (aquisição de lock), `kernel/mm/vmm.cst:755-832`
   (`kvmap`), `kernel/task/thread.cst:74` (`KSTACK_SIZE=32768`).
3. **Evidência/confiança.** `[CÓDIGO]`. Não há medição de latência de spawn nesta
   branch. O comentário de `KSTACK_SIZE` registra que 8 KiB transbordava; 32 KiB
   é decisão de segurança, não medida de custo.
4. **Benefício/workloads.** Abertura de janelas/apps, `spawn` em pipelines,
   `fork/exec` não existe por design, mas spawn é a primitiva. Ganho esperado:
   alguns microssegundos a dezenas de microssegundos por spawn; só vale se medido.
5. **Implementação.** Milestone 1: medir latência de spawn (`spawn_path` até
   `proc_start`) e contagem de alocações por spawn. Milestone 2: mover
   `kpool_alloc_ensure`/FPU para fora do lock, se a ordem de inicialização
   permitir (o thread ainda não está visível). Milestone 3: cachear a CPU menos
   carregada com contador por CPU (`nr_running` já existe) para evitar a varredura
   O(n) em `pick_home_cpu`, atualizando no insert/remove. Milestone 4: stack
   cache por CPU (G24.3), se a medição justificar.
6. **Invariantes/regressões.** Nenhum thread pode ficar visível na runqueue antes
   de ter stack/FPU/aspace completos; a ordem `heap_lock` → `pmm_lock` e
   `sched_lock` → `heap_lock` deve ser preservada (comentários em `heap.cst` e
   `sched.cst`); o cache de CPU não pode escolher CPU offline; `nr_running` não
   pode divergir. Se o lock for solto cedo demais, outro CPU pode tentar agendar
   um thread incompleto.
7. **Testes.** Existentes: `verify.sh` em `smp 1/2/4`, smoke de processos
   (`kernel/test/proc_smoke.cst`), testes de shell que fazem spawn. Necessário:
   stress de N spawns concorrentes em `smp 4`, verificação de stack/FPU/aspace e
   de que todos terminam; medir latência p50/p99.
8. **Verificação/benchmark.** Marcador serial com `time_ns` antes/depois de
   `spawn_path` (ou contador no kernel) por 100 spawns; comparar baseline/patch.
   Contar chamadas de `pick_home_cpu` e CPUs varridas. Não usar tempo de parede de
   TCG como absoluto; usar A/B.
9. **Dependências.** G24 (stacks), G12 (heap), medição de spawn.
10. **Risco/complexidade/prioridade.** Risco alto (concorrência), complexidade
    alta, prioridade P2. Só depois de medir.
11. **Status.** TODO; nada foi alterado no scheduler.
12. **Critério de aceite.** Latência de spawn p99 cai vs. baseline no mesmo
    cenário; `verify.sh` `smp 1/2/4` passa; nenhum thread incompleto observado;
    sem deadlock sob stress.

#### G2.2 — `pick_next`/runqueue e balanceamento varrem bandas/árvores

1. **Problema/causa.** Cada CPU tem runqueues por banda com árvore rubro-negra
   ordenada por deadline; `pick_next` caminha bandas e pega o menor deadline;
   `balance` varre CPUs e, dentro de cada banda, caminha a árvore para achar
   candidatos. `runlist_insert`/`dl_insert` fazem inserção O(log n). O custo é
   proporcional ao número de threads prontos, não ao número de CPUs apenas.
2. **Arquivos/funções.** `kernel/task/runq.cst:184-205` (`runlist_insert/remove`),
   `:234-245` (`dl_insert/remove`), `kernel/task/sched.cst:900-1012`
   (`balance`), `kernel/task/qos.cst` (bandas/promoção).
3. **Evidência/confiança.** `[CÓDIGO]`; não há perfil de `pick_next` nem contador
   de tempo por chamada. O desenho já usa árvore, não lista linear, então a
   hipótese de "O(n) por pick" é parcial: o custo é O(log n) mais a caminhada de
   bandas.
4. **Benefício/workloads.** Muitos threads prontos (build dentro do OS, muitos
   apps, SMP). Ganho incerto; pode ser ruído.
5. **Implementação.** Primeiro medir: contador de chamadas por segundo, tamanho
   médio das bandas, tempo de `pick_next` (amostragem). Se o custo for relevante,
   considerar cache do próximo deadline por banda, ou pular bandas vazias com um
   bitmap de bandas não vazias (se ainda não existir). Não substituir a árvore
   por lista sem prova.
6. **Invariantes/regressões.** Ordem EEVDF/deadline preservada; nenhum thread
   faminto; bandas de admissão (QoS) intactas; preempção e balanceamento não
   podem perder threads.
7. **Testes.** Existentes: `verify.sh smp 1/2/4`, smokes de scheduler. Necessário:
   stress com N threads de bandas diferentes, verificação de vruntime/deadline e
   de que todos progridem; medir latência de wake.
8. **Verificação/benchmark.** Amostrar `pick_next` por 30 s com muitos threads;
   comparar distribuição de latência de wake e throughput. Se não houver ganho
   mensurável, marcar NOT_APPLICABLE.
9. **Dependências.** G2.1, G13.
10. **Risco/complexidade/prioridade.** Risco alto, complexidade alta, prioridade
    P3 (medir primeiro).
11. **Status.** TODO (medição).
12. **Critério de aceite.** Ou existe ganho mensurável de latência/throughput sem
    regressão de justiça, ou o item é encerrado como NOT_APPLICABLE com os
    números que mostram que não é gargalo.

#### G2.3 — Latência de IPC: parking já substituiu polling

1. **Problema/causa.** O grupo pede "IPC latency". O canal já usa parking por
   chave com `poll_seq_read` e cap de 50 ms; o comentário em
   `kernel/ipc/channel.cst:20-30` registra uma comparação: polling de 1 ms custava
   5.385.846 ns por round trip; parking custava 52.000–890.000 ns, dependendo de
   SMP/carga. Ou seja, a melhoria já está no código antes desta branch.
2. **Arquivos/funções.** `kernel/ipc/channel.cst:11-30` (comentário de medição),
   `:220-335` (`chan_read`/`chan_write`), `kernel/task/sched.cst:590` (cap),
   `:736-770` (`poll_park_keys`).
3. **Evidência/confiança.** `[MEDIDO]` pelo autor do código (números no
   comentário), não reproduzido nesta branch. A existência do parking é
   `[CÓDIGO]`.
4. **Benefício/workloads.** Já realizado; não há ganho pendente neste subitem.
5. **Implementação.** Nenhuma. Se o agente quiser, reproduzir a medição para
   confirmar que o parking continua valendo; não reimplementar.
6. **Invariantes/regressões.** Não regredir para polling; keep the cap as safety
   net; wakes por chave não podem ser perdidos.
7. **Testes.** Existentes: smoke de canal (`channel.smoke`, incluindo ring
   growing e deny-grow), testes de shell/pipeline. Necessário: nenhum.
8. **Verificação/benchmark.** Se reproduzir, usar o mesmo round trip e registrar
   smp/carga; não é pré-requisito.
9. **Dependências.** —
10. **Risco/complexidade/prioridade.** N/A.
11. **Status.** VERIFIED_DONE (pré-existente, não por commit desta branch).
12. **Critério de aceite.** Código continua usando parking; smoke de canal passa;
    nenhuma regressão para polling.

---

### G3 — Terminal: operações de pixel, aritmética de grid, largura Unicode e repaint de scroll

#### G3.1 — Flush de pixels em modo TEXT (resolvido)

1. **Problema/causa.** `wterm_grid.show()` chamava `term.flush(t)` mesmo quando
   `t.present_mode == 2` (TEXT), onde não há backbuffer de pixels nem present; o
   flush só percorria o cursor 8×16 com `_putpix` que retorna cedo e marcava a
   célula do cursor, já invalidada por `after()`.
2. **Arquivos/funções.** `userspace/wm/wterm_grid.cst:187-195`.
3. **Evidência/confiança.** `[CÓDIGO]` + `[MEDIDO]` no relatório anterior:
   `test-clip-focus.sh` PASS, com `wterm: ready`, texto digitado, seleção e
   clipboard; argumento estático de que nenhum pixel é escrito em TEXT.
4. **Benefício/workloads.** Digitação e saída em wterm TEXT; elimina trabalho por
   show.
5. **Implementação.** Já feita no commit `318b22f`: `if (t.present_mode != 2) {
   term.flush(t); }`.
6. **Invariantes/regressões.** Cursor e dirty rows continuam corretos via
   `after()`; modo pixel (shell fullscreen) continua chamando flush.
7. **Testes.** `test-clip-focus.sh`; `test-shell-interaction.sh`.
8. **Verificação/benchmark.** N/A para o patch; o ganho não foi medido em
   wall-clock, só a correção e o caminho real.
9. **Dependências.** —
10. **Risco/complexidade/prioridade.** Baixo/baixa; feito.
11. **Status.** VERIFIED_DONE (`318b22f`).
12. **Critério de aceite.** Nenhum `term.flush` em TEXT; testes passam; nenhuma
    regressão de cursor.

#### G3.2 — Largura de caractere: ASCII imprimível sem busca na tabela (resolvido)

1. **Problema/causa.** `_place` chamava `cpw.cp_width` (busca binária em 493
   faixas) para cada caractere, inclusive ASCII imprimível, que é sempre 1.
2. **Arquivos/funções.** `userspace/lib/repl/repl.cst:263-272`.
3. **Evidência/confiança.** `[CÓDIGO]` + `[MEDIDO]` no relatório:
   `test-clip-focus.sh` e `test-shell-interaction.sh` PASS.
4. **Benefício/workloads.** Linha de comando com texto ASCII; cada tecla
   redesenha a linha e recalcula posições.
5. **Implementação.** Já feita no commit `4b0358e`: 0x20..0x7E → 1; resto usa a
   tabela.
6. **Invariantes/regressões.** C1, combining marks, wide chars e quebra de linha
   continuam iguais; `cols < 2` intacto.
7. **Testes.** Os dois testes de interação.
8. **Verificação/benchmark.** N/A; não houve A/B de tempo.
9. **Dependências.** —
10. **Risco/complexidade/prioridade.** Baixo/baixa; feito.
11. **Status.** VERIFIED_DONE (`4b0358e`).
12. **Critério de aceite.** ASCII = 1 sem tabela; não-ASCII igual; testes passam.

#### G3.3 — wterm ainda lê saída do filho em blocos de 256 bytes e chama `show` por leitura

1. **Problema/causa.** `wterm_child.pump_job` usa `[256]u8` e `sys.read(..., 256)`;
   a cada leitura chama `g.show(t)`. O shell já foi corrigido para 4096
   (`e696c56`), mas o wterm não. Em TEXT, o `show` ficou barato (G3.1), porém
   ainda há uma syscall e uma passada de grid por 256 bytes.
2. **Arquivos/funções.** `userspace/wm/wterm_child.cst:151-180`;
   comparação com `userspace/shell/shell.cst:418-426`.
3. **Evidência/confiança.** `[CÓDIGO]`. Não há medição de throughput de saída do
   wterm; o item 5 do relatório anterior mediu apenas o shell.
4. **Benefício/workloads.** `cat` de arquivo grande, `yes`, compilador,
   `htop`/`top` com saída frequente dentro do wterm. Reduz syscalls e passadas de
   grid por bloco.
5. **Implementação.** Espelhar o patch do shell: buffer de 4096, uma leitura por
   passada, `g.show` uma vez por bloco; manter a lógica de `jobs.out_lines`,
   background e `want_size`. O kernel já limita a leitura a 4096
   (`IO_PAGE_BYTES`), então 4096 é o teto natural.
6. **Invariantes/regressões.** Linhas parciais, saída de background, prompt,
   type-ahead e resize não podem mudar; o buffer de 4 KiB é de pilha, que é
   32 KiB (G24); verificar folga.
7. **Testes.** Existentes: `test-shell-interaction.sh` (shell, não wterm);
   `test-clip-focus.sh` (wterm, mas pouco output). Necessário: teste no wterm com
   `cat` de arquivo grande, `yes | head`, saída parcial sem newline e Ctrl+C.
8. **Verificação/benchmark.** Contar syscalls de leitura e chamadas de `show` por
   1 MB de saída, baseline vs. patch; medir tempo até a tela estabilizar. Exigir
   saída idêntica.
9. **Dependências.** Nenhuma; o kernel já garante 4096.
10. **Risco/complexidade/prioridade.** Risco baixo, complexidade baixa,
    prioridade P1 (ganho barato, mensurável).
11. **Status.** TODO.
12. **Critério de aceite.** 1 MB de saída gera ~256× menos leituras e ~256× menos
    `show`; conteúdo idêntico; testes de interação passam; sem stack overflow.

#### G3.4 — Scrollback repinta a tela inteira a cada notch (term externo)

1. **Problema/causa.** `term.scroll_view` chama `_repaint_view`, que preenche o
   fundo e percorre todas as células visíveis, marcando a tela inteira; cada
   notch da roda (3 linhas) custa uma repintura completa. Para scrollback, só as
   linhas deslocadas mudam; o resto é cópia.
2. **Arquivos/funções.** `../Caustic/std/causticos/term.cst:320-360`
   (`_repaint_view`, `scroll_view`), `userspace/wm/wterm.cst:140-145` (roda).
3. **Evidência/confiança.** `[CÓDIGO]`; não medido. O arquivo é do repositório
   `../Caustic`, externo a este worktree.
4. **Benefício/workloads.** Rolar histórico no wterm com muitas linhas; cada
   notch hoje é O(tela).
5. **Implementação.** Fazer scroll por cópia de linhas (ou por dano das linhas que
   entram/saem) em vez de repintar tudo; manter o caminho de resize como repaint
   total. Isso exige alterar `term.cst`, um repositório externo.
6. **Invariantes/regressões.** Conteúdo do histórico, cursor, seleção, cores e
   quebra de linha devem permanecer idênticos; o scroll precisa continuar
   limitado a `hist_count`.
7. **Testes.** Existentes: testes do Caustic para `term` (se houver) e
   `test-clip-focus.sh`. Necessário: teste de scrollback com N linhas, comparação
   de frames antes/depois de um notch.
8. **Verificação/benchmark.** Contar pixels repintados por notch; A/B no mesmo
   terminal. Exigir frames iguais.
9. **Dependências.** Autorização para alterar `../Caustic`; possivelmente
   sincronização com o repositório do compilador.
10. **Risco/complexidade/prioridade.** Risco médio, complexidade média,
    prioridade P3; **BLOCKED** sem autorização.
11. **Status.** BLOCKED (repositório externo).
12. **Critério de aceite.** Se autorizado: um notch repinta apenas as linhas
    afetadas; frames idênticos; testes do term passam. Se não autorizado: manter
    documentado como oportunidade externa.

---

### G4 — Shell fullscreen: presents excessivos, leituras pequenas e batching

#### G4.1 — Shell lia 256 bytes e apresentava a tela por leitura (resolvido)

1. **Problema/causa.** `pump_job` do shell lia 256 bytes por syscall e chamava
   `term.flush`/present por leitura; um produtor rápido pagava uma apresentação
   de tela a cada 256 bytes.
2. **Arquivos/funções.** `userspace/shell/shell.cst:418-426`; `jobs.out_lines`
   com `HELD_LIMIT=16 MiB`.
3. **Evidência/confiança.** `[CÓDIGO]` + `[MEDIDO]`: `test-shell-interaction.sh`
   PASS (pipeline, redirect, linha parcial, Ctrl+C, background, exit/poweroff).
4. **Benefício/workloads.** `cat`, pipelines, saída grande no shell fullscreen.
5. **Implementação.** Já feita em `e696c56`: buffer 4096, uma leitura, um flush
   por bloco.
6. **Invariantes/regressões.** Line buffering e background intactos; leitura
   parcial não perde bytes.
7. **Testes.** `test-shell-interaction.sh`.
8. **Verificação/benchmark.** N/A; não houve A/B de tempo, só correção e teste.
9. **Dependências.** —
10. **Risco/complexidade/prioridade.** Baixo/baixa; feito.
11. **Status.** VERIFIED_DONE (`e696c56`).
12. **Critério de aceite.** 4096 por leitura; um present por bloco; teste passa.

---

### G5 — FAT32: I/O de cluster pequeno, requisições repetidas e coalescing

#### G5.1 — `vfs_read`/`file_read` leem um cluster por vez e copiam byte a byte

1. **Problema/causa.** `vfs_read` percorre a cadeia e chama `cluster_read` para
   cada cluster; `cluster_read` emite um `storage.read_lba` com
   `sectors_per_clus` (pode ser 1 setor de 512 B). `file_read` faz o mesmo. A
   cópia do buffer de scratch para o destino é um loop de bytes. Um arquivo
   grande lido em blocos de 4 KiB paga uma transação de storage por cluster e uma
   cópia byte a byte.
2. **Arquivos/funções.** `kernel/fs/fat32.cst:164-206` (`vfs_read`),
   `kernel/fs/fat32_file.cst:19-65` (`file_read`),
   `kernel/fs/fat32_vol.cst:528-536` (`cluster_read`),
   `kernel/drivers/storage.cst:159-165` (`read_lba`).
3. **Evidência/confiança.** `[CÓDIGO]` para o fluxo e o custo por cluster; não
   há medição de throughput de leitura nesta branch. O comentário de
   `fat32_vol.cst:108-118` mostra que o cache FAT já foi otimizado, mas não o I/O
   de dados.
4. **Benefício/workloads.** Leitura de arquivos grandes (imagens, binários,
   `cat`), boot que carrega `/init.cse` e apps. Ganho depende do tamanho do
   cluster e do storage; medir.
5. **Implementação.** Milestone 1: coalescer clusters fisicamente contíguos. Se
   `fat_read(cluster) == cluster + 1`, o próximo cluster é contíguo; pode-se
   emitir um `read_lba` de `k * sectors_per_clus` setores direto para o destino,
   desde que o destino seja contíguo em memória (é, para `vfs_read` em um buffer
   de syscall). Limitar `k` por tamanho do buffer/IO page. Milestone 2:
   substituir a cópia byte a byte por `memcpy`/palavra. Cuidado: o `cluster_read`
   usa `clus_scratch_virt`, que é um buffer compartilhado; a leitura direta para
   `dst` só é segura se `dst` não for o scratch e se o range for validado.
6. **Invariantes/regressões.** O arquivo lido deve ser byte-idêntico; offsets
   parciais, clusters fragmentados, fim de cadeia e tamanho menor que a cadeia
   continuam iguais; erros de I/O continuam retornando o mesmo código; o
   `hint`/`chain_gen` continua atualizado.
7. **Testes.** Existentes: não há teste de integridade de arquivo documentado.
   Necessário: teste que crie arquivos de tamanhos variados (0, 1, 4095, 4096,
   4097, 1 MiB), com clusters contíguos e fragmentados, grave e releia
   comparando hash; teste de leitura parcial em cada offset; teste em FAT com
   cluster de 512 B e 4 KiB.
8. **Verificação/benchmark.** Medir tempo de leitura de um arquivo de 8 MiB e
   contagem de `read_lba`/bytes copiados, baseline vs. patch, no mesmo disco
   QEMU. Exigir hash idêntico. Não usar cache do host como prova.
9. **Dependências.** G6.2 (memcpy), teste de integridade; storage multi-setor
   (verificar se `read_lba` já aceita `count > 1` e se o driver AHCI/virtio
   implementa).
10. **Risco/complexidade/prioridade.** Risco médio (filesystem), complexidade
    média, prioridade P1 se a medição mostrar I/O por cluster como gargalo.
11. **Status.** TODO.
12. **Critério de aceite.** Throughput de leitura melhora mensuravelmente em
    arquivo grande; contagem de `read_lba` cai; hash e testes de borda passam;
    `verify.sh smp 1/2/4` sem corrupção.

#### G5.2 — Cache FAT de um setor, cursores de cadeia e batch (pré-existente)

1. **Problema/causa.** O grupo fala de "repeated block requests". O código atual
   já tem cache de um setor FAT, `hint_usable`/`hint_set`, `chain_gen` e
   `fat_batch_begin/end` para escrever o setor FAT uma vez por batch. Isso
   resolve boa parte das requisições repetidas.
2. **Arquivos/funções.** `kernel/fs/fat32_vol.cst:106-118` (comentário),
   `:459-500` (`fat_read`/`fat_cache_load`/`fat_cache_writeback`),
   `:600-700` (`hint_*`, `walk_to`), `:500-527` (`fat_batch_*`).
3. **Evidência/confiança.** `[CÓDIGO]`; os comentários descrevem o antes/depois,
   mas não há medição independente nesta branch.
4. **Benefício/workloads.** Já realizado; workloads de escrita/leitura sequencial.
5. **Implementação.** Nenhuma agora. Um cache multi-setor seria um próximo passo,
   mas só com medição que mostre que o cache de 1 setor ainda é gargalo.
6. **Invariantes/regressões.** O cache é a verdade; writeback para todas as
   cópias; batch não pode deixar entrada de diretório apontando para cluster
   ainda marcado livre.
7. **Testes.** Existentes: smoke/mount FAT e testes de arquivo do projeto (se
   houver). Necessário: teste de escrita/leitura com muitos clusters e queda
   simulada entre batch e directory update, se o projeto tiver harness.
8. **Verificação/benchmark.** Contar `read_lba` de FAT por arquivo; se ainda for
   alto, propor cache maior. Caso contrário, NOT_APPLICABLE.
9. **Dependências.** G5.1, G22.
10. **Risco/complexidade/prioridade.** N/A; já feito.
11. **Status.** VERIFIED_DONE (pré-existente, não por commit desta branch).
12. **Critério de aceite.** Código mantém cache/hint/batch; testes de fs passam.

#### G5.3 — `count_free` já lê a FAT em páginas (pré-existente)

1. **Problema/causa.** `count_free` poderia ler um setor por vez; o código atual
   lê `PAGE_SIZE / bytes_per_sector` setores por `read_lba`, reduzindo o mount a
   ~66 leituras em um volume de 34 MB.
2. **Arquivos/funções.** `kernel/fs/fat32_vol.cst:700-735` (`count_free`).
3. **Evidência/confiança.** `[CÓDIGO]`; comentário registra a contagem.
4. **Benefício/workloads.** Já realizado no mount.
5. **Implementação.** Nenhuma.
6. **Invariantes/regressões.** Contagem de clusters livres igual ao FSInfo/FAT;
   leitura não pode passar do fim da FAT.
7. **Testes.** Mount/statfs; comparar `free_clusters` com a contagem do host.
8. **Verificação/benchmark.** N/A.
9. **Dependências.** —
10. **Risco/complexidade/prioridade.** N/A.
11. **Status.** VERIFIED_DONE (pré-existente).
12. **Critério de aceite.** `count_free` continua em páginas; statfs correto.

#### G5.4 — Escrita faz read-modify-write por cluster (hipótese)

1. **Problema/causa.** `file_write_at`/`file_write_chain` leem o cluster antes de
   escrever quando a escrita não cobre o cluster inteiro; para escritas
   sequenciais pequenas, isso pode ser um read + write por cluster, além de
   zeroing de buracos. O código usa `zero_block` e `clus_scratch_virt`; o custo
   depende do padrão de escrita.
2. **Arquivos/funções.** `kernel/fs/fat32_file.cst:81-182` (`file_write_at`,
   `file_write_chain`), `:183-280` (`file_truncate_chain`).
3. **Evidência/confiança.** `[HIPÓTESE]`; não há medição de throughput de escrita
   nem contagem de read-modify-write.
4. **Benefício/workloads.** Gravação de logs/arquivos grandes pelo shell, cópia de
   arquivos, `tee`. Pode ser relevante; medir.
5. **Implementação.** Primeiro medir read/write por cluster. Se confirmado,
   coalescer escritas contíguas no buffer de write-behind (G21) e evitar ler o
   cluster quando a escrita cobre o cluster inteiro ou quando o buffer já contém
   os bytes. Não inventar writeback assíncrono sem tratar erro/ordem.
6. **Invariantes/regressões.** Conteúdo final idêntico; buracos continuam zeros;
   falha de escrita não pode deixar tamanho/entrada inconsistentes; ordem FAT →
   directory entry preservada.
7. **Testes.** Teste de integridade de escrita em offsets aleatórios, comparação
   com host; teste de disco cheio; teste de queda no meio.
8. **Verificação/benchmark.** Medir 8 MiB sequenciais e 4 KiB aleatórios;
   contar read/write de cluster. A/B.
9. **Dependências.** G5.1, G21.
10. **Risco/complexidade/prioridade.** Risco alto, complexidade alta, prioridade
    P3; só com teste de integridade.
11. **Status.** TODO (medição).
12. **Critério de aceite.** Se confirmado: menos I/O por byte escrito, conteúdo
    idêntico, testes de borda e disco cheio passam. Se não: NOT_APPLICABLE.

---

### G6 — Operações de memória do kernel: cópias byte a byte, zeroing e inicialização redundante

#### G6.1 — Zeroing do PMM é byte a byte

1. **Problema/causa.** `alloc_pages` zera `need << PAGE_SHIFT` bytes com um loop
   `ptr[zz] = 0`; `pzero_refill_one` zera 4096 bytes do mesmo jeito. O compilador
   pode ou não transformar isso em stores largos; não há garantia. Em allocs de
   ordem alta (ex.: backbuffer de 4 MiB), são milhões de stores de 1 byte.
2. **Arquivos/funções.** `kernel/mm/pmm.cst:1285-1295` (zero em `alloc_pages`),
   `:1203-1206` (zero em `pzero_refill_one`), `PZERO_CAP=64` em `:1173`.
3. **Evidência/confiança.** `[CÓDIGO]`. O comentário de `pzero_refill_one` e o
   smoke `pzero_smoke` existem, mas não há medição de tempo de zeroing.
4. **Benefício/workloads.** Commit de páginas, criação de processos, backbuffer,
   qualquer `ALLOC_ZERO`. Quanto maior a ordem, maior o ganho.
5. **Implementação.** Introduzir um `memzero`/`memset` em assembly com `rep
   stosb` (ou stores de 8 bytes alinhados + cauda), usando o padrão de shuttle
   para chamar asm. Usar no PMM e nos outros loops de zero. Não chamar função
   Caustic por pixel/byte; o codegen quebra em helpers no loop interno.
6. **Invariantes/regressões.** Todo byte do range deve ser zero; alinhamento e
   tamanho ímpar; não escrever fora do range; `ALLOC_ZERO` continua fora do
   `pmm_lock`; `pzero` mantém contabilidade de `free_total`.
7. **Testes.** Existentes: `pmm.pzero_smoke`, smokes de memória. Necessário:
   teste que aloque ordens 0..MAX, verifique todos os bytes zero (incluindo
   guardas antes/depois) e libere; teste de alinhamento ímpar.
8. **Verificação/benchmark.** Medir tempo de `alloc_pages(ALLOC_ZERO, ordem)` para
   ordens 0, 4, 9, 10, com A/B; contar bytes/s. Exigir zero correto.
9. **Dependências.** Nenhuma; asm/shuttle (gotcha do projeto).
10. **Risco/complexidade/prioridade.** Risco baixo, complexidade baixa,
    prioridade P1.
11. **Status.** TODO.
12. **Critério de aceite.** Zeroing mensuravelmente mais rápido para ordem alta;
    todos os bytes zero; smokes e `verify.sh` passam; sem out-of-bounds.

#### G6.2 — `copy_from_user`/`copy_to_user`, netbuf, FAT e canais copiam byte a byte

1. **Problema/causa.** As cópias de syscall (`copy_from_user`/`copy_to_user`)
   percorrem `n` bytes com um loop; `netbuf.copy/fill/equal/sum16` idem; FAT e
   canais também. Em `read`/`write` de 4 KiB, isso é 4096 iterações por syscall,
   em cada direção.
2. **Arquivos/funções.** `kernel/sys/userspace.cst:117-141`,
   `userspace/lib/netbuf/netbuf.cst:52-108`,
   `kernel/fs/fat32.cst:187-191`, `kernel/fs/fat32_file.cst:47-51`,
   `kernel/ipc/channel.cst:127-163`, `kernel/sys/elf.cst:157-180`,
   `kernel/drivers/e1000.cst:497-501`,
   `kernel/drivers/vnet.cst:111-117`, `kernel/drivers/netdev.cst:288-316`,
   `:330-345`.
3. **Evidência/confiança.** `[CÓDIGO]`. Não há perfil de syscall mostrando quanto
   disso é cópia; a existência do loop é certa.
4. **Benefício/workloads.** Toda syscall de leitura/escrita, rede, IPC e
   filesystem. É o item de maior alcance e menor risco do plano.
5. **Implementação.** Criar utilitários de memória no kernel (`memcpy`, `memset`,
   `memcmp`) com palavras de 8 bytes e cauda; usar em `copy_*_user` depois da
   validação de range (a validação já existe). Para netbuf (userspace), usar
   `std/mem` ou um loop de 8 bytes; cuidado com ponteiros não alinhados. Para os
   rings, copiar em no máximo dois segmentos (até o fim do ring e do início),
   mantendo a semântica de wrap.
6. **Invariantes/regressões.** Cópias exatas mesmo com overlap? `memcpy` não
   promete overlap; os usos atuais não devem ter overlap — verificar. `sum16`
   continua big-endian e com byte ímpar correto; `equal` retorna 0 no primeiro
   diferente; rings preservam ordem e contagem.
7. **Testes.** Existentes: smokes de canal, syscalls, netbuf (se houver).
   Necessário: teste de `copy_from_user` com ranges em fronteira de página e
   tamanhos 0..4096; teste de netbuf com vetores conhecidos e checksum RFC 1071;
   teste de ring com wrap em todas as posições; teste de `read`/`write` de 4 KiB
   comparando bytes.
8. **Verificação/benchmark.** Medir custo de `read`/`write` de 4 KiB e de
   `sum16` de 1500 bytes, baseline vs. patch, em microbenchmark serial. Exigir
   resultados idênticos. Para syscalls, usar contagem de ciclos por chamada se
   houver TSC (G10) ou A/B de tempo.
9. **Dependências.** G6.1 (memops), G10 (medição de ciclos) opcional.
10. **Risco/complexidade/prioridade.** Risco baixo-médio (memória), complexidade
    baixa, prioridade P0/P1. É a primeira otimização a implementar depois do
    harness.
11. **Status.** TODO.
12. **Critério de aceite.** Cópias idênticas em todos os testes; ganho mensurável
    em microbenchmark de 4 KiB; nenhum fault de usuário; `verify.sh smp 1/2/4`.

#### G6.3 — Inicialização redundante de memória que será toda sobrescrita

1. **Problema/causa.** `surface.acquire_fb` aloca o backbuffer com `ALLOC_ZERO`
   e o compositor depois pinta a tela inteira; se o buffer for mostrado antes de
   ser completamente pintado, o zero evita lixo, mas o custo de zerar 4 MiB pode
   ser evitado quando o primeiro frame cobre tudo. O `copy_segment_into_aspace`
   do ELF não é um caso de zero redundante: `mmap_anon` zero-preenche as páginas
   para o BSS, e o loader copia só `filesz`; o zero do restante é necessário.
2. **Arquivos/funções.** `kernel/drivers/surface.cst:89-99`
   (`alloc_pages(ALLOC_ZERO, ...)`), `kernel/mm/pmm.cst:1224-1232` (fast path do
   pool), `kernel/sys/elf.cst:157-180` (para entender por que o ELF fica de
   fora).
3. **Evidência/confiança.** `[HIPÓTESE]`. Não há medição de quanto do zero é
   sobrescrito; o risco de mostrar lixo é real se a trilha de pintura não cobrir
   tudo.
4. **Benefício/workloads.** Boot, criação de janelas, spawn. O backbuffer de 4 MiB
   é o caso grande.
5. **Implementação.** Primeiro provar que o primeiro present do compositor cobre
   o backbuffer inteiro (ou que o surface é sempre pintado antes de aparecer).
   Se sim, alocar sem `ALLOC_ZERO` e documentar a invariante; caso contrário,
   manter. Para ELF, verificar se o loader escreve todos os bytes do segmento
   antes de mapear; não remover zero sem prova.
6. **Invariantes/regressões.** Nenhum pixel não inicializado pode chegar ao
   scanout; nenhum dado de outro processo pode vazar em memória de usuário;
   páginas de BSS continuam zero.
7. **Testes.** Boot e inspeção visual; teste que abra uma janela e capture o
   primeiro frame; teste de ELF com BSS e segmentos parciais; teste de
   vazamento (alocar, liberar, alocar de novo e verificar que não há dados
   antigos visíveis).
8. **Verificação/benchmark.** Medir tempo de aquisição do backbuffer e de spawn;
   A/B. Exigir pixels corretos. Se não houver ganho ou se houver risco de lixo,
   NÃO implementar.
9. **Dependências.** Oráculo de framebuffer; G25.2.
10. **Risco/complexidade/prioridade.** Risco alto (segurança/visual),
    complexidade média, prioridade P3. É uma hipótese, não uma obrigação.
11. **Status.** TODO (medição/prova).
12. **Critério de aceite.** Se implementado: primeiro frame correto, nenhum
    vazamento entre processos, ganho medido. Se não: registrar por que o zero é
    necessário.

---

### G7 — Compositor: overdraw, cobertura opaca e conversão de pixels

#### G7.1 — Fundo repintado sob janelas opacas em dano normal

1. **Problema/causa.** `compose_rect` sempre começa com `desk_blit`/`wp_blit`
   sobre todo o clip, mesmo que uma janela opaca cubra a área; depois pinta a
   janela por cima. O trabalho do fundo é desperdiçado sob a janela. `flush_desk`
   já recorta o fundo animado, mas o caminho de dano normal não.
2. **Arquivos/funções.** `userspace/wm/comp_scene.cst:190-206`
   (`compose_rect`, blit inicial), `:387-421` (`flush_desk`),
   `userspace/wm/comp_scene.cst:196+` (loop de janelas).
3. **Evidência/confiança.** `[CÓDIGO]`. Não há contagem de pixels de fundo
   pintados sob janelas opacas.
4. **Benefício/workloads.** Arrastar/redimensionar uma janela grande, digitar em
   terminal maximizado, qualquer dano dentro de uma janela opaca. O ganho é a
   área da janela opaca que cobre o fundo.
5. **Implementação.** Calcular, para o clip de dano, a união das janelas opacas
   (alpha >= 256) que estão acima do fundo; dividir o clip em retângulos visíveis
   de fundo (como `_vis_cut`) e blitar o fundo só neles. A composição das janelas
   continua back-to-front; para uma janela totalmente coberta por outra opaca
   acima, pular; para cobertura parcial, recortar o desenho (ver G7.2). Tudo
   dentro do clip de dano. Não usar alpha aproximado: só `alpha >= 256`.
6. **Invariantes/regressões.** Pixels finais idênticos ao baseline; janelas
   translúcidas, sombras, cantos chamfrados e cursor continuam corretos; o fundo
   não pode falhar em aparecer onde a janela tem canto transparente. A ordem
   painter's algorithm é preservada.
7. **Testes.** Existentes: `test-shell-interaction.sh` cobre shell, não janelas
   arbitrárias. Necessário: harness de captura de framebuffer e comparação
   byte a byte para cenários: janela opaca sobre fundo, translúcida, duas
   sobrepostas, sombra, canto. Sem esse harness, usar argumento estático e
   inspeção visual, mas não afirmar equivalência total.
8. **Verificação/benchmark.** Contar pixels de fundo compostos por frame, antes e
   depois, no mesmo cenário; comparar hash de frame. A/B de 20 s arrastando uma
   janela. Exigir pixels idênticos.
9. **Dependências.** G7.2, G7.3, oráculo de framebuffer.
10. **Risco/complexidade/prioridade.** Risco médio-alto (visual), complexidade
    média, prioridade P2. É um dos maiores ganhos do compositor, mas exige
    oráculo.
11. **Status.** TODO.
12. **Critério de aceite.** Pixels de fundo sob área opaca caem; frame idêntico
    ao baseline; cenários de transparência/sombra/canto passam; sem lentidão de
    input.

#### G7.2 — Janelas inferiores pintadas mesmo quando uma janela opaca as cobre

1. **Problema/causa.** O loop de `compose_rect` pinta todas as janelas visíveis
   em ordem z, mesmo que uma janela opaca acima cubra uma janela inteira. O
   `draw_shadow` e o `cblit_content` da janela de baixo são desperdiçados.
2. **Arquivos/funções.** `userspace/wm/comp_scene.cst:196-280` (loop z,
   `draw_shadow`, `cfill`, `cblit_content`).
3. **Evidência/confiança.** `[CÓDIGO]`; não medido.
4. **Benefício/workloads.** Muitas janelas sobrepostas, janela maximizada com
   outras atrás, popups. O ganho é o custo de desenhar janelas invisíveis.
5. **Implementação.** Manter uma lista de cobertura opaca acumulada das janelas
   já pintadas (de cima para baixo ou de baixo para cima). Para cada janela,
   antes de pintar, verificar se seu retângulo (incluindo sombra) está
   completamente coberto por uma janela opaca acima; se sim, pular. Para
   cobertura parcial, ou recortar por retângulos (mais complexo) ou só pular o
   caso totalmente coberto (conservador). O clip global atual é um único
   retângulo; recortar uma janela parcialmente exige sub-retângulos e
   reconfigurar o clip por parte.
6. **Invariantes/regressões.** Nenhuma janela visível pode sumir; sombras de
   janelas acima continuam visíveis; transparência não conta como cobertura;
   popups e cantos chamfrados preservados; cursor/taskbar por cima.
7. **Testes.** Mesmos cenários de G7.1, com duas e três janelas sobrepostas,
   redimensionamento e Alt+Tab. Comparação de frame.
8. **Verificação/benchmark.** Contar janelas puladas e pixels de janela pintados;
   A/B. Exigir frame idêntico.
9. **Dependências.** G7.1, oráculo.
10. **Risco/complexidade/prioridade.** Risco alto (visual), complexidade alta,
    prioridade P2/P3.
11. **Status.** TODO.
12. **Critério de aceite.** Janelas totalmente cobertas não são pintadas;
    frame idêntico; cenários de sobreposição passam.

#### G7.3 — Mais de 8 retângulos de dano viram full-screen

1. **Problema/causa.** `damage()` usa `if (s.dmg_n >= 8) { s.dmg_full = 1; }`
   embora `dmg` tenha 32 slots (8×4). Com 9 mudanças disjuntas no mesmo frame
   (cursor + título + taskbar + conteúdo etc.), o compositor recompõe a tela
   inteira, custo muito maior que 9 retângulos.
2. **Arquivos/funções.** `userspace/wm/comp_damage.cst:42`,
   `userspace/wm/comp_state.cst:160-162` (`dmg[32]`).
3. **Evidência/confiança.** `[CÓDIGO]`; não há contagem de quantas vezes o
   full-screen é disparado por frame.
4. **Benefício/workloads.** Digitação rápida, animações, múltiplas janelas,
   cursor. Se o limiar de 8 é atingido com frequência, o ganho é grande.
5. **Implementação.** Primeiro medir a distribuição de `dmg_n` por frame e a
   contagem de `dmg_full`. Se o limiar for o problema, aumentar para 32 e/ou
   fundir retângulos que se tocam para liberar slots; se ainda encher, full-screen
   é aceitável. Cuidado: mais retângulos significa mais chamadas de
   `compose_rect`/`present`; medir o trade-off.
6. **Invariantes/regressões.** Nenhum dano pode ser perdido; a ordem de
   composição não muda; retângulos devem ser recortados à tela; a soma dos
   retângulos pode sobrepor, mas não pode omitir.
7. **Testes.** Teste que gere 9, 16, 32 danos disjuntos e verifique que todos os
   pixels mudaram; teste de frame com cursor + digitação + taskbar.
8. **Verificação/benchmark.** Contar `dmg_full` e pixels compostos por frame;
   A/B. Exigir que todo dano apareça.
9. **Dependências.** Nenhuma; é um dos primeiros itens.
10. **Risco/complexidade/prioridade.** Risco baixo, complexidade baixa,
    prioridade P1.
11. **Status.** TODO.
12. **Critério de aceite.** Em cenário com 9–32 danos, nenhum full-screen
    desnecessário; pixels corretos; contagem de pixels compostos cai.

#### G7.4 — Sombras, chamfrado e texto por célula: overdraw e trabalho por célula

1. **Problema/causa.** Cada janela desenha sombra, borda, título, chamfrado e
   conteúdo; `cblit_text` faz um `cfill` de 8×16 e um `cglyph` por célula, mesmo
   para células cujo fundo é igual ao anterior. O custo é O(células visíveis) por
   recomposição da janela, com muitos fills pequenos.
2. **Arquivos/funções.** `userspace/wm/comp_scene.cst:16-71` (`cblit_text`),
   `:160-188` (`cblit_dec`), `userspace/wm/comp_render.cst:36-79` (`cfill`),
   `:81+` (`cglyph`), `:152-180` (`draw_chamfer`/`draw_shadow`).
3. **Evidência/confiança.** `[HIPÓTESE]` para o custo; `[CÓDIGO]` para o
   comportamento. Não há perfil por primitiva.
4. **Benefício/workloads.** Terminal/texto, janelas com muito texto, decoração.
   Pode ser o maior custo do compositor em cenas de texto.
5. **Implementação.** Medir primeiro com `PROF=1` e, se necessário, contadores por
   primitiva. Otimizações candidatas: (a) fundir runs de células com mesmo bg em
   um `cfill` por linha; (b) pular `cfill` quando o fundo já é a cor do fundo da
   janela (se o clip garante que nada mudou); (c) desenhar glifos só quando
   `ch != espaço` (já feito); (d) para sombras, calcular uma vez por janela e
   reutilizar enquanto geometria não muda. Evitar helper no loop interno.
6. **Invariantes/regressões.** Texto, cursor, seleção, cores e alinhamento
   idênticos; glifos de largura dupla; nenhuma célula com bg errado; sombra com
   alpha correto.
7. **Testes.** Comparação de frame de terminal com texto/conteúdo variado;
   `test-shell-interaction.sh`; teste de seleção/cursor.
8. **Verificação/benchmark.** `PROF=1` já reporta `compose_us` e `kpx`; usar para
   A/B de uma janela de terminal com 80×25 e 200×50. Exigir frame idêntico.
9. **Dependências.** G9 (perfil) já existe.
10. **Risco/complexidade/prioridade.** Risco médio, complexidade média,
    prioridade P2.
11. **Status.** TODO.
12. **Critério de aceite.** `compose_us`/pixel cai em terminal; frame idêntico;
    testes de interação passam.

#### G7.5 — `desk_blit` converte byte a byte mesmo quando dimensões e gamma permitem cópia direta

1. **Problema/causa.** `desk_blit` lê `srow[sx*4]`, `+1`, `+2` e monta um `u32`
   por pixel; quando `dw == sw && dh == sh` e `gam_on == 0`, a fonte já é
   XRGB8888 e poderia ser copiada em palavras (8 bytes por vez) para a linha do
   framebuffer. O loop atual faz 3 loads de byte + shifts + store por pixel.
2. **Arquivos/funções.** `userspace/wm/comp_wallpaper.cst:148-185`.
3. **Evidência/confiança.** `[CÓDIGO]`. O caminho é o mesmo do Round 2 item 1,
   que estava no backlog mas não foi implementado. Não há medição deste caminho.
4. **Benefício/workloads.** Backdrop animado em tela cheia, qualquer frame em que
   o desktop aparece; o `desk_blit` é chamado para cada retângulo visível.
5. **Implementação.** Adicionar um fast path quando `same == 1 && gon == 0`:
   copiar `x1-x0` pixels de `src + yy*dw*4` para `base + yy*pitch`, com loop de
   8 bytes e cauda de 4/1; respeitar `x0` ímpar? `u32` é 4 bytes e o framebuffer
   é 4 Bpp; alinhamento de 8 bytes pode não valer para `x0` ímpar. Fazer loop de
   `u64` só quando ambos os ponteiros são 8-alinhados; senão `u32`. Quando
   `same == 0`, manter o caminho com escala. Quando `gon == 1`, manter LUT por
   pixel; talvez vetorizar depois, mas não neste item.
6. **Invariantes/regressões.** Pixels idênticos, inclusive dimensões ímpares,
   `x0/x1` recortados e pitch maior que a largura; não ler além de `dw*dh*4`;
   não escrever além de `x1`; gamma desligado é o único caminho rápido.
7. **Testes.** Comparação de frame com backdrop 1:1 e gamma off; testar larguras
   ímpares, `x0` ímpar, `x1` no limite, pitch > width; testar gamma on para
   garantir que o caminho lento continua.
8. **Verificação/benchmark.** Medir tempo/pixels de `desk_blit` em 800×600 e
   1920×1080; A/B. Exigir frame idêntico byte a byte.
9. **Dependências.** Oráculo de framebuffer; G7.1 pode reduzir a área.
10. **Risco/complexidade/prioridade.** Risco baixo, complexidade baixa,
    prioridade P1 (item explícito do backlog do Round 2).
11. **Status.** TODO.
12. **Critério de aceite.** Caminho 1:1 sem gamma copia em palavras; frame
    idêntico em todas as dimensões testadas; ganho mensurável no blit.

#### G7.6 — `flush_desk` limita a 64 peças e deixa retângulos inteiros quando estoura

1. **Problema/causa.** `_vis_cut` retorna cedo quando `n + 4 > 64`, deixando o
   retângulo original inteiro; com muitas janelas opacas, o recorte desiste e o
   fundo é composto sob áreas cobertas. `vis` tem 256 slots, mas o limite efetivo
   é 64.
2. **Arquivos/funções.** `userspace/wm/comp_scene.cst:360-385`
   (`_vis_cut`), `userspace/wm/comp_state.cst:273` (`vis[256]`).
3. **Evidência/confiança.** `[CÓDIGO]`; não há medição de quantas peças um
   desktop típico gera.
4. **Benefício/workloads.** Muitas janelas opacas sobre o backdrop animado.
5. **Implementação.** Aumentar o limite para 256 (ou o que a array comporta) e
   medir; se estourar, usar uma lista de oclusão mais eficiente (varredura por
   linhas/colunas) em vez de subdividir retângulos. O limite atual é uma válvula
   de escape; não removê-lo sem garantir que a array não transborda.
6. **Invariantes/regressões.** Nenhum retângulo pode sair de `vis`; a soma das
   peças deve cobrir a área visível sem sobreposição (ou com sobreposição
   permitida, mas sem omissão); a barra de tarefas continua excluída.
7. **Testes.** Cenário com 10–20 janelas opacas; comparar área composta e frame;
   teste de limite com 64 peças.
8. **Verificação/benchmark.** Contar peças e pixels de fundo; A/B. Se o limite
   nunca é atingido, NOT_APPLICABLE.
9. **Dependências.** G7.1/G7.2.
10. **Risco/complexidade/prioridade.** Risco baixo, complexidade baixa,
    prioridade P3.
11. **Status.** TODO.
12. **Critério de aceite.** Com muitas janelas, o recorte não desiste antes de
    256 peças; pixels corretos; sem overflow.

---

### G8 — RTC: consultas redundantes ao relógio de hardware

#### G8.1 — Leitura do RTC a cada frame para o night light (resolvido)

1. **Problema/causa.** `gamma_for_time()` lia o RTC em cada tick do compositor
   (até dezenas de vezes por segundo) para decidir a temperatura de cor, embora
   a decisão mude apenas quando a hora local muda.
2. **Arquivos/funções.** `userspace/wm/comp_fx.cst:104-107` (`tick`),
   `userspace/wm/comp_state.cst:182` (`gam_next`), `:178-180`.
3. **Evidência/confiança.** `[MEDIDO]`: 18 chamadas/20 s com o patch vs. 223
   chamadas/20 s antes, no mesmo boot TCG de 20 s (`NIGHT_REPORT.md`).
4. **Benefício/workloads.** Desktop parado; qualquer frame do compositor.
5. **Implementação.** Já feita em `eb2001a`: `tick` só chama `gamma_for_time`
   quando `now >= gam_next`, e reagenda `+1 s`; `reload_timezone` zera
   `gam_next`.
6. **Invariantes/regressões.** A hora local continua decidindo a temperatura;
   mudança de timezone aplica no próximo tick; falha do RTC tenta de novo em 1 s.
7. **Testes.** Boot live; comparação de cor em hora simulada, se houver harness.
8. **Verificação/benchmark.** Contador de chamadas ao RTC via marcador serial
   temporário (feito); A/B.
9. **Dependências.** —
10. **Risco/complexidade/prioridade.** Baixo/baixa; feito.
11. **Status.** VERIFIED_DONE (`eb2001a`).
12. **Critério de aceite.** ≤1 leitura/s em regime; mudança de hora/timezone
    correta; sem regressão visual.

---

### G9 — Profiling: syscalls de tempo quando a instrumentação está desligada

#### G9.1 — `time_ns()` por retângulo mesmo com `PROF=0` (resolvido)

1. **Problema/causa.** `_prof_rect` chamava `sys.time_ns()` duas vezes por
   retângulo e atualizava contadores mesmo quando `PROF=0`, alimentando um
   relatório que não seria impresso.
2. **Arquivos/funções.** `userspace/wm/comp_scene.cst:318-337` (`_prof_rect`),
   `userspace/wm/comp_state.cst:212` (`PROF`), `userspace/wm/compositor.cst`
   (relatório).
3. **Evidência/confiança.** `[MEDIDO]`: build real com `PROF=1` emitiu 60 linhas
   `prof:`/15 s; o build final com `PROF=0` emitiu 0 (`NIGHT_REPORT.md`).
4. **Benefício/workloads.** Todo frame normal (sem profiling).
5. **Implementação.** Já feita em `f6d5bdd`: timestamps e contadores dentro de
   `if (s.PROF == 1)`; `flush_damage` também.
6. **Invariantes/regressões.** Com `PROF=1`, os valores e a ordem são os mesmos;
   `compose_rect`/`present` continuam uma vez por retângulo.
7. **Testes.** Boot com `PROF=1` e `PROF=0`; conferir linhas.
8. **Verificação/benchmark.** Contagem de linhas (feita). Não há A/B de tempo,
   mas a remoção de duas syscalls por retângulo é estática.
9. **Dependências.** —
10. **Risco/complexidade/prioridade.** Baixo/baixa; feito.
11. **Status.** VERIFIED_DONE (`f6d5bdd`).
12. **Critério de aceite.** `PROF=0` não chama `time_ns` no caminho de compose;
    `PROF=1` reporta; sem mudança visual.

---

### G10 — Clocksource: custo de MMIO do HPET, calibração de TSC e conversão de tempo

#### G10.1 — `current_time_ns` faz 3 leituras MMIO do HPET por chamada; TSC não é clocksource

1. **Problema/causa.** `timer.current_time_ns()` chama `hpet.current_ns()`, que
   chama `read_counter()`: para HPET de 64 bits, lê o high, o low e o high de
   novo (3 acessos MMIO), com retry se o high mudou. Há 139 call sites no kernel,
   incluindo polling de AHCI, HDA, e1000, vnet, scheduler/profiler. O TSC é usado
   só para entropia (`random_rdtsc_into`), não como relógio monotônico.
2. **Arquivos/funções.** `kernel/time/timer.cst:37-41` (`current_time_ns`),
   `kernel/time/hpet.cst:83-99` (`read_counter`), `:120-126` (`ticks_to_ns`),
   `kernel/lib/random.cst:47-48` e `kernel/random_asm.s:68-74` (TSC).
3. **Evidência/confiança.** `[CÓDIGO]` para o custo de 3 MMIO por chamada;
   `[CÓDIGO]` para os 139 call sites (contagem por `rg`). Não há medição de
   quanto o HPET custa por leitura nesta máquina.
4. **Benefício/workloads.** Polling de drivers, scheduler, profiling, qualquer
   espera com deadline. Se cada leitura custa ~100 ns, 139 sites e loops de poll
   podem somar; medir primeiro.
5. **Implementação.** Milestone 1: calibrar o TSC contra o HPET no boot e
   detectar `CPUID.80000007H:EDX[8]` (invariant TSC) e `CPUID.80000001H:EDX[27]`
   (rdtscp); registrar a frequência. Milestone 2: usar `RDTSC`/`RDTSCP` para
   `current_time_ns` quando invariant TSC estiver disponível, com fallback HPET;
   manter uma âncora (`tsc_base`, `ns_base`) e tratar wrap de 64 bits. Milestone
   3: nos loops de poll muito curtos (AHCI/HDA), usar `RDTSC` local se o custo do
   HPET for confirmado. Não usar TSC em CPUs sem invariância; não assumir que
   todos os CPUs estão sincronizados sem checar.
6. **Invariantes/regressões.** O relógio continua monotônico entre CPUs e entre
   sleeps; deadlines não podem disparar cedo; `current_time_ns` não pode voltar
   no tempo; o fallback HPET/PM timer/tick continua funcionando; `sleep_for_ns`
   e `poll_park_keys` usam a mesma base. Se o TSC derivar, o sistema perde
   deadlines e pode travar.
7. **Testes.** Teste de monotonicidade em `smp 1/2/4` por 60 s; comparar
   `current_time_ns` com HPET em intervalos; teste de `sleep_for_ns` (acordar
   cedo demais é falha); boot em TCG e KVM. Existentes: smokes de timer/HPET, se
   houver.
8. **Verificação/benchmark.** Medir o custo de 1 milhão de `current_time_ns`
   antes/depois (com interrupções, em `smp 1`), e o tempo de um poll de AHCI/HDA
   com deadline. A/B. Exigir monotonicidade e deadlines corretos.
9. **Dependências.** G10.3 (conversão), CPUID, calibração; G13 (poll).
10. **Risco/complexidade/prioridade.** Risco alto (relógio), complexidade alta,
    prioridade P2. Medir o custo do HPET antes de implementar.
11. **Status.** TODO.
12. **Critério de aceite.** Custo de leitura cai mensuravelmente; relógio
    monotônico e deadlines corretos em `smp 1/2/4`; fallback funciona; nenhum
    boot trava.

#### G10.2 — `busy_wait_ns` do HPET gira na CPU (boot)

1. **Problema/causa.** `hpet.busy_wait_ns` faz um loop lendo o contador até o
   alvo; é usado na calibração inicial do LAPIC/PIT, antes de o scheduler estar
   pronto.
2. **Arquivos/funções.** `kernel/time/hpet.cst:144-153`.
3. **Evidência/confiança.** `[CÓDIGO]`; é boot-only.
4. **Benefício/workloads.** Nenhum em runtime; o tempo de boot é dominado por
   outras etapas.
5. **Implementação.** Nenhuma. Não trocar por sleep antes do scheduler.
6. **Invariantes/regressões.** A calibração precisa de um atraso real; usar sleep
   antes do scheduler não é possível.
7. **Testes.** Boot.
8. **Verificação/benchmark.** N/A.
9. **Dependências.** —
10. **Risco/complexidade/prioridade.** N/A.
11. **Status.** NOT_APPLICABLE.
12. **Critério de aceite.** Continua funcionando no boot.

#### G10.3 — Conversão `ticks_to_ns`/`ns_to_ticks` usa divisões e multiplicação dividida

1. **Problema/causa.** `ticks_to_ns` faz `ticks / 1_000_000` e
   `(r * period_fs) / 1_000_000`; `ns_to_ticks` faz o inverso. São divisões de
   64 bits por chamada, e `current_time_ns` é chamado em loops de poll. O código
   já evita overflow com a decomposição, mas o custo da divisão permanece.
2. **Arquivos/funções.** `kernel/time/hpet.cst:120-138`.
3. **Evidência/confiança.** `[HIPÓTESE]`; não há medição de custo por conversão.
4. **Benefício/workloads.** Se o HPET for mantido como clocksource, cada leitura
   paga divisão; se o TSC for adotado, a conversão muda.
5. **Implementação.** Medir primeiro. Se relevante, usar multiplicação por
   recíproco (fixed-point) para `period_fs / 1e6`, com arredondamento
   documentado; ou adotar TSC (G10.1), que tem conversão mais simples. Não
   trocar divisão por shift sem provar que o divisor é potência de dois.
6. **Invariantes/regressões.** Precisão de ns dentro do erro aceitável; sem
   overflow em uptime longo; monotonicidade.
7. **Testes.** Comparar conversão com a fórmula atual em faixas de ticks
   (incluindo wrap) por 1e6 amostras; testar uptime simulado.
8. **Verificação/benchmark.** Microbenchmark de 1e6 conversões; A/B; erro máximo
   vs. fórmula atual.
9. **Dependências.** G10.1.
10. **Risco/complexidade/prioridade.** Risco médio, complexidade média,
    prioridade P3 (só se G10.1 não resolver).
11. **Status.** TODO (medição).
12. **Critério de aceite.** Conversão mais rápida com erro ≤1 ns (ou o erro
    documentado) e sem overflow.

---

### G11 — Tradução de memória: flushes de TLB, páginas globais e PCID

#### G11.1 — PCID não é usado; cada troca de CR3 derruba entradas não globais

1. **Problema/causa.** O comentário de `tlb.cst:26-28` diz explicitamente que,
   sem PCIDs, um load de CR3 derruba todas as entradas não globais; por isso um
   CPU que trocou de address space não mantém traduções do anterior. Não há
   habilitação de `CR4.PCIDE` nem alocação de ASID no código atual. Cada troca
   de processo paga um TLB cheio e os shootdowns precisam considerar todos os
   CPUs que já rodaram o aspace.
2. **Arquivos/funções.** `kernel/task/tlb.cst:24-32` (comentário),
   `kernel/mm/vmm.cst:138-163` (`write_cr3`, `cr3_load_if_different`),
   `kernel/task/sched.cst` (troca de contexto).
3. **Evidência/confiança.** `[CÓDIGO]`; não há medição de custo de troca de
   contexto nem de TLB miss.
4. **Benefício/workloads.** Muitos processos/context switches (shell, WM,
   apps), SMP. PCID pode reduzir o custo de troca e de shootdown, mas também
   complica a invalidação.
5. **Implementação.** Milestone 1: detectar PCID via CPUID e habilitar
   `CR4.PCIDE`; reservar 12 bits de ASID por address space (reuso com geração).
   Milestone 2: codificar o PCID no CR3 e usar `INVPCID` para invalidar um ASID;
   manter o caminho sem PCID como fallback. Milestone 3: adaptar
   `tlb_shootdown` para mirar o ASID certo e não o mundo inteiro. É uma mudança
   de arquitetura de TLB; não fazer em uma tacada.
6. **Invariantes/regressões.** Nenhuma tradução obsoleta pode sobreviver a um
   unmap; um frame liberado não pode ser reutilizado enquanto outro CPU o
   traduz; ASIDs não podem colidir; o kernel continua funcionando em CPUs sem
   PCID; `invlpg`/shootdown continuam corretos para mappings de kernel.
7. **Testes.** Stress de spawn/exit/mmap/unmap em `smp 1/2/4`; teste de
   shootdown com página reutilizada imediatamente; `verify.sh` 20× em cada SMP;
   teste de ASID reuso. Existentes: smokes de VMM/TLB.
8. **Verificação/benchmark.** Medir custo de context switch e de
   `tlb_shootdown`; contar `invlpg`/flushes por operação; A/B. Exigir ausência
   de stale translation sob stress.
9. **Dependências.** G11.2, G11.3, CPUID, testes de TLB; talvez G20.
10. **Risco/complexidade/prioridade.** Risco muito alto, complexidade muito
    alta, prioridade P4. Só depois de todos os itens de baixo risco.
11. **Status.** TODO (arquitetural; não iniciar sem harness de stress).
12. **Critério de aceite.** Ganho mensurável em context switch/shootdown; zero
    stale translations em stress; fallback sem PCID; `verify.sh` passa.

#### G11.2 — Páginas de kernel não usam `PTE_GLOBAL`

1. **Problema/causa.** `PTE_GLOBAL` está definido em `vmm.cst:23`, mas não é
   aplicado aos mappings de kernel; com isso, cada carga de CR3 (troca de
   processo) pode derrubar também as traduções de kernel, que são as mesmas em
   todos os address spaces.
2. **Arquivos/funções.** `kernel/mm/vmm.cst:23` (`PTE_GLOBAL`), `:317-355`
   (`vmm_map_page`), `:611-640` (PAT/CR4), `kernel/task/tlb.cst:18-32`.
3. **Evidência/confiança.** `[CÓDIGO]`: a constante existe, mas não há uso.
4. **Benefício/workloads.** Todo context switch e toda syscall que troca CR3;
   quanto maior o working set de kernel, maior o custo de reencher o TLB.
5. **Implementação.** Marcar com `PTE_GLOBAL` os mappings de kernel (HHDM,
   kernel text/data, MMIO, stacks de kernel) e habilitar `CR4.PGE`. Ajustar o
   shootdown: entradas globais não são derrubadas por CR3, então
   `invlpg`/`INVPCID` precisa ser usado para alterações de mapping de kernel
   (o código já faz `invlpg` em `vmm_unmap_page` e shootdown por endereço).
6. **Invariantes/regressões.** Um unmap de kernel precisa invalidar a entrada
   global em todos os CPUs; não pode haver stale translation; `CR4.PGE` não pode
   ser desligado com entradas globais vivas (isso as invalida); o caminho de
   `cr3_load_if_different` continua correto.
7. **Testes.** Stress de map/unmap de kernel (`kvmap`/`kvunmap`), TLB shootdown,
   `verify.sh smp 1/2/4`; teste que altere um mapping global e verifique
   imediatamente em outro CPU.
8. **Verificação/benchmark.** Medir custo de context switch e de syscall após
   marcar global; A/B; contar flushes. Exigir ausência de stale.
9. **Dependências.** G11.1 (se PCID), G11.3; testes de TLB.
10. **Risco/complexidade/prioridade.** Risco alto, complexidade média,
    prioridade P3.
11. **Status.** TODO.
12. **Critério de aceite.** Entradas de kernel globais; shootdown correto;
    ganho de context switch; nenhum stale sob stress.

#### G11.3 — `vmm_map_range` mapeia página a página e `flush_tlb_range` invalida página a página

1. **Problema/causa.** `vmm_map_range` chama `vmm_map_page` num loop, e cada
   chamada faz o walk e escreve um PTE; `flush_tlb_range` faz `invlpg` por
   página até 32, depois flush total. Para segmentos de 1024 páginas, são 1024
   walks e 1024 `invlpg`; o custo aparece em spawn/mmap de segmentos grandes.
2. **Arquivos/funções.** `kernel/mm/vmm.cst:408-427` (`vmm_map_range`),
   `:165-170` (`flush_tlb_range`), `kernel/task/tlb.cst:45-66`
   (`TLB_INVLPG_MAX=32`).
3. **Evidência/confiança.** `[CÓDIGO]`; não há medição de tempo de mmap/spawn.
4. **Benefício/workloads.** Spawn de apps com segmentos grandes, backbuffer,
   mmap de imagens, `kvmap`.
5. **Implementação.** Milestone 1: reutilizar a página de tabela já caminhada
   entre páginas consecutivas (o `ensure_table` pode ser hoisted por range).
   Milestone 2: se o range for grande e alinhado, usar páginas de 2 MiB (G20).
   Milestone 3: para flush, usar `INVLPG` em lote ou flush total quando o range
   for grande (já existe o limiar 32); medir o ponto de troca.
6. **Invariantes/regressões.** Todas as páginas mapeadas com os mesmos flags;
   rollback em falha; tabelas vazias podem ficar; `flush_tlb_range` cobre
   exatamente o range; nenhuma página fica com tradução antiga.
7. **Testes.** Teste de `map_range` com 1, 31, 32, 33, 1024 páginas; verificar
   `virt_to_phys_walk` de cada página; teste de falha no meio e rollback; stress
   SMP.
8. **Verificação/benchmark.** Medir tempo de `vmm_map_range(1024)` e de
   `flush_tlb_range`; A/B; contar `invlpg`. Exigir mapeamento correto.
9. **Dependências.** G20 para 2 MiB; G11.1/11.2 para flush.
10. **Risco/complexidade/prioridade.** Risco médio, complexidade média,
    prioridade P3.
11. **Status.** TODO.
12. **Critério de aceite.** Mapeamento de 1024 páginas mensuravelmente mais
    rápido; todas as traduções corretas; rollback/smp stress passam.

---

### G12 — Heap do kernel: lock global, overhead de alocação e alocações do scheduler

#### G12.1 — `heap_lock` global serializa todos os `kmalloc/kfree/kpool`

1. **Problema/causa.** Bins, kpools, large extents e o registro de pools são
   protegidos por um único `TicketLock` global, adquirido com IRQs desligadas.
   Duas CPUs alocando de size classes diferentes disputam o mesmo lock; o
   scheduler aloca Thread/FPU/kstack em spawn, e o caminho de I/O aloca
   requisições. O comentário em `heap.cst:27-33` registra que o lock global foi
   necessário para corrigir corrupção em smp≥2.
2. **Arquivos/funções.** `kernel/mm/heap.cst:27-33` (`heap_lock`),
   `:338-393` (`bins_alloc`, grow fora do lock),
   `:400-436` (`bins_free`), `:479-520` (`large_insert`),
   `kernel/task/sched.cst:167`, `:267`, `:301` (alocações de spawn).
3. **Evidência/confiança.** `[CÓDIGO]`; não há medição de contenção (tempo de
   espera no lock) nem de alocações/s.
4. **Benefício/workloads.** SMP com spawn, I/O, rede, compositor. Em `smp 1` o
   lock é barato; o ganho é em `smp 2/4`.
5. **Implementação.** Milestone 1: instrumentar `heap_lock` (tempo de espera,
   tentativas, alocações/s) atrás de flag. Milestone 2: se a contenção for real,
   introduzir magazines por CPU (cache de blocos livres por size class, com
   transferência em lote para o bins global), mantendo o bins como fallback.
   Milestone 3: kpools por CPU para Thread/FPU, se o spawn for o hotspot.
   Não remover o lock global sem substituir a proteção.
6. **Invariantes/regressões.** Nenhum bloco pode ser entregue a duas CPUs;
   freelist/bitmap consistentes; IRQ-safe; ordem `sched_lock` → `heap_lock` →
   `pmm_lock` preservada; `kfree` de bloco de outra CPU funciona; sem deadlock
   por magazine.
7. **Testes.** Stress de `kmalloc/kfree` concorrente em `smp 1/2/4` com size
   classes variadas; teste de double-free/poison; smoke de heap; `verify.sh`.
8. **Verificação/benchmark.** Medir alocações/s e espera no lock em `smp 4`,
   baseline vs. patch; A/B. Exigir ausência de corrupção e ganho.
9. **Dependências.** G12.2, G2.1; instrumentação.
10. **Risco/complexidade/prioridade.** Risco muito alto, complexidade alta,
    prioridade P3/P4. Só com stress e medição.
11. **Status.** TODO.
12. **Critério de aceite.** Contenção/tempo de alocação cai em `smp 4`;
    zero corrupção/double-free em stress; `verify.sh` passa.

#### G12.2 — Grow de slab acontece fora do lock (pré-existente)

1. **Problema/causa.** `bins_alloc` solta `heap_lock` durante a criação de um
   chunk de slab e revalida o bin ao voltar, para não fazer O(slots) com IRQs
   desligadas e o lock global preso.
2. **Arquivos/funções.** `kernel/mm/heap.cst:331-393` (comentário e código).
3. **Evidência/confiança.** `[CÓDIGO]`.
4. **Benefício/workloads.** Já realizado para grows.
5. **Implementação.** Nenhuma.
6. **Invariantes/regressões.** O bin pode ter mudado durante o unlock; o código
   relê `slab_head`; o chunk novo é linkado corretamente.
7. **Testes.** Smoke de bins/grow; stress SMP.
8. **Verificação/benchmark.** N/A.
9. **Dependências.** —
10. **Risco/complexidade/prioridade.** N/A.
11. **Status.** VERIFIED_DONE (pré-existente).
12. **Critério de aceite.** Grow continua fora do lock; smokes passam.

#### G12.3 — Busca linear em `large_extents`

1. **Problema/causa.** Alocações >4096 são registradas numa cadeia de blocos e
   removidas por busca linear; o conjunto vivo é pequeno, então o custo é baixo.
2. **Arquivos/funções.** `kernel/mm/heap.cst:438-520`.
3. **Evidência/confiança.** `[CÓDIGO]`; o comentário diz "live large set is
   tiny".
4. **Benefício/workloads.** Poucos; provavelmente não é gargalo.
5. **Implementação.** Nenhuma sem medição; se o conjunto crescer, usar hash por
   vaddr.
6. **Invariantes/regressões.** Inserção/remoção corretas; sem vazamento.
7. **Testes.** Smoke de large alloc/free.
8. **Verificação/benchmark.** Contar entradas vivas e tempo de busca; se < ruído,
   NOT_APPLICABLE.
9. **Dependências.** —
10. **Risco/complexidade/prioridade.** N/A.
11. **Status.** NOT_APPLICABLE (conjunto pequeno; reavaliar se crescer).
12. **Critério de aceite.** Nenhuma regressão; se crescer, medir e documentar.

---

### G13 — Timing do scheduler: precisão de poll/sleep e deadlines de wake

#### G13.1 — Cap de 50 ms do poll parking

1. **Problema/causa.** `poll_park_keys` usa `now + POLL_PARK_CAP_NS` (50 ms)
   como deadline máximo, para não pendurar um poller cuja chave nunca for
   acordada. Em um poller ocioso, isso gera um wake a cada 50 ms mesmo sem
   evento, custando CPU. O comentário em `sched.cst:580-589` registra que o
   polling antigo de 1 ms custava 24% de um core e que o parking resolveu; o cap
   é rede de segurança.
2. **Arquivos/funções.** `kernel/task/sched.cst:580-590`, `:736-770`
   (`poll_park_keys`), `:515-545` (`tick_wake`).
3. **Evidência/confiança.** `[CÓDIGO]` + `[MEDIDO]` no comentário (24% → redução
   de 4×). Não há medição do custo residual do cap nesta branch.
4. **Benefício/workloads.** Desktop parado, polls sem eventos (WM, backdrop).
   Se o cap faz 20 wakes/s por poller, ainda há custo.
5. **Implementação.** Medir o número de wakes por cap e o custo de CPU ocioso.
   Se relevante, aumentar o cap (ex.: 100–250 ms) ou usar um deadline adaptativo
   quando a chave tem um waker confiável; manter um cap para liveness. Não
   remover o cap.
6. **Invariantes/regressões.** Um poller não pode dormir para sempre se a chave
   nunca chegar; eventos continuam acordando imediatamente; latência de input
   não piora; `poll_seq_read` continua fechando a janela de lost wakeup.
7. **Testes.** Medir CPU ocioso e latência de eventos com cap atual e alternativo;
   teste de poller cuja chave nunca é sinalizada (deve acordar no cap).
8. **Verificação/benchmark.** Contar wakes/s e CPU% em desktop parado por 60 s;
   A/B; medir latência de um evento sintético. Exigir não aumentar latência.
9. **Dependências.** G2.3 (parking), G13.2.
10. **Risco/complexidade/prioridade.** Risco médio, complexidade baixa,
    prioridade P2 (medir primeiro).
11. **Status.** TODO (medição).
12. **Critério de aceite.** Se o cap for gargalo, CPU ocioso cai sem aumentar
    latência de evento; poller sem waker ainda acorda; testes passam.

#### G13.2 — Lista de sleepers e mínimo por CPU (pré-existente)

1. **Problema/causa.** `on_timer_tick` varria todos os threads para achar
   deadlines; agora há lista `tsleep_heads` e `tsleep_min` por CPU, e CPUs sem
   sleepers pulam a varredura.
2. **Arquivos/funções.** `kernel/task/sched.cst:391-545`.
3. **Evidência/confiança.** `[CÓDIGO]`; comentário descreve a otimização.
4. **Benefício/workloads.** Já realizado no tick.
5. **Implementação.** Nenhuma.
6. **Invariantes/regressões.** A lista e o mínimo são atualizados em add/remove;
   `next_min` é recalculado quando o mínimo acorda; sem wake perdido.
7. **Testes.** Smokes de sleep/poll; stress de timers.
8. **Verificação/benchmark.** N/A.
9. **Dependências.** —
10. **Risco/complexidade/prioridade.** N/A.
11. **Status.** VERIFIED_DONE (pré-existente).
12. **Critério de aceite.** Código mantém lista/mínimo; smokes passam.

#### G13.3 — `tick_wake` só trabalha quando há deadline vencido (pré-existente)

1. **Problema/causa.** O tick chama `tick_wake`; se `tsleep_min[cpu]` é 0 ou
   futuro, ele não pega o lock nem varre a lista.
2. **Arquivos/funções.** `kernel/task/sched.cst:515-545`.
3. **Evidência/confiança.** `[CÓDIGO]`.
4. **Benefício/workloads.** Já realizado; CPUs sem sleepers não pagam.
5. **Implementação.** Nenhuma.
6. **Invariantes/regressões.** Se o mínimo está no passado, todos os vencidos são
   acordados; remoção correta.
7. **Testes.** Smokes de sleep.
8. **Verificação/benchmark.** N/A.
9. **Dependências.** —
10. **Risco/complexidade/prioridade.** N/A.
11. **Status.** VERIFIED_DONE (pré-existente).
12. **Critério de aceite.** Código mantém o corte; smokes passam.

---

### G14 — Rede: cópias repetidas de pacotes, checksums ineficientes e overhead RX/TX

#### G14.1 — `netbuf` copia/preenche/compara e soma checksum byte a byte

1. **Problema/causa.** `netbuf.copy`, `fill` e `equal` são loops de byte;
   `sum16` chama `get_be16` por palavra de 16 bits (dois loads de byte e
   shifts), sem unroll. Para um frame de 1500 bytes, são ~750 iterações, cada
   uma com chamada (ou inline) e sem paralelismo. `checksum`/`verify` usam
   `sum16`.
2. **Arquivos/funções.** `userspace/lib/netbuf/netbuf.cst:52-108`.
3. **Evidência/confiança.** `[CÓDIGO]`; não há medição de checksum/cópia nesta
   branch. O comentário do arquivo diz que é "the byte-level floor" — é
   deliberadamente simples.
4. **Benefício/workloads.** TCP/UDP, envio/recebimento de pacotes, qualquer
   protocolo sobre netbuf; checksum de 1500 bytes por pacote.
5. **Implementação.** `copy/fill/equal`: loop de 8 bytes + cauda; `sum16`:
   processar 4 palavras de 16 bits por iteração, com `get_be16` inline, e dobrar
   carries no fim; tratar byte ímpar. Manter a semântica ones-complement e a
   forma `verify` (soma do bloco com checksum = 0). Cuidado com alinhamento:
   `p` pode ser ímpar; usar loads de 2 bytes (ou `u16` não alinhado) com
   segurança.
6. **Invariantes/regressões.** Checksum RFC 1071 idêntico para todos os
   comprimentos, incluindo 0, 1, 2 e ímpar; `adjust` intacto; `copy` com overlap
   não é prometido (verificar usos); `fill` limita a 0xFF; endianness.
7. **Testes.** Teste de vetores conhecidos (RFC 1071), todos os comprimentos
   0..2048, comparação com implementação de referência; teste de `verify` com
   checksum correto/errado; teste de `copy/fill/equal` com ranges e bytes
   aleatórios.
8. **Verificação/benchmark.** Microbenchmark de `sum16(1500)` e `copy(1500)` com
   milhões de iterações; A/B; exigir checksums idênticos. Em userspace, medir
   ciclos se houver TSC/RDTSC disponível ou usar A/B de tempo.
9. **Dependências.** G6.1/G6.2 (memops) podem fornecer a base; não é bloqueante.
10. **Risco/complexidade/prioridade.** Risco baixo, complexidade baixa,
    prioridade P1.
11. **Status.** TODO.
12. **Critério de aceite.** Checksums idênticos em todos os vetores; cópia
    idêntica; ganho mensurável no microbenchmark.

#### G14.2 — TX do e1000 e vnet copia o frame para um slot de bounce

1. **Problema/causa.** `e1000.nd_send` copia o frame para `bbuf` com um loop de
   bytes; `vnet.nd_send` copia para o slot TX com loop, além de zerar o header
   de 12 bytes. O comentário do e1000 diz que o bounce buffer evita expor o
   chamador ao DMA; é uma troca deliberada.
2. **Arquivos/funções.** `kernel/drivers/e1000.cst:446-520` (`nd_send`,
   cópia em `:497-501`), `kernel/drivers/vnet.cst:88-130` (`nd_send`).
3. **Evidência/confiança.** `[CÓDIGO]`; não há medição de throughput de rede.
4. **Benefício/workloads.** Transferências grandes (HTTP, cópia de arquivos),
   muitos pacotes pequenos. O ganho é a cópia; zero-copy é mais complexo.
5. **Implementação.** Milestone 1: trocar o loop por `memcpy` de palavras
   (G6.2). Milestone 2: se o perfil mostrar cópia como gargalo, permitir que o
   chamador passe um buffer DMA-safe e evite o bounce (requer contrato de API e
   sincronização até o DD); para vnet, usar o slot diretamente. Zero-copy é
   risco alto (buffer vive até a conclusão; não pode ser reutilizado).
6. **Invariantes/regressões.** Frame enviado byte a byte idêntico; ordem e
   comprimento; checksum offload flags; o buffer do chamador não pode ser
   modificado; a fila não pode reutilizar slot antes do DD; vnet header de 12
   bytes correto.
7. **Testes.** Enviar frames de 60, 64, 1500 bytes e comparar com captura; teste
   de ring cheio; teste de muitos pacotes; loopback? (se existir). Existentes:
   smokes de e1000/vnet, ping/ARP se houver.
8. **Verificação/benchmark.** Medir throughput de TX em 100 MB e pacotes/s;
   A/B; exigir frames idênticos. Para zero-copy, teste de vida do buffer.
9. **Dependências.** G6.2; driver/API; G19 se MSI.
10. **Risco/complexidade/prioridade.** Milestone 1 risco baixo; zero-copy risco
    alto. Prioridade P1 para memcpy; P4 para zero-copy.
11. **Status.** TODO (memcpy primeiro).
12. **Critério de aceite.** Cópia mais rápida e frames idênticos; zero-copy só
    com teste de vida e ganho.

#### G14.3 — RX do netdev copia byte a byte para o ring e na leitura

1. **Problema/causa.** `netdev.rx_push` grava o header e o frame byte a byte no
   ring; `rx_pop` copia o frame para o destino byte a byte. O ring é circular,
   então há dois segmentos. Para 1500 bytes, são ~1500 iterações em cada
   direção, no caminho de interrupção.
2. **Arquivos/funções.** `kernel/drivers/netdev.cst:288-316` (`rx_push`),
   `:330-345` (`rx_pop`), `kernel/drivers/e1000.cst:533+` (`nd_poll_rx`),
   `kernel/drivers/vnet.cst:158-180`.
3. **Evidência/confiança.** `[CÓDIGO]`; não há medição de custo de RX.
4. **Benefício/workloads.** Recepção de rede, especialmente muitos pacotes
   pequenos e fluxos grandes.
5. **Implementação.** Copiar em no máximo dois `memcpy` (até o fim do ring e do
   início), com palavras; o header de 2 bytes pode ser escrito direto. Cuidado
   com o índice circular e com a ordem header→dados. Não mudar a estrutura do
   ring.
6. **Invariantes/regressões.** Frames no ring idênticos; comprimento e ordem;
   `rx_used`/`rx_frames` corretos; se o ring encher, drop como antes; IRQ-safe.
7. **Testes.** Injetar frames de tamanhos variados e ler de volta comparando
   bytes; testar wrap do ring em todas as posições; testar ring cheio.
8. **Verificação/benchmark.** Medir custo de RX de 100 MB e pacotes/s; A/B;
   exigir bytes idênticos.
9. **Dependências.** G6.2; G14.1 para checksum.
10. **Risco/complexidade/prioridade.** Risco baixo-médio, complexidade baixa,
    prioridade P1.
11. **Status.** TODO.
12. **Critério de aceite.** RX mais rápido; frames idênticos; ring cheio e wrap
    corretos.

#### G14.4 — `Pbuf` tem CAP 2048 e `init_with` copia

1. **Problema/causa.** `Pbuf` tem `data[2048]` e `init_with` copia `n` bytes
   para o headroom; é adequado a frame Ethernet de 1518 + headers, mas não a
   jumbo frames. `init_with` copia porque o `Pbuf` é dono do buffer; isso é
   necessário para o parsing.
2. **Arquivos/funções.** `userspace/lib/netbuf/netbuf.cst:133-170`.
3. **Evidência/confiança.** `[CÓDIGO]`; a MTU atual é 1500, então 2048 é
   suficiente.
4. **Benefício/workloads.** Nenhum para a MTU atual; jumbo frames não são
   suportados pelo driver/config.
5. **Implementação.** Nenhuma. Se jumbo for requisito, aumentar CAP e revisar
   todos os buffers/slots (e1000 `PKT_BUF_SIZE`, vnet `SLOT_SZ`, netdev
   `NET_FRAME_MAX`), o que é uma mudança de produto.
6. **Invariantes/regressões.** Não estourar `data`; headroom/tail; checksums.
7. **Testes.** Frames no limite atual; teste de `n > CAP - HEADROOM` retorna
   erro.
8. **Verificação/benchmark.** N/A.
9. **Dependências.** Driver/MTU.
10. **Risco/complexidade/prioridade.** N/A.
11. **Status.** NOT_APPLICABLE (MTU 1500).
12. **Critério de aceite.** Limite atual rejeitado corretamente; nenhum
    overflow.

---

### G15 — Toolkit damage: bounding boxes grandes e apresentação desnecessária

#### G15.1 — `damage.add` funde retângulos que se tocam no bounding box, aumentando a área

1. **Problema/causa.** `damage.add` funde qualquer retângulo que "toca" outro
   (`_touch` inclui bordas e cantos), e `_merge` pega o bounding box. Dois
   retângulos finos que se tocam em um canto geram um retângulo grande com muita
   área vazia; o apresentador então envia/repinta essa área. O `List` tem 16
   retângulos; quando enche, um novo é fundido no que cresce menos, aumentando
   ainda mais a área.
2. **Arquivos/funções.** `userspace/.caustic/deps/caustic-media/window/damage.cst`
   (`MAX_RECTS=16`, `_merge`, `_touch`, `add`), linhas 15-120.
3. **Evidência/confiança.** `[CÓDIGO]`; não há medição de área apresentada vs.
   área realmente alterada. O arquivo é de um repositório externo
   (`caustic-media`), não deste worktree.
4. **Benefício/workloads.** Qualquer app que usa `submit_region` com dano
   parcial: terminal, editor, file manager, widgets. Quanto mais fragmentado o
   dano, maior o overdraw.
5. **Implementação.** Só com autorização para alterar o repo externo:
   (a) não fundir retângulos que apenas se tocam; fundir só overlap real;
   (b) manter os retângulos disjuntos e, se precisar fundir, escolher o par com
   menor área desperdiçada; (c) aumentar `MAX_RECTS` com cuidado (a struct é
   copiada no histórico). O caminho de `repair`/histórico precisa continuar
   correto.
6. **Invariantes/regressões.** A união dos retângulos deve cobrir todo pixel
   alterado; pixels não alterados podem ser repintados (overdraw), mas nenhum
   alterado pode faltar; a ordem não importa para a união; o histórico de 4
   frames continua válido.
7. **Testes.** Existentes: `window/present_test.cst` (referência de frames e
   `damage.repair`) e `present_win32_test.cst`; rodar no host. Necessário: teste
   de dois retângulos que se tocam em canto/ borda e comparação de área/união.
8. **Verificação/benchmark.** Medir área total dos retângulos vs. área da união
   real em uma sequência de frames; A/B; exigir cobertura e frames idênticos.
9. **Dependências.** Autorização para `caustic-media`; testes do toolkit.
10. **Risco/complexidade/prioridade.** Risco médio, complexidade baixa,
    prioridade P2, **BLOCKED** neste branch.
11. **Status.** BLOCKED (repositório externo).
12. **Critério de aceite.** Se autorizado: área apresentada cai; união cobre
    tudo; testes do toolkit passam. Se não: documentar como oportunidade
    externa.

#### G15.2 — Apresentação de frame inteiro quando a idade do buffer é desconhecida

1. **Problema/causa.** `damage.repair` retorna `whole` quando `age < 1` ou
   `age - 1 > h.count`; o backend então apresenta o frame inteiro. É correto
   para buffer desconhecido, mas pode ser evitado se o backend souber a idade
   (buffer age) e o histórico estiver completo. O `submit_region` do backend
   CausticOS pode apresentar cada retângulo separadamente, com custo por
   chamada.
2. **Arquivos/funções.**
   `userspace/.caustic/deps/caustic-media/window/damage.cst` (`repair`),
   `window/device.cst:604-630` (`submit_region`),
   `window/causticos/backend.cst:990+`.
3. **Evidência/confiança.** `[CÓDIGO]`; não há medição de quantas vezes
   `whole` ocorre.
4. **Benefício/workloads.** Apps com dano parcial e buffer age conhecido;
   apresentação por retângulo vs. frame inteiro.
5. **Implementação.** Só no repo externo: garantir que o backend reporte
   `buffer_age` corretamente e que o histórico seja usado; se o backend CausticOS
   só aceita um retângulo por present, agrupar retângulos em um único damage
   (união) ou estender o protocolo. Não inventar suporte a múltiplos retângulos
   no protocolo atual.
6. **Invariantes/regressões.** Nenhum pixel alterado pode ficar sem apresentar;
   buffers com idade desconhecida continuam `whole`; transparência e sincronia.
7. **Testes.** `present_test.cst` (já cobre `repair` e idade); teste de backend
   CausticOS se houver; teste de múltiplos retângulos.
8. **Verificação/benchmark.** Contar `whole` vs. parcial e presents/frame;
   A/B; exigir frames idênticos.
9. **Dependências.** G15.1, autorização externa.
10. **Risco/complexidade/prioridade.** Risco médio, complexidade média,
    prioridade P3, **BLOCKED**.
11. **Status.** BLOCKED (repositório externo).
12. **Critério de aceite.** Se autorizado: menos frames inteiros, pixels
    corretos; testes passam.

---

### G16 — File manager: recriação de widgets do grid, memória e falta de virtualização

#### G16.1 — `grid_build` destrói e recria todos os tiles a cada mudança

1. **Problema/causa.** `grid_build` percorre todos os filhos do grid,
   `ui.tree.destroy` em cada, e recria `n` tiles + `n` labels para o novo
   filtro/visão. Isso acontece em `view_as(1)`, em `_search_changed` (a cada
   tecla) e em `search_close`. Com uma pasta de 1000 entradas, é 1000 destroys +
   1000 creates + 1000 labels por tecla.
2. **Arquivos/funções.** `userspace/apps/files/files.cst:2037-2060`
   (`grid_build`), `:1676-1701` (`_search_changed`), `:2082-2095` (`view_as`),
   `:2038-2044` (destroy loop).
3. **Evidência/confiança.** `[CÓDIGO]`; não há medição de tempo de rebuild nem
   contagem de entradas típica. A pasta `full=dev+fotos` pode ter milhares de
   entradas.
4. **Benefício/workloads.** Abrir a visão de grid, digitar na busca, alternar
   lista/grid, mudar filtro. A latência é perceptível se a pasta for grande.
5. **Implementação.** Milestone 1: reconciliar por índice em vez de destruir
   tudo — se o novo modelo tem os mesmos índices/entradas, atualizar o label;
   se tem menos, destruir só o excedente; se tem mais, criar só os novos.
   Milestone 2: para busca, manter os tiles e apenas esconder/mostrar os que não
   passam (se o toolkit permitir `set_visible` sem relayout total). Milestone 3:
   virtualização (G16.2). Cuidado: `Tile.i` mapeia para o índice do modelo; ao
   filtrar, os índices mudam, então a reconciliação precisa comparar nome/
   identidade, não só posição.
6. **Invariantes/regressões.** A grade mostra exatamente as entradas filtradas,
   na ordem do modelo; seleção/cursor continuam válidos; clique/duplo clique
   abre a entrada certa; labels não ficam com texto antigo; scroll e layout
   corretos.
7. **Testes.** Existentes: testes do file manager no toolkit (se houver);
   `test-shell-interaction.sh` não cobre files. Necessário: teste com pasta de
   N entradas (ex.: 1000), medir rebuild; teste de busca incremental e
   comparação de nomes visíveis; teste de seleção após filtro.
8. **Verificação/benchmark.** Medir tempo de `grid_build` e número de widgets
   criados/destruídos por tecla; A/B; exigir nomes/ordem idênticos.
9. **Dependências.** Toolkit `ui.tree` (interno ao caustic-media, mas a chamada
   é do app); se precisar de API nova, BLOCKED externo. A reconciliação pode ser
   feita só com as APIs atuais.
10. **Risco/complexidade/prioridade.** Risco médio, complexidade média,
    prioridade P1/P2 (item explícito do Round 2).
11. **Status.** TODO.
12. **Critério de aceite.** Numa pasta de 1000 entradas, digitar na busca cria/
    destrói muito menos widgets; nomes/ordem idênticos; seleção/clique corretos.

#### G16.2 — Grid não é virtualizado: todos os tiles existem, mesmo fora da tela

1. **Problema/causa.** `grid_build` cria um tile + label para cada uma das `n`
   entradas, independentemente de quantas cabem na viewport. `_grid_measure`
   calcula a altura total e o `gscroll` rola, mas todos os widgets existem e
   são medidos/arranjados/pintados. Memória e tempo crescem O(n).
2. **Arquivos/funções.** `userspace/apps/files/files.cst:1910-1955`
   (`_grid_measure`, `_grid_arrange`), `:2037-2060` (`grid_build`).
3. **Evidência/confiança.** `[CÓDIGO]`; não há medição de memória com 10k
   entradas.
4. **Benefício/workloads.** Pastas grandes (fotos, código, downloads). O ganho é
   memória e tempo de abertura/scroll.
5. **Implementação.** Virtualização por janela: manter um pool de tiles do
   tamanho da viewport + margem; no scroll, religar cada tile ao índice visível
   (atualizar `Tile.i` e o label). O `_grid_measure` continua usando `n` para a
   altura total; `_grid_arrange` posiciona só os tiles ativos. Requer que o
   `ui.tree` aceite reposicionar/atualizar labels sem recriar. É uma mudança
   maior; fazer depois de G16.1.
6. **Invariantes/regressões.** Ao rolar, o conteúdo é o da entrada correta;
   seleção por índice continua; teclado (setas) e clique funcionam; a barra de
   rolagem reflete `n`; não há tiles "fantasmas".
7. **Testes.** Pasta de 10k entradas; rolar até o fim; clicar/selecionar
   entradas em posições arbitrárias; comparar nomes visíveis com o modelo.
8. **Verificação/benchmark.** Medir memória RSS e tempo de abertura/scroll;
   A/B; exigir conteúdo idêntico.
9. **Dependências.** G16.1; APIs do toolkit.
10. **Risco/complexidade/prioridade.** Risco alto, complexidade alta,
    prioridade P3.
11. **Status.** TODO.
12. **Critério de aceite.** Memória/tempo não crescem linearmente com `n` além
    da viewport; conteúdo e interação corretos em 10k entradas.

#### G16.3 — `dirmodel.set_filter` relê a pasta inteira a cada tecla (externo)

1. **Problema/causa.** `set_filter` copia o padrão e chama `reload(d)`, que
   chama `set_path` → `_read`, que faz `SYS_DIR_LIST` e `stat` de cada entrada de
   novo. A cada tecla da busca, a pasta é relida do disco, mesmo que os nomes já
   estejam em `d.ents`/`d.blob`. O filtro `_passes` é aplicado durante a leitura.
2. **Arquivos/funções.**
   `userspace/.caustic/deps/caustic-media/ui/dirmodel.cst:280-330` (`_read`),
   `:337-345` (`reload`), `:398-406` (`set_filter`),
   `userspace/apps/files/files.cst:1676-1701` (`_search_changed`).
3. **Evidência/confiança.** `[CÓDIGO]`; não há medição de tempo de busca. O
   arquivo é externo (`caustic-media`).
4. **Benefício/workloads.** Busca incremental no file manager e em qualquer
   file chooser do toolkit; pastas grandes/rede.
5. **Implementação.** Só no repo externo: separar "ler a pasta" de "aplicar
   filtro". Manter todas as entradas (ou uma cópia) e reaplicar `_passes` em
   memória, recriando o índice do modelo; `reload` só quando o disco mudar
   (fs watch) ou o usuário pedir. Cuidado com `hidden`/`folders_only`, que também
   hoje relêem.
6. **Invariantes/regressões.** Resultado do filtro idêntico ao atual; ordem
   (pastas primeiro, nome) idêntica; entradas que mudaram no disco não ficam
   obsoletas para sempre; memória de manter todos os nomes.
7. **Testes.** `ui/dirmodel_test.cst` (existe) para o filtro; teste de busca
   incremental com pasta de 1000 entradas; comparar com a implementação atual.
8. **Verificação/benchmark.** Medir syscalls/tempo por tecla; A/B; exigir
   resultado idêntico.
9. **Dependências.** Autorização `caustic-media`.
10. **Risco/complexidade/prioridade.** Risco médio, complexidade média,
    prioridade P2, **BLOCKED**.
11. **Status.** BLOCKED (repositório externo).
12. **Critério de aceite.** Se autorizado: busca não relê o disco por tecla;
    resultado idêntico; testes passam.

#### G16.4 — Miniaturas e memória do grid (hipótese)

1. **Problema/causa.** `_tile_paint` pede `kinds.thumb_for` para imagens e
   desenha a textura; se as miniaturas forem decodificadas/redimensionadas por
   paint, ou se todas forem mantidas na memória, pastas de fotos pagam caro. Não
   foi verificado o cache de `kinds`.
2. **Arquivos/funções.** `userspace/apps/files/files.cst:1965-1995`
   (`_tile_paint`, `kinds.thumb_for`, `thumb_size`), `kinds.cst`.
3. **Evidência/confiança.** `[HIPÓTESE]`; não há leitura de `kinds.cst` nesta
   investigação nem medição de memória/tempo de paint.
4. **Benefício/workloads.** Pasta de imagens grandes; abrir/rolar o grid.
5. **Implementação.** Medir primeiro: tempo de paint por tile, memória de
   miniaturas, se `thumb_for` decodifica no paint. Se confirmado, cachear
   miniaturas em tamanho fixo e liberar as fora da viewport; decodificar fora do
   caminho de paint. Depende do contrato de `kinds` (pode ser externo).
6. **Invariantes/regressões.** Miniatura correta para cada arquivo; rotação/
   proporção; memória limitada; nenhum uso após free.
7. **Testes.** Pasta com 100 imagens; medir paint/scroll; comparar miniaturas.
8. **Verificação/benchmark.** Tempo de paint e RSS; A/B.
9. **Dependências.** Leitura de `kinds.cst`; G16.2.
10. **Risco/complexidade/prioridade.** Risco médio, complexidade média,
    prioridade P3 (medição).
11. **Status.** TODO (medição).
12. **Critério de aceite.** Se confirmado: paint/scroll mais rápido e memória
    limitada; miniaturas corretas.

---

### G17 — IPC: leituras/polls redundantes e batching de mensagens

#### G17.1 — `ring_pop`/`ring_push`/`ring_move` copiam byte a byte

1. **Problema/causa.** Os rings de canal copiam um byte por iteração, mesmo com
   blocos grandes; `ring_move` também. Cada syscall de leitura/escrita de canal
   paga esse loop.
2. **Arquivos/funções.** `kernel/ipc/channel.cst:127-190`
   (`ring_pop`, `ring_push`, `ring_move`).
3. **Evidência/confiança.** `[CÓDIGO]`; não há medição de throughput de canal.
4. **Benefício/workloads.** Shell/wterm (saída de processos), WM (mensagens),
   qualquer pipe. O item 5 do shell já reduziu o número de syscalls; este reduz
   o custo por byte.
5. **Implementação.** Copiar em até dois segmentos com `memcpy` de palavras:
   do `head` até o fim do ring, e do início até completar; idem no push e no
   move. Manter a atualização de head/tail/count. Para `memcpy` com overlap, não
   usar; os segmentos não se sobrepõem.
6. **Invariantes/regressões.** Ordem FIFO; bytes idênticos; ring cheio/vazio;
   wrap em todas as posições; `count`/`head`/`tail` consistentes; lock do canal
   mantido.
7. **Testes.** Smoke de canal existente; teste de push/pop com todos os
   tamanhos 1..BUF_CAP e wrap; comparação de bytes; teste de grow.
8. **Verificação/benchmark.** Medir throughput de 1 MB por canal e custo por
   byte; A/B; exigir bytes idênticos.
9. **Dependências.** G6.2 (memcpy).
10. **Risco/complexidade/prioridade.** Risco baixo, complexidade baixa,
    prioridade P0/P1.
11. **Status.** TODO.
12. **Critério de aceite.** Throughput de canal sobe; bytes/ordem idênticos;
    smoke e testes de wrap passam.

#### G17.2 — Leituras/polls redundantes no caminho de IPC (medir)

1. **Problema/causa.** O grupo pede "redundant read/poll calls". O `chan_read`
   calcula `seq` e tenta ler em loop; o WM usa `SYS_POLL` para multiplexar fds e
   depois lê. Pode haver casos em que o poll diz "readable" e a leitura seguinte
   encontra 0 bytes (outro leitor/consumidor), ou em que o loop de read faz
   múltiplas syscalls para drenar. Não foi medido.
2. **Arquivos/funções.** `kernel/ipc/channel.cst:220-335`
   (`chan_read`/`chan_write`), `userspace/wm/compositor.cst` (loop de poll),
   `userspace/shell/shell.cst:1013+` (poll do shell),
   `userspace/wm/wterm.cst:1464+`.
3. **Evidência/confiança.** `[HIPÓTESE]`; não há contagem de syscalls/poll por
   segundo.
4. **Benefício/workloads.** WM, shell, wterm, qualquer app com vários fds.
5. **Implementação.** Primeiro instrumentar contadores de poll/read por processo
   (atrás de flag) e medir quantos retornam 0/EWOULDBLOCK. Se houver redundância,
   ajustar o loop para drenar até o ring esvaziar em uma syscall (o kernel já
   devolve até `n` bytes; o userspace pode pedir o tamanho do ring via
   `chan_info`), ou agrupar fds. Não mudar o protocolo sem necessidade.
6. **Invariantes/regressões.** Nenhuma mensagem pode ser perdida; a ordem é
   preservada; o poll não pode "mentir" sobre readability; EOF/closed correto.
7. **Testes.** Teste de muitos fds e mensagens; contagem de syscalls; teste de
   corrida entre poll e read; teste de EOF.
8. **Verificação/benchmark.** Syscalls/s e latência de mensagem; A/B. Se não
   houver redundância mensurável, NOT_APPLICABLE.
9. **Dependências.** G17.1; instrumentação.
10. **Risco/complexidade/prioridade.** Risco médio, complexidade média,
    prioridade P3 (medir).
11. **Status.** TODO (medição).
12. **Critério de aceite.** Ou menos syscalls/latência sem perda de mensagens,
    ou NOT_APPLICABLE com números.

#### G17.3 — Batching de mensagens do WM/protocolo

1. **Problema/causa.** O protocolo do WM envia uma cena como `SCENE{count}` +
   uma mensagem por janela; o texto usa `PREPEND`/mensagens. Isso é necessário
   para o parser e para não bloquear; agrupar mais reduziria syscalls, mas
   mudaria o protocolo/ABI.
2. **Arquivos/funções.** `userspace/lib/wmproto/wmproto.cst`,
   `userspace/wm/compositor.cst` (leitura de cena), `userspace/wm/client.cst`.
3. **Evidência/confiança.** `[CÓDIGO]`; não há medição de custo por mensagem.
4. **Benefício/workloads.** Muitas janelas/muitos eventos.
5. **Implementação.** Nenhuma agora. Se a medição mostrar custo dominante,
   considerar um buffer de cena contíguo versionado, mas isso é uma mudança de
   protocolo e exige coordenação com todos os clientes (caustic-media incluído).
6. **Invariantes/regressões.** Compatibilidade de protocolo/ABI; parser não pode
   ler mensagem parcial; ordem e atomicidade da cena.
7. **Testes.** Testes de protocolo/WM; clientes existentes.
8. **Verificação/benchmark.** Mensagens/s e custo por frame; A/B.
9. **Dependências.** Protocolo, clientes externos.
10. **Risco/complexidade/prioridade.** Risco alto, complexidade alta,
    prioridade P4/NOT_APPLICABLE.
11. **Status.** NOT_APPLICABLE (preservação de ABI; reavaliar só com medição).
12. **Critério de aceite.** Nenhuma mudança de protocolo sem versão nova e
    todos os clientes atualizados.

---

### G18 — Saída de processos no terminal: leituras de 256 bytes, syscalls e pumping

#### G18.1 — Shell: leitura de 4096 e um present por bloco (resolvido)

1. **Problema/causa.** Ver G4.1.
2. **Arquivos/funções.** `userspace/shell/shell.cst:418-426`.
3. **Evidência/confiança.** `[CÓDIGO]` + `[MEDIDO]` (`test-shell-interaction.sh`).
4. **Benefício/workloads.** Saída de comandos no shell.
5. **Implementação.** `e696c56`.
6. **Invariantes/regressões.** Line buffering/background intactos.
7. **Testes.** `test-shell-interaction.sh`.
8. **Verificação/benchmark.** N/A.
9. **Dependências.** —
10. **Risco/complexidade/prioridade.** Baixo/baixa; feito.
11. **Status.** VERIFIED_DONE (`e696c56`).
12. **Critério de aceite.** 4096/leitura; um present/bloco; teste passa.

#### G18.2 — wterm: leitura de 256 bytes e `show` por leitura

1. **Problema/causa.** `wterm_child.pump_job` lê 256 bytes e chama `g.show` a
   cada leitura; o shell já foi corrigido, o wterm não.
2. **Arquivos/funções.** `userspace/wm/wterm_child.cst:151-180`.
3. **Evidência/confiança.** `[CÓDIGO]`; não medido.
4. **Benefício/workloads.** Saída de comandos no wterm; `cat`, `yes`, compilador.
5. **Implementação.** Igual a G3.3/G18.1: 4096, uma leitura, um `show` por bloco,
   mantendo `jobs.out_lines`/background/want_size.
6. **Invariantes/regressões.** Linhas parciais, background, prompt e type-ahead;
   stack de 32 KiB; sem perda de bytes.
7. **Testes.** Teste no wterm com 1 MB de saída, linha sem newline, Ctrl+C,
   background; `test-clip-focus.sh` para o caminho de input.
8. **Verificação/benchmark.** Contar leituras/`show` por MB; A/B; saída idêntica.
9. **Dependências.** Nenhuma.
10. **Risco/complexidade/prioridade.** Risco baixo, complexidade baixa,
    prioridade P0/P1.
11. **Status.** TODO.
12. **Critério de aceite.** ~256× menos leituras/`show`; saída idêntica; testes
    passam.

#### G18.3 — Laços `guard` de drenagem e saída de background

1. **Problema/causa.** `finish_job` e o loop principal usam `guard < 4096` e
   `k = 128` para limitar quantas leituras fazem por passada; isso evita
   starvation, mas pode deixar output não drenado por mais tempo. Não é
   claramente um gargalo.
2. **Arquivos/funções.** `userspace/wm/wterm.cst:162-165`, `:1464`,
   `userspace/shell/shell.cst:458`.
3. **Evidência/confiança.** `[HIPÓTESE]`; não medido.
4. **Benefício/workloads.** Saída muito rápida em background; o guard pode
   limitar throughput.
5. **Implementação.** Medir primeiro: quantas iterações do guard são usadas por
   job e quanto tempo o output leva para drenar. Se o guard for o limite,
   aumentar ou trocar por orçamento de bytes/tempo. Não remover o limite sem
   manter a responsividade.
6. **Invariantes/regressões.** O loop principal não pode ficar preso drenando um
   job; input/eventos continuam sendo servidos; nenhuma saída perdida.
7. **Testes.** Job que produz 10 MB em background; medir tempo até o prompt e a
   responsividade; teste de Ctrl+C.
8. **Verificação/benchmark.** Tempo de drenagem e latência de input; A/B.
9. **Dependências.** G18.2.
10. **Risco/complexidade/prioridade.** Risco baixo, complexidade baixa,
    prioridade P3 (medir).
11. **Status.** TODO (medição).
12. **Critério de aceite.** Se o guard for gargalo, throughput sobe sem travar
    input; caso contrário, NOT_APPLICABLE.

---

### G19 — Interrupções de hardware: overhead de IRQ compartilhada e MSI/MSI-X

#### G19.1 — IRQ compartilhada caminha a cadeia de handlers

1. **Problema/causa.** `driver_irq_dispatch` percorre a lista `IrqBinding` de
   todos os dispositivos naquele vetor; cada handler lê o status e retorna 0 se
   não for dele. Em uma linha PCI compartilhada, dispositivos não relacionados
   pagam a chamada. O `irq_tbl_lock` protege a cadeia, mas o dispatch lê o head
   (comentário diz que a leitura é feita em contexto de IRQ).
2. **Arquivos/funções.** `kernel/drivers/driver.cst:809-907`
   (`irq_chain_head`, `driver_irq_dispatch`, `irq_register`), `:626-700`
   (comentário de shared IRQ).
3. **Evidência/confiança.** `[CÓDIGO]`; não há contagem de handlers por IRQ nem
   de IRQs/s.
4. **Benefício/workloads.** Muitos dispositivos na mesma linha (QEMU/PCI),
   rede/armazenamento com IRQ frequente. Se a cadeia tem 2–3 handlers, o custo
   pode ser baixo.
5. **Implementação.** Medir: contar handlers chamados por IRQ e IRQs/s. Se
   relevante, usar MSI (G19.2) para dar um vetor por dispositivo; ou manter um
   cache do último handler que atendeu e testá-lo primeiro (cuidado: pode ser
   outro dispositivo). Não reordenar sem prova.
6. **Invariantes/regressões.** Nenhuma interrupção pode ser perdida; handlers
   compartilhados continuam recebendo; EOI/ack correto; o lock não pode ser
   mantido ao chamar handler.
7. **Testes.** Stress de rede/disco com IRQ compartilhada; contar handlers e
   perdas; `verify.sh`.
8. **Verificação/benchmark.** IRQs/s e tempo de dispatch; A/B. Se a cadeia for
   curta, NOT_APPLICABLE.
9. **Dependências.** G19.2.
10. **Risco/complexidade/prioridade.** Risco médio, complexidade média,
    prioridade P3 (medir).
11. **Status.** TODO (medição).
12. **Critério de aceite.** Ou menos trabalho por IRQ sem perda, ou
    NOT_APPLICABLE com números.

#### G19.2 — Não há suporte a MSI/MSI-X; todos os dispositivos usam INTx via IOAPIC

1. **Problema/causa.** `pci.cst` não parseia capability MSI (cap ID 0x05) nem
   MSI-X (0x11); `get_irq_line` devolve a linha legacy e `ioapic.set_redirection`
   programa o GSI. Todos os dispositivos compartilham linhas e pagam o dispatch
   de cadeia; não há vetor por dispositivo.
2. **Arquivos/funções.** `kernel/drivers/pci.cst:139-145` (`pci_get_irq_line`),
   `:96-160` (capabilities/BAR), `kernel/arch/ioapic.cst:82-130`
   (`set_redirection`), `kernel/drivers/driver.cst:103-111` (hardware ops).
3. **Evidência/confiança.** `[CÓDIGO]`: não há `MSI`/`MSI-X` no código (busca
   restrita a `kernel/`). Não há medição de custo de INTx vs. MSI.
4. **Benefício/workloads.** Rede, disco, áudio, qualquer dispositivo com IRQ
   frequente; reduz shared IRQ e melhora latência.
5. **Implementação.** É uma mudança arquitetural em milestones:
   (1) parsear capabilities PCI e expor MSI/MSI-X;
   (2) alocar vetores (o IDT tem vetores livres 48–63 e o LAPIC timer em 64;
   verificar o mapa);
   (3) programar MSI (address/data) ou MSI-X (table/PBA BAR);
   (4) adaptar cada driver para pedir MSI e cair para INTx se falhar;
   (5) manter o caminho compartilhado para legacy.
6. **Invariantes/regressões.** Fallback INTx obrigatório; nenhum vetor
   conflitante; EOI correto (MSI não usa IOAPIC EOI; LAPIC EOI); máscara/
   desmáscara; MSI-X table alinhada e mapeada como MMIO; não quebrar drivers que
   não suportam MSI; QEMU e hardware real.
7. **Testes.** Para cada driver: IRQ count, dados corretos, fallback forçado;
   stress de rede/disco; `verify.sh smp 1/2/4`; teste de vetores livres.
8. **Verificação/benchmark.** Latência de IRQ e throughput com INTx vs. MSI;
   contagem de handlers por IRQ; A/B. Exigir zero perda.
9. **Dependências.** PCI capability parser, alocador de vetores, drivers,
   G19.1.
10. **Risco/complexidade/prioridade.** Risco muito alto, complexidade muito
    alta, prioridade P3/P4.
11. **Status.** TODO (arquitetural; não iniciar sem hardware/QEMU de teste e
    fallback).
12. **Critério de aceite.** MSI funciona em pelo menos um driver; fallback INTx
    funciona; nenhuma IRQ perdida; throughput/latência melhora ou é igual.

#### G19.3 — Programação do IOAPIC em read-modify-write (boot)

1. **Problema/causa.** `set_redirection` lê a entrada, altera os bits e escreve;
   é feito no boot, sem concorrência relevante.
2. **Arquivos/funções.** `kernel/arch/ioapic.cst:82-130`.
3. **Evidência/confiança.** `[CÓDIGO]`; boot-only.
4. **Benefício/workloads.** Nenhum em runtime.
5. **Implementação.** Nenhuma.
6. **Invariantes/regressões.** A entrada final deve ter vector/dest/mask
   corretos.
7. **Testes.** Boot e IRQs.
8. **Verificação/benchmark.** N/A.
9. **Dependências.** —
10. **Risco/complexidade/prioridade.** N/A.
11. **Status.** NOT_APPLICABLE.
12. **Critério de aceite.** IRQs continuam funcionando.

---

### G20 — Memória virtual: overhead de mapeamento 4 KiB e possibilidade de 2 MiB

#### G20.1 — Mapeamentos novos usam apenas páginas de 4 KiB

1. **Problema/causa.** `vmm_map_page` sempre escreve um PTE de 4 KiB;
   `vmm_map_range` chama por página. Segmentos contíguos de até 1024 páginas
   (`SEG_MAX_CONTIG`) e o backbuffer de 4 MiB poderiam usar entradas de 2 MiB,
   reduzindo o número de PTEs, walks e pressão de TLB. As tabelas grandes do
   Limine (1 GiB/2 MiB) são preservadas no boot, mas os mapeamentos novos não as
   usam.
2. **Arquivos/funções.** `kernel/mm/vmm.cst:317-355` (`vmm_map_page`),
   `:408-427` (`vmm_map_range`), `:1160-1185` (preservação de huge pages do
   Limine), `kernel/mm/segment.cst` (`SEG_MAX_CONTIG`), `kernel/drivers/surface.cst`.
3. **Evidência/confiança.** `[CÓDIGO]`; não há medição de TLB miss nem de tempo
   de mmap com 2 MiB.
4. **Benefício/workloads.** Spawn/mmap de segmentos grandes, backbuffer,
   HHDM/kernel. O ganho é menor número de PTEs e melhor TLB; pode ser
   significativo em cargas com muitos mapeamentos.
5. **Implementação.** Milestones:
   (1) adicionar `vmm_map_huge_2m` que exige vaddr e phys alinhados a 2 MiB e
   escreve PDE com `PS`; não permitir misturar PTE e PDE na mesma faixa sem
   cuidado;
   (2) usar em `vmm_map_range` quando count >= 512, alinhamento OK e flags
   compatíveis (sem guarda no meio);
   (3) usar no backbuffer se o PMM der bloco de ordem 9 contíguo;
   (4) manter 4 KiB para guardas, MMIO e mapeamentos parciais.
6. **Invariantes/regressões.** `virt_to_phys_walk` já suporta 2 MiB; unmap/
   remap/`as_free_user_tables` precisam reconhecer PDE grande; TLB shootdown
   continua; flags de user/write/NX/global; rollback em falha; não mapear uma
   página pequena dentro de uma faixa 2 MiB já mapeada; guard pages.
7. **Testes.** Mapear 2 MiB, acessar cada página, verificar
   `virt_to_phys_walk`; unmap e reutilizar; teste de alinhamento; teste de
   rollback; stress SMP; comparação de pixels do backbuffer.
8. **Verificação/benchmark.** Contar PTEs e tempo de mmap/spawn; medir TLB
   pressure (se houver contador) ou throughput de acesso; A/B; exigir
   `virt_to_phys` correto.
9. **Dependências.** G20.2 (PMM contíguo), G11.3 (flush), testes de VMM.
10. **Risco/complexidade/prioridade.** Risco alto, complexidade alta,
    prioridade P3/P4. Milestone 1 pode ser feito isolado.
11. **Status.** TODO.
12. **Critério de aceite.** Mapeamento 2 MiB funciona; menos PTEs/tempo de mmap;
    unmap/rollback corretos; pixels corretos; `verify.sh`.

#### G20.2 — Blocos de 2 MiB exigem ordem 9 contígua e podem fragmentar

1. **Problema/causa.** Para usar 2 MiB, o PMM precisa entregar um bloco
   fisicamente contíguo de ordem 9 (512 páginas). O buddy suporta até
   `MAX_BLOCK_ORDER`, mas a fragmentação após o boot pode impedir; o fallback
   para 4 KiB é obrigatório.
2. **Arquivos/funções.** `kernel/mm/pmm.cst:1221-1299` (`alloc_pages`),
   `MAX_BLOCK_ORDER`, `kernel/mm/vmm.cst:611-617` (`ceil_log2`).
3. **Evidência/confiança.** `[CÓDIGO]`; não há medição de disponibilidade de
   ordem 9 após boot/carga.
4. **Benefício/workloads.** Habilitar G20.1; sem bloco contíguo, não há ganho.
5. **Implementação.** Reservar uma zona/early reserve para huge pages, se o
   benefício justificar; tentar ordem 9 e cair para 4 KiB; não compactar em
   runtime (custoso/arriscado). Medir taxa de sucesso de ordem 9.
6. **Invariantes/regressões.** `alloc_pages` não pode falhar por causa da
   tentativa huge; fallback transparente; contabilidade `free_total` correta;
   zeroing do bloco inteiro.
7. **Testes.** Alocar 2 MiB após boot e após stress de fragmentação; verificar
   fallback; liberar e realocar.
8. **Verificação/benchmark.** Taxa de sucesso de ordem 9 e tempo; A/B; exigir
   fallback.
9. **Dependências.** G20.1; PMM.
10. **Risco/complexidade/prioridade.** Risco médio, complexidade média,
    prioridade P3.
11. **Status.** TODO.
12. **Critério de aceite.** Ordem 9 funciona quando há bloco; fallback correto;
    nenhuma falha nova.

#### G20.3 — Huge pages do Limine são preservadas (pré-existente)

1. **Problema/causa.** `vmm.init` copia as tabelas do Limine e mantém entradas
   de 1 GiB/2 MiB que apontam para dados, em vez de tratá-las como tabelas.
2. **Arquivos/funções.** `kernel/mm/vmm.cst:1160-1185`.
3. **Evidência/confiança.** `[CÓDIGO]`; comentários explícitos.
4. **Benefício/workloads.** Já realizado para o HHDM/kernel do boot.
5. **Implementação.** Nenhuma.
6. **Invariantes/regressões.** Não converter huge page em table por engano;
   `virt_to_phys_walk` suporta.
7. **Testes.** Boot; `virt_to_phys_walk` em endereços do HHDM.
8. **Verificação/benchmark.** N/A.
9. **Dependências.** —
10. **Risco/complexidade/prioridade.** N/A.
11. **Status.** VERIFIED_DONE (pré-existente).
12. **Critério de aceite.** Boot e walks continuam corretos.

#### G20.4 — Backbuffer de 4 MiB depende de bloco contíguo (ver G25.2)

1. **Problema/causa.** `surface.acquire_fb` usa `pmm.alloc_pages` com ordem
   `ceil_log2(npages)` e um único bloco físico; o limite `BB_MAX_PAGES=1024`
   (4 MiB) vem daí. Em resoluções maiores, a altura é truncada.
2. **Arquivos/funções.** `kernel/drivers/surface.cst:15-18`, `:49`, `:89-99`.
3. **Evidência/confiança.** `[CÓDIGO]`; ver G25.2 para o impacto.
4. **Benefício/workloads.** Resoluções >4 MiB de framebuffer.
5. **Implementação.** Ver G25.2: backbuffer não contíguo com mapeamento
   página a página ou 2 MiB; `surf_mmap` precisa mapear uma lista de páginas, não
   um único range físico.
6. **Invariantes/regressões.** `present` e `blit_rect` continuam funcionando;
   o holder vê um buffer linear; free de todas as páginas.
7. **Testes.** 1920×1080, 2560×1440; primeiro frame; close/reopen.
8. **Verificação/benchmark.** Se G25.2 for implementado, medir aquisição e
   memória; A/B.
9. **Dependências.** G25.2, G20.1.
10. **Risco/complexidade/prioridade.** Ver G25.2.
11. **Status.** TODO (duplicado de G25.2; acompanhar lá).
12. **Critério de aceite.** Ver G25.2.

---

### G21 — VFS: contenção do buffer de escrita global

#### G21.1 — Um único buffer de write-behind global (`wb_file`/`wb_buf`)

1. **Problema/causa.** O VFS tem um único buffer de write-behind: `wb_file`,
   `wb_buf`, `wb_off`, `wb_len`. Quando uma escrita pequena chega para um arquivo
   diferente, `wb_flush` primeiro grava o arquivo anterior; escritas intercaladas
   em dois arquivos forçam flush constante e serializam no `fs_lock`. O tamanho
   `WB_CAP` e `WB_SMALL` definem quando a escrita é bufferizada.
2. **Arquivos/funções.** `kernel/fs/vfs.cst:485-527` (`wb_*`, `wb_flush`,
   `wb_settle`), `:729-780` (`write_inner`), `:456` (flush no close).
3. **Evidência/confiança.** `[CÓDIGO]`; não há medição de writes/s nem de
   flushs por arquivo.
4. **Benefício/workloads.** Shell gravando logs/arquivos, dois processos
   escrevendo, `tee`, redirecionamentos, file manager copiando. O impacto é
   sensível em cargas com escritas pequenas intercaladas.
5. **Implementação.** Milestone 1: instrumentar flushes e bytes por arquivo.
   Milestone 2: pool pequeno de buffers de write-behind (ex.: 4), com hash por
   `VfsFile`, cada um com seu `wb_off`/`wb_len`; flush por LRU/close/limite.
   Milestone 3: se o pool não bastar, write-behind por arquivo com limite de
   memória. Tudo sob `fs_lock`; a ordem de writeback e a semântica de erro
   precisam ser preservadas.
6. **Invariantes/regressões.** Uma leitura do mesmo arquivo vê os bytes já
   escritos na ordem do processo; `close` faz flush; erro de writeback é
   reportado no próximo `write`/`close` (semântica atual); nenhum buffer pode
   misturar arquivos; memória limitada.
7. **Testes.** Teste com dois arquivos intercalados, comparar conteúdo com host;
   teste de close/erro; teste de leitura após escrita; teste de limite de pool;
   teste de disco cheio.
8. **Verificação/benchmark.** Medir writes pequenos/s e flushs/s em um e dois
   arquivos; A/B; exigir conteúdo idêntico.
9. **Dependências.** G22 (lock), teste de integridade; G21.2.
10. **Risco/complexidade/prioridade.** Risco alto, complexidade média-alta,
    prioridade P2/P3.
11. **Status.** TODO.
12. **Critério de aceite.** Escritas intercaladas não forçam flush a cada troca;
    conteúdo idêntico; erro/close corretos; sem vazamento.

#### G21.2 — `fs_lock` global serializa arquivos independentes

1. **Problema/causa.** `fs_lock` é um mutex único para todas as operações de
   VFS (open/read/write/stat/readdir), porque o FAT32 usa buffers de scratch
   compartilhados e o cache FAT é por volume. Duas CPUs lendo arquivos
   diferentes no mesmo volume disputam o lock; uma leitura longa bloqueia todo
   o resto.
2. **Arquivos/funções.** `kernel/fs/vfs.cst:48` (`fs_lock`), `:964-1040`
   (wrappers), `kernel/fs/fat32_vol.cst:78-118` (scratch/FAT cache),
   `kernel/fs/vfs.cst:164` (op `read`).
3. **Evidência/confiança.** `[CÓDIGO]`; não há medição de espera no `fs_lock`.
4. **Benefício/workloads.** Boot que carrega apps, shell + wterm lendo, file
   manager copiando, qualquer SMP.
5. **Implementação.** Milestone 1: medir espera no `fs_lock` e tempo de
   operação. Milestone 2: separar o que é por volume (FAT cache, scratch) do
   que é global (mount table, pool de arquivos), e usar um lock por volume; FAT32
   ainda serializa operações no mesmo volume, mas não entre volumes. Milestone
   3: para o mesmo volume, usar um lock de leitura/escrita ou buffers de scratch
   por CPU para permitir leituras concorrentes. É uma mudança de modelo de
   concorrência do fs; não fazer sem stress.
6. **Invariantes/regressões.** O `fat_cache` e o `clus_scratch_virt` não podem
   ser usados por duas CPUs ao mesmo tempo; a ordem `fs_lock` → outras locks
   preservada; nenhum deadlock com `heap_lock`/`pmm_lock`; consistência de
   metadados; mount/unmount.
7. **Testes.** Stress de leitura/escrita concorrente em `smp 2/4`; verificação de
   conteúdo; teste de mount/unmount concorrente; `verify.sh` 20×.
8. **Verificação/benchmark.** Medir espera no lock e throughput de dois
   leitores; A/B; exigir conteúdo idêntico e ausência de deadlock.
9. **Dependências.** G21.1, G22; instrumentação.
10. **Risco/complexidade/prioridade.** Risco muito alto, complexidade alta,
    prioridade P3/P4.
11. **Status.** TODO (medição primeiro).
12. **Critério de aceite.** Menos espera/mais throughput sem corrupção; stress
    SMP e `verify.sh` passam.

#### G21.3 — Semântica de erro e ordem do write-behind

1. **Problema/causa.** `wb_err` guarda o erro de um writeback diferido e o
   devolve em `wb_settle`; `close` faz flush. Qualquer mudança no buffer
   (G21.1) precisa manter a ordem "FAT → directory entry" e não perder erros.
2. **Arquivos/funções.** `kernel/fs/vfs.cst:492-527` (`wb_flush`, `wb_settle`),
   `:729-780` (`write_inner`), `:991-1008` (`close`).
3. **Evidência/confiança.** `[CÓDIGO]`.
4. **Benefício/workloads.** Confiabilidade, não throughput; é pré-requisito de
   G21.1.
5. **Implementação.** Documentar a invariante e cobri-la com testes antes de
   mudar o buffer. Não introduzir writeback assíncrono sem um mecanismo de
   completion/erro.
6. **Invariantes/regressões.** Nenhum dado perdido; erro reportado; ordem de
   metadados; close idempotente; O_TRUNC/frozen.
7. **Testes.** Disco cheio, I/O error simulado, close após erro, dois arquivos.
8. **Verificação/benchmark.** N/A; teste de correção.
9. **Dependências.** G21.1.
10. **Risco/complexidade/prioridade.** Risco alto, complexidade média,
    prioridade P2 (pré-requisito).
11. **Status.** TODO.
12. **Critério de aceite.** Testes de erro/ordem passam; nenhum dado perdido.

---

### G22 — Lock do filesystem: leituras longas segurando o `fs_lock` global

#### G22.1 — `vfs.read` segura o `fs_lock` por toda a leitura multi-cluster

1. **Problema/causa.** `vfs.read` adquire `fs_lock`, chama `read_inner`, que lê
   todos os clusters pedidos e só então solta. Um `read` de 1 MiB bloqueia
   open/stat/write de todos os outros processos, mesmo em arquivos diferentes.
2. **Arquivos/funções.** `kernel/fs/vfs.cst:1009-1014` (`read`), `:710-728`
   (`read_inner`), `kernel/fs/fat32.cst:164-206` (`vfs_read`).
3. **Evidência/confiança.** `[CÓDIGO]`; não há medição de duração do lock.
4. **Benefício/workloads.** Leitura de arquivos grandes concorrente com
   navegação/spawn; SMP.
5. **Implementação.** Opções:
   (a) fatiar a leitura em blocos de N clusters, soltando e reacquiring o lock
   entre blocos; o offset do arquivo é atualizado sob o lock, mas a cópia para o
   buffer do usuário pode ocorrer fora; o `hint` precisa ser preservado;
   (b) lock por volume (G21.2) + scratch por CPU;
   (c) ler em um buffer próprio e copiar para o usuário depois.
   A opção (a) é a menos invasiva, mas muda a atomicidade percebida: outra
   operação pode mudar o arquivo entre blocos. Isso é aceitável para POSIX
   (read concorrente com write é indefinido), mas precisa ser documentado e
   testado.
6. **Invariantes/regressões.** O offset do arquivo avança exatamente pelos bytes
   lidos; EOF/erro; não misturar dados de versões diferentes do arquivo se
   `chain_gen` mudar (revalidar); `fs_lock` sempre liberado em erro; nenhum
   scratch compartilhado fora do lock.
7. **Testes.** Ler 1 MiB enquanto outro processo faz open/stat/write; comparar
   conteúdo; teste de arquivo truncado durante a leitura; teste de erro; stress
   SMP.
8. **Verificação/benchmark.** Medir espera no lock e latência de open/stat
   durante uma leitura grande; A/B; exigir conteúdo consistente.
9. **Dependências.** G21.2, G5.1; teste de integridade.
10. **Risco/complexidade/prioridade.** Risco alto, complexidade média-alta,
    prioridade P3.
11. **Status.** TODO.
12. **Critério de aceite.** Latência de outras operações cai durante leitura
    grande; conteúdo correto; sem deadlock; testes de erro/truncamento passam.

#### G22.2 — Escrita/truncamento seguram o `fs_lock` por toda a cadeia

1. **Problema/causa.** `vfs.write`/`truncate` fazem todo o trabalho de
   read-modify-write, alocação/liberação de clusters e atualização de directory
   entry sob o lock global; escritas grandes bloqueiam todo o VFS.
2. **Arquivos/funções.** `kernel/fs/vfs.cst:1015-1020` (`write`),
   `:729-780` (`write_inner`), `kernel/fs/fat32_file.cst:81-280`.
3. **Evidência/confiança.** `[CÓDIGO]`; não medido.
4. **Benefício/workloads.** Cópia de arquivos, logs, download; SMP.
5. **Implementação.** Mais delicado que leitura: metadados e FAT precisam ser
   consistentes. Opções: agrupar em transações menores (alocar clusters em lote,
   escrever dados sem o lock? os dados do cluster podem ser escritos fora, mas a
   cadeia precisa estar estável); usar um lock por arquivo/inode e um lock de
   alocação; manter a ordem FAT→directory. Fazer depois de G21/G22.1 e com teste
   de crash/consistência.
6. **Invariantes/regressões.** Nenhum cluster perdido/vazado; tamanho e cadeia
   consistentes; dados escritos uma vez; erro reportado; ordem de metadados;
   nenhum deadlock.
7. **Testes.** Escritas concorrentes em arquivos diferentes; disco cheio; queda
   simulada; verificação de FAT/clusters livres; `verify.sh`.
8. **Verificação/benchmark.** Throughput de escrita concorrente e espera no
   lock; A/B; exigir integridade.
9. **Dependências.** G21.2, G22.1, G5.4.
10. **Risco/complexidade/prioridade.** Risco muito alto, complexidade alta,
    prioridade P4.
11. **Status.** TODO.
12. **Critério de aceite.** Escritas concorrentes mais rápidas e íntegras;
    nenhum vazamento de cluster; crash consistency test pass.

---

### G23 — Memória física: zeroing ineficiente e refill ocioso

#### G23.1 — Zeroing de páginas byte a byte

1. **Problema/causa.** Ver G6.1: `alloc_pages` e `pzero_refill_one` usam loop de
   byte. O PMM é a base de toda alocação; o custo aparece em commit de páginas,
   spawn e backbuffer.
2. **Arquivos/funções.** `kernel/mm/pmm.cst:1203-1206`, `:1285-1295`.
3. **Evidência/confiança.** `[CÓDIGO]`; não medido.
4. **Benefício/workloads.** Todo `ALLOC_ZERO`, especialmente ordens altas.
5. **Implementação.** `memzero` com `rep stosb`/palavras; ver G6.1.
6. **Invariantes/regressões.** Zero completo; sem OOB; contabilidade.
7. **Testes.** Ver G6.1.
8. **Verificação/benchmark.** Ver G6.1.
9. **Dependências.** G6.1 (mesmo patch).
10. **Risco/complexidade/prioridade.** Baixo/baixa, P1.
11. **Status.** TODO (duplicado de G6.1; implementar junto).
12. **Critério de aceite.** Ver G6.1.

#### G23.2 — Pool de 64 frames pré-zerados e refill de um frame por vez

1. **Problema/causa.** `PZERO_CAP=64` (256 KiB) e `pzero_refill_one` adiciona um
   frame por chamada, com dois `acquire_irq` e zeroing. Uma rajada de commits
   maior que 64 consome o pool e cai no zeroing inline; o idle pode não repor
   rápido o bastante. O refill também aloca/zeroa um frame por vez, com
   contenção no `pmm_lock`.
2. **Arquivos/funções.** `kernel/mm/pmm.cst:1164-1219` (`pzero_pool`,
   `pzero_refill_one`), `kernel/mm/pmm.cst` (idle loop que chama).
3. **Evidência/confiança.** `[CÓDIGO]`; não há medição de hit rate do pool nem
   de tempo de commit.
4. **Benefício/workloads.** Commit de muitas páginas (spawn, mmap, backbuffer),
   rajadas; idle refill.
5. **Implementação.** Medir hit rate e profundidade do pool. Se baixo, aumentar
   `PZERO_CAP` (ex.: 256/512, respeitando memória) e repor em lote
   (`pzero_refill_batch(n)`) no idle, com um limite; ou alocar ordem alta e
   fatiar. Não segurar `pmm_lock` durante zeroing.
6. **Invariantes/regressões.** `free_total` conta pool + buddy; frames do pool
   estão zerados; nenhum frame duplicado; o pool não pode esconder memória
   demais; IRQ-safe.
7. **Testes.** Smoke `pzero_smoke`; teste de rajada de N alocações e hit rate;
   teste de idle refill; contabilidade de `free_total`.
8. **Verificação/benchmark.** Hit rate e tempo de commit de 256 páginas; A/B.
9. **Dependências.** G6.1, G23.3.
10. **Risco/complexidade/prioridade.** Risco baixo-médio, complexidade baixa,
    prioridade P1/P2.
11. **Status.** TODO.
12. **Critério de aceite.** Hit rate sobe; commit em rajada mais rápido; zero
    correto; contabilidade consistente.

#### G23.3 — Custo/frequência do refill no idle

1. **Problema/causa.** O idle loop chama `pzero_refill_one`; se chamar com
   frequência demais, o próprio refill (alocar+zerar) consome CPU ociosa; se
   raramente, o pool seca. Não há medição da frequência ideal.
2. **Arquivos/funções.** `kernel/mm/pmm.cst:1191-1219`;
   `kernel/task/sched.cst` (idle loop; localizar a chamada com `rg
   pzero_refill_one`).
3. **Evidência/confiança.** `[CÓDIGO]`; a chamada existe, mas o custo não foi
   medido.
4. **Benefício/workloads.** Desktop ocioso e rajadas; trade-off CPU vs. latência.
5. **Implementação.** Instrumentar contagem de refills e tempo; ajustar o
   orçamento (ex.: repor até o cap, depois dormir; repor em lote quando o pool
   estiver abaixo de um limiar). Não repor quando o pool está cheio (já há
   checagem).
6. **Invariantes/regressões.** O idle não pode ficar em busy loop; o pool não
   pode secar em rajada; a contabilidade permanece.
7. **Testes.** Medir CPU ocioso e hit rate em 60 s; rajada após idle.
8. **Verificação/benchmark.** CPU% ocioso e hit rate; A/B.
9. **Dependências.** G23.2.
10. **Risco/complexidade/prioridade.** Risco baixo, complexidade baixa,
    prioridade P2 (medição).
11. **Status.** TODO (medição).
12. **Critério de aceite.** CPU ocioso não sobe; hit rate aceitável; sem rajada
    lenta.

---

### G24 — Stacks de thread: alocação excessiva e threads de renderização transitórias

#### G24.1 — `KSTACK_SIZE=32768` por thread, com guarda

1. **Problema/causa.** Cada thread tem 32 KiB de stack de kernel mapeada com
   guarda; 1000 threads = 32 MiB de RAM comprometida. O tamanho foi escolhido
   porque 8 KiB transbordava com buffers de 4 KiB na pilha; depois disso,
   `thr_io_buf` passou a alocar o buffer de I/O no heap, mas o stack continua
   32 KiB.
2. **Arquivos/funções.** `kernel/task/thread.cst:64-74` (comentário e
   `KSTACK_SIZE`), `kernel/task/sched.cst:183-185`, `:270-273`
   (`kvmap(KSTACK_SIZE, ...)`), `kernel/task/thread.cst:585-591`
   (`kstacks_bytes`).
3. **Evidência/confiança.** `[CÓDIGO]`; não há medição de uso real de stack por
   thread.
4. **Benefício/workloads.** Muitos threads/apps; memória. O ganho é RAM, não
   CPU; reduzir para 16 KiB economiza 16 MiB por 1000 threads.
5. **Implementação.** Milestone 1: medir high-water mark de cada stack (canário
   no topo ou amostragem de RSP em syscalls/interrupções), por tipo de thread
   (user, kernel, driver, idle). Milestone 2: se a folga for grande, reduzir
   para 16 KiB ou 24 KiB, mantendo o buffer de I/O no heap e revisando os
   caminhos que ainda usam arrays grandes na pilha (`rg '\[[0-9]+\]u8'`). Nunca
   reduzir sem watermark.
6. **Invariantes/regressões.** Nenhum stack overflow; guarda continua pegando
   overflow; paths de syscall/driver mais profundos cabem; SMP/IRQ na mesma
   pilha; `KSTACK_SIZE` é usado no `kvmap` e no cálculo de memória.
7. **Testes.** Watermark em boot, shell, wterm, rede, disco, spawn; stress de
   syscalls; teste de guarda (provocar overflow e ver #PF, sem corromper).
8. **Verificação/benchmark.** High-water mark p99 por tipo de thread; memória
   `kstacks_bytes`; A/B. Exigir margem de segurança (ex.: 25%).
9. **Dependências.** G2.1, G24.3; instrumentação.
10. **Risco/complexidade/prioridade.** Risco alto (corrupção se errar),
    complexidade média, prioridade P2 (medir primeiro).
11. **Status.** TODO (medição).
12. **Critério de aceite.** Se reduzir: watermark com margem, memória cai,
    nenhum overflow em stress. Se não: documentar o tamanho necessário.

#### G24.2 — Threads de renderização transitórias (não verificadas)

1. **Problema/causa.** O grupo menciona "transient render threads". A busca no
   userspace deste repositório não encontrou criação de thread por frame; há
   threads persistentes (histórico do wterm, drivers, idle). O toolkit externo
   pode criar threads; não foi verificado.
2. **Arquivos/funções.** `userspace/wm/*`, `userspace/apps/*` (busca por
   `create_thread`/`spawn`); `userspace/.caustic/deps/caustic-media` (externo).
3. **Evidência/confiança.** `[HIPÓTESE]`/inconclusivo. Não há evidência de
   thread transitória no código deste repo.
4. **Benefício/workloads.** Se existir, pode custar 32 KiB de stack + criação
   por frame; se não, N/A.
5. **Implementação.** Primeiro localizar: instrumentar `create_thread`/
   `create_user_thread_ex` e contar por segundo, com nome/tipo. Se houver thread
   por frame, substituir por pool persistente ou trabalho inline. Não criar
   threads para renderização sem medição.
6. **Invariantes/regressões.** Se houver pool, trabalho não pode ficar obsoleto;
   sincronização de frame; nenhum vazamento de stack.
7. **Testes.** Contagem de threads/s em desktop, wterm, files; teste de frame
   com pool.
8. **Verificação/benchmark.** Threads criadas/s e custo de spawn; A/B.
9. **Dependências.** G2.1, G24.1.
10. **Risco/complexidade/prioridade.** Risco médio (se existir), complexidade
    média, prioridade P2 (investigação).
11. **Status.** TODO (investigação); provável NOT_APPLICABLE neste repo.
12. **Critério de aceite.** Ou não há thread transitória (documentar), ou o pool
    reduz criação sem perder frames.

#### G24.3 — Custo de `kvmap`/guarda por spawn

1. **Problema/causa.** Cada spawn faz `vmm.kvmap(KSTACK_SIZE, KV_DATA,
   KV_GUARD, 0)`, que reserva VA, aloca páginas e mapeia; a guarda é VA, não
   RAM, mas o mapeamento custa. Com muitos spawns, isso aparece.
2. **Arquivos/funções.** `kernel/task/sched.cst:183-185`, `:270-273`,
   `kernel/mm/vmm.cst:755-832` (`kvmap`), `:921-992` (`kvunmap`).
3. **Evidência/confiança.** `[CÓDIGO]`; não medido.
4. **Benefício/workloads.** Spawn de apps, pipelines, shell.
5. **Implementação.** Cache de stacks por CPU: ao invés de `kvunmap` no reaper,
   devolver o stack ao cache e reutilizar no próximo spawn, com um cap. Cuidado
   com dados residuais (zerar ou não expor) e com a guarda. Alternativa: alocar
   stacks em lote. Medir primeiro.
6. **Invariantes/regressões.** Stack reutilizada não pode conter dados do thread
   anterior visíveis ao novo (zerar ou confiar que o novo não lê antes de
   escrever — não confiar); guarda continua; `kstacks_bytes` reflete o cache;
   reaper não faz double-free.
7. **Testes.** Stress de spawn/exit; verificar conteúdo inicial da stack;
   contagem de `kvmap`/`kvunmap`; memória.
8. **Verificação/benchmark.** Tempo de spawn e memória; A/B.
9. **Dependências.** G2.1, G24.1.
10. **Risco/complexidade/prioridade.** Risco médio-alto, complexidade média,
    prioridade P3.
11. **Status.** TODO (medição).
12. **Critério de aceite.** Spawn mais rápido/menos mapas; nenhum dado vazado;
    stress passa.

---

### G25 — Limites de resolução e capacidade: backbuffer, arrays fixos e truncamento silencioso

#### G25.1 — `wp_row[2048]` estoura se a largura da tela for >2048

1. **Problema/causa.** `wp_row` tem 2048 entradas `u32`. `wp_blit` escreve
   `s.wp_row[xx]` para `xx` de `x0` a `x1-1`, onde `x1 <= scr_w`. Se
   `scr_w > 2048`, o índice passa do array e corrompe globais adjacentes do
   compositor (`edge_anim`, `edge_last`, `ovl_on`, `ovl_rect`, `PROF`, `clip_*`,
   `kmap`, cursores — os campos declarados depois de `wp_row` em
   `comp_state.cst`). Não há checagem de largura.
2. **Arquivos/funções.** `userspace/wm/comp_state.cst:194` (`wp_row[2048]`),
   `userspace/wm/comp_wallpaper.cst:213-300` (`wp_blit`, escrita em
   `s.wp_row[xx]`).
3. **Evidência/confiança.** `[CÓDIGO]`: o limite é estático e não há guarda.
   Não foi testado em resolução >2048; o QEMU atual usa uma resolução menor.
4. **Benefício/workloads.** Correção, não performance: telas 2560×1440,
   3440×1440, 4K. Sem isso, o compositor pode corromper estado ou crashar.
5. **Implementação.** Opções:
   (a) alocar `wp_row` dinamicamente no boot (`scr_w` conhecido) e liberar;
   (b) dividir o blit em faixas de 2048 px, reutilizando a linha;
   (c) limitar `x1` a 2048 (errado: deixa o resto sem wallpaper).
   A opção (a) é a mais simples e correta; a (b) evita alocação. Adicionar
   `assert`/clamp defensivo. O mesmo vale para qualquer array indexado por
   `scr_w` (procurar `[2048]`/`[256]` no compositor).
6. **Invariantes/regressões.** Wallpaper cobre a tela inteira; nenhum acesso
   fora do array; memória liberada; dimensões ímpares; parallax; gamma.
7. **Testes.** Boot em 2560×1440 (ou resolução que o QEMU suporte), screenshot
   do wallpaper; teste com `wp_row` canário antes/depois; teste de resize (se
   houver).
8. **Verificação/benchmark.** Correção: nenhum canário alterado; pixels
   corretos. Performance: medir blit em 2560.
9. **Dependências.** Nenhuma; é o item de correção mais urgente do plano.
10. **Risco/complexidade/prioridade.** Risco baixo para corrigir, impacto
    crítico; prioridade P0.
11. **Status.** TODO (correção crítica).
12. **Critério de aceite.** Em largura >2048, wallpaper correto, canários
    intactos, sem crash; em larguras menores, pixels idênticos ao baseline.

#### G25.2 — Backbuffer de superfície limitado a 4 MiB contíguos e altura truncada

1. **Problema/causa.** `acquire_fb` calcula `want_pages = full_h * pitch / 4096`,
   limita a `BB_MAX_PAGES=1024` (4 MiB, ordem máxima do buddy) e calcula
   `h = npages*4096/pitch`, ou seja, o backbuffer cobre só as primeiras `h`
   linhas. Em 1920×1080×4 (8.3 MiB), `h` é ~546; a metade inferior não tem
   backbuffer. O compositor pode achar que tem a tela inteira e escrever fora,
   ou o present só cobre parte. É um limite silencioso.
2. **Arquivos/funções.** `kernel/drivers/surface.cst:15-18` (comentário),
   `:49` (`BB_MAX_PAGES`), `:81-129` (`acquire_fb`), `:130-153` (`blit_rect`),
   `:176-188` (`surf_mmap`).
3. **Evidência/confiança.** `[CÓDIGO]`; não há teste em resolução >4 MiB. O
   comentário admite a limitação "v0".
4. **Benefício/workloads.** Resoluções altas (1080p, 1440p, 4K). Sem correção,
   metade da tela pode não ser composta.
5. **Implementação.** Milestones:
   (1) backbuffer não contíguo: alocar `npages` páginas individuais (ou blocos),
   mapear página a página no kernel HHDM e no user VA; `Surface` guarda uma lista
   de PFNs ou usa `vmm_map_range` por página;
   (2) `blit_rect`/`present` continuam lineares no VA (o mapeamento é contíguo
   em VA, não em PA);
   (3) `surf_mmap` mapeia a lista, não um único phys range;
   (4) free de todas as páginas.
   Alternativa: usar 2 MiB pages (G20.1) para reduzir o número de PTEs, mas
   ainda pode faltar contiguidade física.
6. **Invariantes/regressões.** O holder vê um buffer linear do tamanho da tela;
   `present` blita a linha correta; `close` libera tudo; não vazar PFNs; VMA
   cobre o range; o compositor não escreve fora.
7. **Testes.** 1920×1080 e 2560×1440; primeiro frame; desenhar no rodapé;
   present de retângulo no fundo; close/reopen; verificar PFNs livres.
8. **Verificação/benchmark.** Aquisição, memória e pixels; A/B; exigir frame
   completo. Sem resolução alta disponível no QEMU, usar teste sintético de
   `acquire_fb` com dimensões maiores (se possível) e/ou unit test.
9. **Dependências.** G20.1/G20.2, G25.1, VMA.
10. **Risco/complexidade/prioridade.** Risco alto, complexidade alta,
    prioridade P2 (capacidade), mas é correção para telas altas.
11. **Status.** TODO.
12. **Critério de aceite.** Em 1920×1080/2560×1440, o backbuffer cobre a tela
    inteira, pixels corretos, sem OOB, free correto; em resoluções pequenas,
    idêntico.

#### G25.3 — Danos fixos: 8 no compositor, 16 no toolkit, 32 slots

1. **Problema/causa.** O compositor tem `dmg[32]` mas vira full-screen com 8
   (G7.3); o toolkit tem `MAX_RECTS=16` (G15.1). Em ambos, o excesso vira
   overdraw, não perda. São limites silenciosos de performance.
2. **Arquivos/funções.** `userspace/wm/comp_damage.cst:42`,
   `userspace/wm/comp_state.cst:160`, toolkit `window/damage.cst:15`.
3. **Evidência/confiança.** `[CÓDIGO]`.
4. **Benefício/workloads.** Cenas com muitos danos; ver G7.3/G15.1.
5. **Implementação.** Ver G7.3 e G15.1; medir a distribuição antes de mudar.
6. **Invariantes/regressões.** Nenhum dano perdido; arrays não transbordam.
7. **Testes.** Ver G7.3/G15.1.
8. **Verificação/benchmark.** Contagem de full/whole e área; A/B.
9. **Dependências.** G7.3, G15.1.
10. **Risco/complexidade/prioridade.** Baixo/média, P1/P2.
11. **Status.** TODO (duplicado; consolidar com G7.3/G15.1).
12. **Critério de aceite.** Ver G7.3/G15.1.

#### G25.4 — `IMG_CAP=4 MiB` limita imagens grandes

1. **Problema/causa.** `IMG_CAP` é 4 MiB; imagens maiores são recusadas ou
   truncadas? O limite existe para o carregador/segmento; não foi verificado o
   comportamento em todos os apps.
2. **Arquivos/funções.** `userspace/wm/comp_state.cst:55` (`IMG_CAP`), usos em
   `comp_wc.cst`/`wterm.cst` (procurar `IMG_CAP`).
3. **Evidência/confiança.** `[CÓDIGO]`; não há teste de imagem >4 MiB.
4. **Benefício/workloads.** Fotos/4K; capacidade, não CPU.
5. **Implementação.** Documentar o limite e a mensagem de erro; se o produto
   exigir, aumentar para o tamanho do segmento/backbuffer e tratar falha de
   alocação. Não aumentar sem revisar o protocolo de segmento.
6. **Invariantes/regressões.** Imagem inteira ou erro claro; sem truncamento
   silencioso; memória.
7. **Testes.** Imagem de 4 MiB, 4 MiB+1, 8 MiB; erro esperado.
8. **Verificação/benchmark.** N/A; teste de capacidade.
9. **Dependências.** G25.2, protocolo de segmento.
10. **Risco/complexidade/prioridade.** Baixo, P3.
11. **Status.** TODO.
12. **Critério de aceite.** Limite documentado e erro claro; se aumentado,
    imagem grande funciona sem corromper.

#### G25.5 — `MAX_WIN=64`, `Ptr[4]`, `vis[64/256]`, `dmg[32]`: limites silenciosos

1. **Problema/causa.** Vários arrays fixos limitam janelas, pointers e retângulos;
   quando estouram, o código pode ignorar/truncar. `MAX_WIN=64` e `Ptr[4]` são
   produtos; `vis` tem 256 mas o corte usa 64; `dmg` 32. O comportamento de
   estouro não é uniforme.
2. **Arquivos/funções.** `userspace/wm/comp_state.cst:57` (`MAX_WIN`), `:115`
   (`Ptr[4]`), `:160` (`dmg[32]`), `:273` (`vis[256]`),
   `userspace/wm/comp_scene.cst:371` (limite 64).
3. **Evidência/confiança.** `[CÓDIGO]`; não há teste de estouro.
4. **Benefício/workloads.** Muitas janelas/pointers; correção/robustez.
5. **Implementação.** Para cada limite, definir comportamento: recusar com erro
   claro (novo fd/janela) em vez de truncar; adicionar contador/log; alinhar
   `vis` ao limite real. Para `MAX_WIN`, se 64 não basta, aumentar arrays com
   cuidado (memória) ou usar lista dinâmica.
6. **Invariantes/regressões.** Nenhum acesso fora do array; recusa não deixa
   estado parcial; janelas existentes continuam.
7. **Testes.** Abrir 64/65 janelas; 4/5 pointers; 256 peças de vis; 32 danos;
   verificar erro e ausência de corrupção.
8. **Verificação/benchmark.** Correção; medir memória se aumentar.
9. **Dependências.** G25.1, G25.3.
10. **Risco/complexidade/prioridade.** Baixo/média, P1 (correção).
11. **Status.** TODO.
12. **Critério de aceite.** Limites documentados; estouro tratado sem corrupção;
    testes passam.

#### G25.6 — `Pbuf` de 2048 e MTU 1500

1. **Problema/causa.** Ver G14.4; 2048 é suficiente para 1518 + headers; jumbo
   não é suportado.
2. **Arquivos/funções.** `userspace/lib/netbuf/netbuf.cst:133-170`.
3. **Evidência/confiança.** `[CÓDIGO]`.
4. **Benefício/workloads.** Nenhum na MTU atual.
5. **Implementação.** N/A.
6. **Invariantes/regressões.** Não estourar.
7. **Testes.** Limite.
8. **Verificação/benchmark.** N/A.
9. **Dependências.** —
10. **Risco/complexidade/prioridade.** N/A.
11. **Status.** NOT_APPLICABLE.
12. **Critério de aceite.** Limite rejeitado corretamente.

---

### G26 — Boot logging: custo de serial, só se a medição confirmar gargalo

#### G26.1 — `serial.print` emite byte a byte, com lock/IRQ por byte

1. **Problema/causa.** `emit` adquire `serial_lock` e desliga IRQs para cada
   byte; `print`/`println` chamam `emit` por byte. O boot tem 38 linhas/1704
   bytes no log de baseline, então o volume é pequeno; o custo é 1704
   acquire/release + 1704 `outb` com espera de LSR. O `flush_locked` também
   espera o UART a cada byte. Pode ou não ser relevante no boot.
2. **Arquivos/funções.** `kernel/arch/serial.cst:257-330`
   (`putc_raw`/`flush_locked`/`emit`/`print`/`println`); log de baseline
   `build/night-logs/verify-postfix-live.log` com 1704 bytes/38 linhas (medido
   com `wc` nesta sessão).
3. **Evidência/confiança.** `[MEDIDO]` para o volume do log (1704 B/38 linhas);
   `[CÓDIGO]` para o custo por byte. Não há medição do tempo de boot atribuível
   ao serial.
4. **Benefício/workloads.** Boot e logs de runtime; se o UART é 115200 baud,
   1704 bytes levam ~148 ms no papel, mas o UART em QEMU pode ser mais rápido.
   Medir antes.
5. **Implementação.** Milestone 1: medir tempo de boot com serial ligado e
   desligado (se houver flag), ou contar ciclos em `serial.print`. Milestone 2:
   se relevante, montar a linha inteira no buffer e fazer um único lock/flush
   por linha (em vez de por byte), mantendo a atomicidade por linha e o
   histórico de panic. Não remover logs de boot sem decisão de produto.
6. **Invariantes/regressões.** Nenhuma linha pode ser intercalada/perdida;
   panic continua fazendo flush; a ordem por CPU; `\n` vira CRLF; o buffer de
   240 bytes não pode estourar.
7. **Testes.** Boot e comparação de log; panic simulado; SMP com logs
   concorrentes; medir tempo.
8. **Verificação/benchmark.** Tempo de boot (mediana de 3) com/sem serial e com
   o patch; contagem de locks; exigir log idêntico.
9. **Dependências.** Nenhuma.
10. **Risco/complexidade/prioridade.** Risco baixo, complexidade baixa,
    prioridade P3 (só se medido).
11. **Status.** TODO (medição).
12. **Critério de aceite.** Se o serial for gargalo: boot mais rápido e log
    idêntico; se não: NOT_APPLICABLE com números.

#### G26.2 — Metodologia para decidir se boot logging é gargalo

1. **Problema/causa.** O grupo explicitamente diz "only if measurements confirm
   a meaningful bottleneck". Sem uma linha de base, otimizar serial é chute.
2. **Arquivos/funções.** `scripts/verify.sh`, `scripts/qemu.sh`, logs seriais.
3. **Evidência/confiança.** `[MEDIDO]` volume; `[HIPÓTESE]` tempo.
4. **Benefício/workloads.** Boot.
5. **Implementação.** Criar um A/B controlado: mesma ISO, mesma máquina, 3
   boots com serial e 3 com um build que não emite logs de debug (se existir
   flag); medir tempo até `wm: ready`. Se a diferença for < ruído, encerrar.
6. **Invariantes/regressões.** Não alterar o log de panic; não esconder erros.
7. **Testes.** 3 boots por variante; marcadores.
8. **Verificação/benchmark.** Mediana/min/max do tempo até o marcador; A/B.
9. **Dependências.** G26.1.
10. **Risco/complexidade/prioridade.** Baixo, P3.
11. **Status.** TODO (medição).
12. **Critério de aceite.** Decisão documentada com números; se não for
    gargalo, G26.1 vira NOT_APPLICABLE.

#### G26.3 — Correção do buffer de linha e do flush de panic

1. **Problema/causa.** `emit` mantém um buffer por CPU e um "parking slot" para
   linhas de outro writer; um erro nessa lógica pode intercalar/perder linhas.
   O `flush` de panic precisa esvaziar o que está pendente.
2. **Arquivos/funções.** `kernel/arch/serial.cst:64-240` (buffers/parking),
   `:330-345` (`flush`/`flush_all`).
3. **Evidência/confiança.** `[CÓDIGO]`; o comentário descreve o problema de SMP
   e a solução.
4. **Benefício/workloads.** Diagnóstico, não performance.
5. **Implementação.** Nenhuma sem evidência de bug; manter a atomicidade.
6. **Invariantes/regressões.** Linhas inteiras por writer; panic flush; sem
   deadlock no lock.
7. **Testes.** SMP com logs concorrentes; panic; linha >240 bytes.
8. **Verificação/benchmark.** N/A.
9. **Dependências.** —
10. **Risco/complexidade/prioridade.** N/A.
11. **Status.** VERIFIED_DONE (pré-existente; lógica de parking/atomicidade).
12. **Critério de aceite.** Logs de SMP não se misturam; panic flush funciona.

---

## 5. Roadmap por risco e dependência

A ordem abaixo prioriza ganho pequeno e mensurável antes de mudanças
arquiteturais. Cada fase só começa quando a anterior tem testes e medição.

### Fase 0 — Correções e harness (P0)

1. **G25.1** — `wp_row[2048]` OOB: correção crítica, baixo risco.
2. **G25.5** — limites fixos: tratar estouro sem corrupção.
3. **G7.3 / G25.3** — limiar de 8 danos: medir e corrigir.
4. **G17.1** — ring copy com memcpy: baixo risco, ganho em IPC.
5. **G6.1 / G23.1** — zeroing com `rep stosb`.
6. **G6.2** — `copy_*_user`/netbuf/FAT com memcpy.
7. **G3.3 / G18.2** — wterm 4096: baixo risco.
8. **G16.1** — reconciliação do grid do files.
9. **Harness**: teste de integridade de arquivo, contadores de syscalls/pixels,
   captura de frame.

### Fase 1 — Ganhos medíveis de cópia e I/O (P1)

1. **G5.1** — coalescer clusters contíguos + memcpy.
2. **G14.1 / G14.3** — checksum/cópias de rede.
3. **G14.2** — TX memcpy (não zero-copy).
4. **G23.2 / G23.3** — pool de frames e refill.
5. **G7.5** — desk_blit word-wise.
6. **G7.4** — runs de texto/sombra, se o perfil mostrar.
7. **G26.1 / G26.2** — medir serial antes de mexer.

### Fase 2 — Compositor e desktop (P2)

1. **G7.1 / G7.2** — recorte de fundo/janelas opacas (precisa oráculo).
2. **G1.1 / G1.2 / G1.3** — animação, cobertura, parallax.
3. **G7.6** — limite de peças do `_vis_cut`.
4. **G25.2** — backbuffer >4 MiB (capacidade; depende de VMM/VMA).
5. **G16.2 / G16.4** — virtualização/miniaturas do files.

### Fase 3 — Scheduler, heap e VFS (P2/P3, alto risco)

1. **G2.1 / G24.3** — spawn: medir, depois cache/fora do lock.
2. **G24.1** — watermark de stack; reduzir só com margem.
3. **G12.1** — contenção do heap; magazines.
4. **G21.1 / G21.3** — pool de write-behind e semântica de erro.
5. **G21.2 / G22.1 / G22.2** — locks por volume/arquivo e leituras fatiadas.
6. **G5.4** — read-modify-write de escrita.

### Fase 4 — Arquitetura de memória (P3/P4)

1. **G11.2** — `PTE_GLOBAL` (antes de PCID).
2. **G11.3** — map_range/flush em lote.
3. **G20.1 / G20.2 / G20.4** — 2 MiB e backbuffer.
4. **G11.1** — PCID/ASID.
5. **G10.1 / G10.3** — TSC como clocksource.

### Fase 5 — Interrupções e rede avançada (P4)

1. **G19.1** — medir cadeia compartilhada.
2. **G19.2** — MSI/MSI-X com fallback.
3. **G14.2** — zero-copy TX (só com contrato de vida).

### Fase 6 — Externo (BLOCKED)

1. **G3.4** — scroll do `term.cst` (`../Caustic`).
2. **G15.1 / G15.2** — damage do toolkit (`caustic-media`).
3. **G16.3** — filtro do dirmodel (`caustic-media`).
4. **G17.3** — protocolo do WM (somente com versão nova).

### Dependências transversais

- Sem harness de integridade de arquivo, nenhum item de FS pode ser
  `VERIFIED_DONE`.
- Sem oráculo de frame, nenhum item visual pode alegar equivalência total.
- Sem medição de lock/stack, nenhum item de scheduler/memória pode ser
  justificado.
- G25.1 e G25.5 vêm antes de qualquer teste em resolução alta.
- G20.1 depende de G20.2 e G11.3; G11.1 depende de G11.2 e testes de TLB.
- G21/G22 dependem de testes de crash/consistência e de G5.4.
- G19.2 depende de um alocador de vetores e de cada driver.

---

## 6. Definição de pronto e gates

Para cada subitem, o agente deve anexar ao commit/relatório:

1. **Hipótese** e **medição de baseline** (números brutos).
2. **Patch mínimo** e arquivos alterados.
3. **A/B** com mediana/min/max e mesma configuração.
4. **Correção**: oráculo (pixels/hash/saída/contagem) e testes.
5. **Regressão**: `verify.sh` no SMP relevante; `test-shell-interaction.sh` e
   `test-clip-focus.sh` quando a área for terminal/WM.
6. **Limitações**: o que não foi testado, o que é estimativa.
7. **Status** atualizado em `PERFORMANCE_STATUS.md`.

Um item só é `VERIFIED_DONE` se:

- o código está no branch e compila;
- há evidência de correção (teste/oráculo) e, quando o objetivo é performance,
  há A/B com ganho medido ou uma razão estática incontestável (ex.: remoção de
  uma syscall que comprovadamente não tinha efeito);
- não há regressão conhecida;
- o commit não mistura refatoração lateral.

Um item é `BLOCKED` se a correção exigir repositório externo, hardware não
disponível, ou uma decisão de produto que o agente não pode tomar. O bloqueio
deve dizer exatamente o que falta e qual teste o desbloquearia.

Um item é `NOT_APPLICABLE` se a medição mostrar que o custo não existe ou é
ruído; a medição deve ser registrada, não apenas afirmada.

---

## 7. Riscos gerais e salvaguardas

- **Scheduler/memória/TLB:** qualquer mudança pode causar corrupção silenciosa.
  Exigir stress SMP 1/2/4, 20 repetições, e um teste de canário/poison.
- **Filesystem:** qualquer mudança pode perder dados. Exigir teste de
  integridade, disco cheio, erro de I/O e (se possível) queda simulada.
- **Compositor:** qualquer mudança pode quebrar pixels. Exigir captura e
  comparação; se não houver harness, não alegar equivalência.
- **Rede:** qualquer mudança pode perder pacotes. Exigir contagem e captura.
- **Interrupções/MSI:** qualquer mudança pode perder IRQs. Exigir fallback e
  contagem por dispositivo.
- **Externo:** não alterar `../Caustic`/`caustic-media` sem autorização; marcar
  BLOCKED e documentar.

---

## 8. Lacunas de informação que um agente novo deve resolver antes de codar

1. O documento completo da auditoria original não existe; os 26 títulos são a
   única estrutura recuperada.
2. Não há, neste repositório, um benchmark de boot documentado além dos
   marcadores seriais; o tempo até `wm: ready` precisa ser medido.
3. Não há teste de integridade de arquivos documentado; criar antes de G5/G21/G22.
4. Não há oráculo de framebuffer documentado para o compositor; criar antes de
   G1/G7.
5. Não há contador de contenção de `fs_lock`/`heap_lock`; criar antes de
   G12/G21/G22.
6. Não há watermark de stack; criar antes de G24.
7. Não há medição de custo de HPET/TSC; criar antes de G10.
8. Não há inventário de uso de MSI no hardware alvo; verificar antes de G19.2.
9. Não há teste em resolução >2048/>4 MiB; criar antes de G25.1/G25.2.
10. Não há confirmação de que `caustic-media`/`term.cst` podem ser alterados;
    perguntar antes de G3.4/G15/G16.3.

---

## 9. O que **não** fazer

- Não “otimizar” sem baseline e sem A/B.
- Não trocar semântica por ganho (ex.: não remover zeroing de segurança sem
  provar que todo byte é sobrescrito).
- Não mudar ABI/protocolo para reduzir syscalls sem versão e clientes.
- Não usar `smp 1` como única prova de uma mudança de concorrência.
- Não marcar como PASS com base em `tail`/`grep` de wrapper; validar o status
  real e o artefato.
- Não commitar instrumentação temporária.
- Não fazer merge/rebase/push.
- Não iniciar Round 2 de código antes de o usuário aprovar este plano.

---

Fim do plano. O inventário de status item a item está em
`PERFORMANCE_STATUS.md`.

