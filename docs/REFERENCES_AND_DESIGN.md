# Unveil — Referências, Pilares de Design e Arquitetura de Sistemas

Este documento consolida os pilares de design, padrões de engenharia e referências da indústria aplicados na evolução arquitetural do **Unveil** (Godot 4.7 / GDScript 2.0), baseados nas especificações auditadas de **Claude-Code-Game-Studios** e no kit de 20 referências indie curado por **@jiege2288**.

---

## 1. Pilares Aplicados das Skills do Claude-Code-Game-Studios

### 1.1 `platformer` — Resposta de Movimento e Câmera
- **Responsividade acima de inércia punitiva**: Coyote Time (`0.12s`), Jump Buffering (`0.12s`) e Dash com recarga escalável pelo upgrade de *Vigor* (`0.65s → 0.50s → 0.35s`).
- **Câmera disciplinada**: Limites explícitos (`camera_limit_*` + `limit_smoothed = true`) configurados por `LevelBase`, evitando vazamento visual fora dos tiles.
- **Introdução respeitosa**: `CameraIntroPan` apresenta a silhueta da fase apenas na primeira visita (via `GameState.has_intro_played`), e pode ser pulada a qualquer instante (`Espaço`, `Enter`, `E`, `Esc` ou clique) com transição suave de `0.22s` (`TRANS_CUBIC / EASE_OUT`) para o jogador.

### 1.2 `soulslike` — Fogueiras, Progressão e Atmosfera
- **Fogueiras como âncoras de ritmo**: Ativar uma fogueira (`LevelBase.set_checkpoint`) salva a posição e o estado global, restaura vida completa e notifica via toast o acesso ao **Altar de Melhorias (`[U]`)**.
- **Morte justa e limpa**: `LevelBase._on_player_died()` registra a morte em telemetria, bloqueia abertura acidental do `PauseMenu`, pausa a simulação enquanto a `DeathScreen` (`PROCESS_MODE_ALWAYS`) executa e realiza respawn com transição suave.
- **Narrativa ambiental (Lore)**: Até `6` relíquias colecionáveis (`GameState.discover_lore`), cada uma recompensando o jogador na 1ª descoberta com `+2 Fragmentos Lunares`, SFX místico dedicado (`"lore"`) e toast informativo.

### 1.3 `team-combat` — Impacto, Clareza e Escalonamento
- **Game Feel em camadas**:
  - **Hitstop seguro por geração (`EffectsManager.hitstop`)**: Contador monotônico `_hitstop_generation` + monitoramento de troca de cena garante que `Engine.time_scale` nunca fique travado em câmera lenta.
  - **Camera Shake baseado em Trauma (`EffectsManager.shake`)**: Acumula trauma em `[0, 1]` e aplica deslocamento proporcional a `trauma²` em 2 eixos desacoplados com frequências irracionais, somando/subtraindo apenas seu delta sobre `camera.offset` para não conflitar com *look-ahead*.
  - **Sistema de Combo**: Acertos consecutivos dentro da janela de `4.5s` incrementam o multiplicador (`1.0x → 2.0x`) e sobem progressivamente o pitch do SFX `"combo_up"` via `AudioManager.play_sfx_pitched()`.

### 1.4 `team-ui` — Desacoplamento, Legibilidade e Acessibilidade
- **HUD orientada a sinais**: `GameState` expõe `coins_changed`, `upgrades_changed`, `combo_changed`, `toast_requested`, `player_hud_updated`, `lore_updated` e `upgrade_menu_requested`, eliminando acoplamento direto entre gameplay e widgets de UI.
- **Acessibilidade nativa**: `screen_shake_enabled` e `reduced_flashes` persistem em `user://savegame.cfg` (seção `[settings]`), são preservados ao iniciar um Novo Jogo e atuam em tempo real sobre `EffectsManager`.

