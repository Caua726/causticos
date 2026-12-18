# CausticOS — relatório final da campanha de performance

Branch: `agent/night-os`, worktree `.agent-night-os`. Nada foi mergeado nem
pushado. A especificação é o `PERFORMANCE_MASTER_PLAN.md`; o estado item a item,
com evidência por linha, fica no `PERFORMANCE_STATUS.md`. Este arquivo resume os
resultados.

## Estado final do backlog

| Estado | Itens |
|---|---:|
| VERIFIED_DONE | 34 |
| NOT_APPLICABLE (medido ou argumentado no código) | 39 |
| BLOCKED (bloqueio concreto registrado) | 8 |
| TODO / IN_PROGRESS | 0 |

Todo item do plano foi revisitado e classificado. `NOT_APPLICABLE` sempre traz
uma medição (`[MEDIDO]`, em builds temporários com timers TSC marcados
`MEAS-TEMP`, removidos antes de qualquer commit) ou um argumento escrito a
partir do código atual.

## Ganhos medidos

| Área | Antes | Depois | Commit |
|---|---|---|---|
| Posse do `fs_lock` num workload de 29 s | 11,5–12,3 s | 1,3–2,2 s | `b550fdd` (G5.1) |
| Spawn de 8–9 programas | ~3,9 s | 0,10–0,26 s | `b550fdd` |
| Leitura sob lock, a mais longa | 2,25 s | 32–77 ms | `b550fdd` |
| `cp` de 1 MiB (posse máx. do lock) | — | 53 ms; cópia ~1 s de ponta a ponta | `3e236c3` (G5.4) |
| `current_time_ns` | 31 µs (20% da CPU no workload) | 12,9 µs (7,7%) | `74ea943` (G10.1a) |
| Present do kernel, desktop parado | 250 ms/s | 5,3 ms/s | `468e04d` |
| Desktop parado, CPU total | ~73% | ~48% | present + blit |
| Compose de fundo por pixel (com gama) | — | −15 a −25% | `4d07e2a` (G7.5) |
| Saída no terminal (G3.3/G18.2) | — | ~2,3× mais rápido | `228d518` |
| Busca no files, pasta de 1000 arquivos | 171–202 ms/tecla | 26–38 ms/tecla | `5e56543` |
| `grid_build` do files (1000 entradas) | 2,1–23,7 ms | 0,01–0,05 ms | `133c74c`, `756b620` |
| `arrange` da grade do files | 49,5 ms médio | 1,8 ms médio | `756b620` |
| Tiles vivos na grade (1000 entradas) | 1000 | 30–40 | `756b620` |

Também entraram cópias e zeramentos com o string engine (`rep movsb/stosb`) no
PMM, nos rings de IPC, no copy_from/to_user, no FS/loader, na rede e no netbuf.
Em cada caso há smoke ou teste específico que passa. Em parte deles o A/B de
throughput não foi medido isoladamente, e isso está anotado na linha do item.

## Correções de capacidade (não só velocidade)

- **G25.1** `632408b`: a linha de rascunho do wallpaper agora cobre 8192 px
  (antes 2048, com escrita fora do array em telas largas).
- **G25.2/G20.4** `777d40c` + `adea082`: em 1920×1080 o WM recebia h=546, com
  metade da tela sem desktop. Acima de 4 MiB o backbuffer passou a ser uma lista
  de páginas, e o WM vê h=1080. O `mkiso.sh` ganhou `--resolution`.

## Bug que eu introduzi e corrigi

O `9e24797` (fast path do blit 1:1, G7.5) trocava vermelho e azul. A
"equivalência estática" que registrei na época estava errada. O `4d07e2a`
corrige, e o oráculo `blitt` (`e1c51c4`, agora na suíte) prova a correção:
reprova o código antigo (407/407 pixels errados nos casos 1:1 sem gama) e aprova
o novo.

## Testes novos

- `blitt`: blit do fundo conferido pixel a pixel (na suíte do userspace).
- `scripts/test-fs-read.sh`: 13 tamanhos em volta de cluster e rajada, cadeias
  intercaladas, leitura de offset não alinhado, `cp` contíguo e fragmentado
  comparados byte a byte, e listar → criar → listar (invalidação do cache de
  diretório).
- `scripts/test-wterm-output.sh`: rajada de 30 000 linhas drenada; o terminal
  continua respondendo (oráculo pelo clipboard).
- `scripts/bench-desktop.sh`: custo do desktop por fase (precisa de `PROF=1`).
- `nett`: `test_netbuf_bulk`.