### 1.5 `team-level` — Composição de Fase e Paisagem Sonora
- **Modularidade em `LevelBase`**: Cada fase herda `LevelBase` e configura `save_section`, `level_title`, `music_track`, `ambience_track`, `camera_limit_*` e `ambient_tint` (gerenciando `CanvasModulate` automaticamente quando diferente de branco puro).
- **Paisagem sonora em 3 camadas (`AudioManager`)**:
  1. Música principal em loop com crossfade suave (`unveil_theme.ogg`, `boss_theme.ogg`).
  2. Camada ambiente noturna dedicada (`noite.ogg`) vinculada a `music_volume` com atenuação de `-14 dB`.
  3. Pool circular de `12` `AudioStreamPlayer` para SFX em disco + `12` efeitos sintetizados proceduralmente em memória (PCM 16-bit mono `22050 Hz` com *soft-clip* `tanh` e fade anti-clique).

### 1.6 `godot-gdscript-specialist` & `engine-code.md` — Padrões de Código
- **Tipagem estática estrita** em variáveis, parâmetros e retornos de função em todo o núcleo (`scripts/core/`).
- **Direção de dependência limpa entre Autoloads**: `AudioManager` ← `GameState` ← `EffectsManager` (lookup seguro via `/root/EffectsManager` quando necessário em `GameState` para evitar ciclos).
- **Limpeza determinística**: partículas one-shot (`spawn_burst_particles`) combinam sinal `finished` com *fallback tween*, textos flutuantes se destroem ao concluir o tween, e `EffectsManager._exit_tree()` restaura `Engine.time_scale` e offset da câmera.

---

## 2. Modelagem Matemática de Sistemas (`systems-designer`)

### 2.1 Economia de Fragmentos Lunares e Upgrades

Orçamento projetado de **~25 a 35 Fragmentos Lunares** ao longo das 3 fases (moedas persistentes + inimigos + bônus de `6 × 2 = 12` fragmentos das relíquias de Lore). Custo total máximo de todos os upgrades: `(4+8) + (4+8) + (5+9) = 38` fragmentos — forçando escolhas significativas de build em uma primeira run e premiando exploração completa.

#### Dano e Velocidade de Ataque (Lâmina Lunar)
$$\text{damage} = 1 + \text{blade\_level}, \qquad \text{attack\_speed\_scale} = 1.0 + 0.14 \times \text{blade\_level}$$

| Símbolo | Tipo | Intervalo | Descrição |
|---|---|---|---|
| `blade_level` | `int` | `0–2` | Nível atual do upgrade `"blade"` (custos `[4, 8]`) |
| `damage` | `int` | `1–3` | Dano base por golpe do jogador |
| `attack_speed_scale` | `float` | `1.00–1.28` | Escala de velocidade da animação de ataque |

- **Intervalo de saída**: Limitado a `[1, 3]` de dano e `[1.00, 1.28]` de velocidade (`clampi` no load e `mini(..., 2)` na compra).
- **Exemplo**: Em `blade_level = 2`, cada golpe causa `3` de dano com `+28%` de velocidade.

#### Lanterna do Véu (Dreno e Bateria)
$$\text{drain\_mult} = 1.0 + 0.32 \times \text{lantern\_level}, \qquad \text{battery\_max} = 100.0 + 35.0 \times \text{lantern\_level}$$

| Símbolo | Tipo | Intervalo | Descrição |
|---|---|---|---|
| `lantern_level` | `int` | `0–2` | Nível atual do upgrade `"lantern"` (custos `[4, 8]`) |
| `drain_mult` | `float` | `1.00–1.64` | Multiplicador de quebra de escudo de luz (`LightArmor`) |
| `battery_max` | `float` | `100.0–170.0` | Capacidade máxima de bateria da lanterna |

- **Intervalo de saída**: Limitado a `[1.00, 1.64]` e `[100.0, 170.0]`.
- **Exemplo**: Em `lantern_level = 1`, a bateria sobe para `135.0` e o dreno de escudos acelera em `+32%`.

#### Vigor Sombrio (Vida Máxima e Dash)
$$\text{max\_health} = 3 + \text{vigor\_level}, \qquad \text{dash\_cooldown} = \max(0.32,\; 0.65 - 0.15 \times \text{vigor\_level})$$

| Símbolo | Tipo | Intervalo | Descrição |
|---|---|---|---|
| `vigor_level` | `int` | `0–2` | Nível atual do upgrade `"vigor"` (custos `[5, 9]`) |
| `max_health` | `int` | `3–5` | Quantidade máxima de corações do jogador |
| `dash_cooldown` | `float` | `0.35–0.65` (piso `0.32`) | Tempo de recarga do dash em segundos |

- **Intervalo de saída**: Limitado a `[3, 5]` corações e piso absoluto `0.32s` contra spam infinito.
- **Exemplo**: Em `vigor_level = 2`, o jogador possui `5` corações e dash a cada `0.35s`.

### 2.2 Multiplicador de Combo
$$\text{combo\_mult} = 1.0 + \min(\text{combo\_count},\; 10) \times 0.1$$

| Símbolo | Tipo | Intervalo | Descrição |
|---|---|---|---|
| `combo_count` | `int` | `0–∞` | Acertos/abates encadeados em janela de `4.5s` |
| `combo_mult` | `float` | `1.0–2.0` | Multiplicador ativo de combo |

- **Intervalo de saída**: Limitado em `[1.0, 2.0]` para evitar explosão exponencial de pontuação.
- **Exemplo**: Com `combo_count = 6`, `combo_mult = 1.6x` e o pitch de `"combo_up"` sobe para `1.31`.

### 2.3 Trauma-Based Camera Shake
$$\text{offset}(t) = \text{trauma}^2 \cdot \bigl(A_x \cdot n_x(t),\; A_y \cdot n_y(t)\bigr)$$

| Símbolo | Tipo | Intervalo | Descrição |
|---|---|---|---|
| `trauma` | `float` | `0.0–1.0` | Intensidade acumulada, decaindo linearmente por `_trauma_decay` |
| `A_x, A_y` | `float` | `14.0 px, 12.0 px` | Amplitude máxima por eixo |
| `n_x, n_y` | `float` | `[-1.0, 1.0]` | Soma harmônica determinística em frequências irracionais desacopladas |

- **Intervalo de saída**: `[-14, 14]` px em X e `[-12, 12]` px em Y; `0` se `GameState.screen_shake_enabled == false`.
- **Exemplo**: Golpe leve (`trauma = 0.30`) gera `trauma² = 0.09` (`~1.2 px` sutil); golpe de boss (`trauma = 0.90`) gera `trauma² = 0.81` (`~11 px` visceral).

### 2.4 Pontuação e Rank Final (`GameState.calculate_run_rank`)
$$\text{score} = \max\Bigl(0,\; 1000 + 80 E + 55 C_{\max} + 140 L + 25 M + 90 U + \max(0, 600 - T) - 180 D\Bigr)$$

| Símbolo | Tipo | Intervalo | Descrição |
|---|---|---|---|
| `E` | `int` | `0–∞` | `enemies_defeated` |
| `C_max` | `int` | `0–∞` | `max_combo` alcançado na run |
| `L` | `int` | `0–6` | Relíquias de Lore descobertas |
| `M` | `int` | `0–∞` | Fragmentos Lunares restantes |
| `U` | `int` | `0–6` | Total de níveis de upgrades comprados |
| `T` | `int` | `0–∞` | `run_time_seconds` (bônus para runs `< 10 min`) |
| `D` | `int` | `0–∞` | `deaths_count` |

- **Classificação**: `S` (`score >= 2200` e `D <= 2`), `A` (`>= 1500`), `B` (`>= 900`), `C` (`< 900`).
- **Exemplo**: Run com `E=10, C_max=7, L=4, M=6, U=3, T=300s, D=1` → `1000 + 800 + 385 + 560 + 150 + 270 + 300 - 180 = 3285` → **Rank S**.

---

## 3. Mapa do Kit de 20 Referências Indie (`@jiege2288`) no Unveil