## Verificação final (build limpo)

- Kernel, todos os alvos do userspace e ISO: build rc=0.
- `test-userspace.sh`, numa passada só: **32 passed, 0 failed** (249 s). Uma
  rodada anterior deu 30/32 porque a cota do `/tmp` estava cheia: `ttyhold` e
  `record` não conseguiam gravar seus arquivos lá. Os testes da suíte que
  tinham `/tmp` fixo no código agora respeitam o `TMPDIR` (`c218524`,
  `5b84fee`), como os outros já faziam.
- `verify.sh`: 6/6 com smp 1 e 6/6 com smp 2.
- `test-fs-read` PASS (`FS_COPY_1MIB_S=0,99`), `test-wterm-output` PASS
  (`WTERM_OUTPUT_SETTLE_S=0,31`), `test-clip-focus` PASS, `test-fat-two` PASS.
- Mais cedo, com o cache de diretório: selftest fat32/vfs (58 PASS, 0 falhas),
  `test-shell-net` PASS.
- Plano × status cruzados por script: 81 IDs de item no plano, 81 linhas no
  status, nenhum faltando.
- Revisão independente (Reviewer só leitura) dos commits do cache de diretório
  e da grade do files: nenhum bug encontrado (detalhes no fim do status).

## G16.4 medido

Pasta de 60 PNGs 800×600 na grade, rolada até o fim e de volta (build com
timers MEAS-TEMP):
- paint por tile ~20 µs;
- decodificação fora do paint, uma vez por imagem;
- RSS do files 35,6 → 41,5 MB com 60 miniaturas (~0,1 MB cada), limitado a 512
  por pasta e liberado ao trocar de pasta.

A hipótese do plano (decodificar no paint) não se confirmou: NOT_APPLICABLE.
Achado novo, **G29**: cada miniatura leva ~204 ms (máx. 265 ms) para ser
decodificada no laço principal do app, então a UI pode demorar até ~0,25 s para
responder enquanto uma pasta de fotos gera miniaturas. Corrigir pede uma thread
ou decodificação incremental, e o decodificador PNG fica no `caustic-media`
(externo): BLOCKED, registrado para decisão.

## Bloqueios (8)

| Item | Bloqueio concreto |
|---|---|
| G1.2 backdrop | ~26 ms por quadro (imagem/chão 13,3 ms, luz 11,7 ms); reduzir de verdade muda o visual: decisão de produto |
| G3.4 scrollback | O código está em `../Caustic` (repo externo, sem autorização) |
| G15.1, G15.2 damage do toolkit | O código está em `caustic-media` (externo) |
| G16.3 releitura da pasta por tecla | `caustic-media`; o custo foi mitigado no kernel (`5e56543`, ~6× menor) |
| G19.2 MSI | O ganho máximo é <1% de CPU (medido em G19.1); mudança arquitetural que só se valida em hardware real |
| G20.1, G20.2 páginas de 2 MiB | O ganho seria em TLB, que não dá para medir no guest (sem PMU) |

A parte G10.1b (TSC como relógio) fica registrada junto ao G10.1: o KVM daqui
não expõe invtsc, então só dá para validar em hardware real.

## Achados fora do escopo de performance

- **G27**: o launcher às vezes perdia o HELLO do WM; resolvido como efeito do
  G5.1.
- **G28**: uma linha digitada no shell se perdeu em 1 de 9 execuções, no momento
  em que um job começava ou terminava. É entrega de input, não FS. Não
  reproduzido de forma determinística; o fs-read agora digita só depois do
  marcador anterior.

## Limitações

- A grade do files foi medida com 1000 entradas, não com 10 000; as miniaturas,
  com 60 fotos sintéticas.
- A grade não rola até o cursor quando ele anda pelo teclado (não existia
  antes; o Reviewer apontou, mas não é regressão).
- 1440p/4K não foram testados (1080p e 720p sim).
- Vários ganhos de cópia por string engine não têm A/B de throughput isolado; a
  correção está coberta pelos testes.
- **Disco:** os testes desta campanha guardam artefatos de propósito, e deixaram
  ~4,7 GB em `/tmp/causticos-*` (o `/tmp` é tmpfs, ou seja, RAM). Isso estourou
  a cota do usuário no `/tmp`. Nada foi apagado. A tentativa de mover os
  artefatos para disco foi negada, então eles continuam lá para o usuário
  decidir. As últimas execuções usaram `TMPDIR=/var/tmp/cno.QJo1`, que também
  ficou guardado.