| # | Referência | Aplicação Concreta no Unveil |
|---|---|---|
| 1 | **Game Programming Patterns** (`gameprogrammingpatterns.com`) | *Observer* (sinais em `GameState`), *Object Pool* (`AudioManager` com 12 players), *State / Generation Guard* (hitstop seguro e transições reentrancy-safe). |
| 2 | **Easings.net** (`easings.net`) | `TRANS_CUBIC / EASE_OUT` em floating text e skip de câmera; `TRANS_BACK / EASE_OUT` no pop de números; `TRANS_SINE / EASE_IN_OUT` em fade-to-black e pan de introdução. |
| 3 | **Game Accessibility Guidelines** (`gameaccessibilityguidelines.com`) | Alternadores persistentes `screen_shake_enabled` e `reduced_flashes` (filtro de luminância + redução de 75% do alfa), introdução pulável e feedback redundante (visual + sonoro). |
| 4 | **GDC Vault Free** (`gdcvault.com/free`) | Squirrel Eiserloh (*Juicing Your Cameras With Math* — `trauma²` em 2 eixos) e Jan Willem Nijman (*The Art of Screenshake* — hitstop + partículas + flash breve). |
| 5 | **The Book of Shaders** (`thebookofshaders.com`) | Base para shaders 2D de flash de dano, vinheta noturna e aura de luz na Onda 2 (com suporte a texturas radiais suaves via `EffectsManager.get_radial_light_texture`). |
| 6 | **Lospec** (`lospec.com`) | Harmonia cromática gótica/lunar (azuis noturnos, ouro lunar `#E0C773`, ciano espectral `#8CE6FF`, carmesim de perigo) nos toasts, partículas e `ambient_tint`. |
| 7 | **Game UI Database** (`gameuidatabase.com`) | Hierarquia de HUD limpa, toasts não-intrusivos no topo, prompt discreto de skip no canto inferior direito e separação clara entre PauseMenu e Altar de Melhorias. |
| 8 | **Red Blob Games** (`redblobgames.com`) | Funções suaves de interpolação, falloff radial cúbico para `PointLight2D` e leitura geométrica de limites de `TileMapLayer`. |
| 9 | **Game-Icons.net** (`game-icons.net`) | Linguagem iconográfica de alta silhueta (lâmina, lanterna, coração/vigor, lua/fragmento) para o Altar de Melhorias e HUD na Onda 2. |
| 10 | **SFXR / Síntese Procedural 16-bit** | `AudioManager._generate_procedural_sfx()` sintetiza 12 SFX em PCM 16-bit mono com envelopes exponenciais, ruído filtrado e arpejos harmônicos sem dependência de arquivos externos. |
| 11 | **Godot Engine Docs (4.x)** (`docs.godotengine.org`) | Uso idiomático de `Tween`, `GradientTexture2D (FILL_RADIAL)`, `AudioStreamWAV`, `ConfigFile`, `CanvasModulate` e `PROCESS_MODE_ALWAYS`. |
| 12 | **GMTK / Game Maker's Toolkit** | Clareza de telegráficos de combate, ritmo de fogueiras como micro-objetivos e recompensas imediatas de exploração (Lore → +2 Fragmentos). |
| 13 | **Celeste & Hollow Knight Feel Studies** | Coyote time, jump buffer, micro-hitstop de `45ms`, feedback tátil de aterrissagem e economia compacta de upgrades. |
| 14 | **Audio Design Desk / Layered Soundscapes** | Separação entre música adaptativa (`menu`/`level`/`boss`), cama ambiente noturna (`-14 dB`) e variação de pitch para evitar fadiga auditiva. |
| 15 | **Kenney / OpenGameArt Prototyping Ethos** | Degradação graciosa: se um asset de disco ou cena opcional (`upgrade_menu.gd`) não existir, o sistema continua estável sem travar. |
| 16 | **Refactoring Guru / SOLID em Jogos** | Responsabilidade única por autoload (`AudioManager` = som, `GameState` = estado/persistência, `EffectsManager` = VFX/câmera/transição). |
| 17 | **Color Oracle / Contraste WCAG** | Contornos escuros (`outline_size = 4`, sombra projetada) em todos os textos dinâmicos (`spawn_floating_text`, prompt de skip) para leitura sobre qualquer fundo. |
| 18 | **Itch.io Indie Polish Checklists** | Menu de pausa bloqueado durante morte, transição fade-to-black anti-duplo-clique, resumo de save no menu e rank de encerramento com estatísticas da run. |
| 19 | **2D Lighting Best Practices** | Cache único de texturas radiais (`get_radial_light_texture`) para evitar `PointLight2D` invisível por `texture == null` e eliminar alocações repetidas. |
| 20 | **Telemetry & Balance Sheets** | Estatísticas persistidas (`run_time_seconds`, `enemies_defeated`, `deaths_count`, `max_combo`) viabilizando ajuste fino de curva de dificuldade entre as 3 fases. |
