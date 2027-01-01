# Unveil

Jogo 2D de ação, exploração e plataforma gótico-lunar desenvolvido na **Godot Engine 4.7** (GDScript 2.0, renderer `Mobile`, pixel art + iluminação HDR 2D), evoluído a partir do projeto base `PedroDuarte123/trabalho-cg`.

> Para a arquitetura detalhada, pilares de design, fórmulas matemáticas de balanceamento e referências técnicas adotadas, consulte [`docs/REFERENCES_AND_DESIGN.md`](docs/REFERENCES_AND_DESIGN.md).

## Mecânica Principal
Explore três biomas sombrios empunhando sua **lanterna direcional** (com oclusão real por paredes e gerenciamento de bateria/foco) para revelar, conter e drenar a **armadura de sombra (`LightArmor`)** de inimigos e chefes — abrindo janelas de atordoamento e vulnerabilidade para golpes corpo a corpo e combos encadeados.

## Recursos Implementados
- **Movimento, Combate & Game Feel:** aceleração/desaceleração responsivas, **pulo de altura variável** com *apex hang-time*, **Coyote Time** (`0.12s`), **Jump Buffering** (`0.12s`), **Dash** (`Shift`) com breve invulnerabilidade e *afterimages*, **Parry** nos frames iniciais do ataque (deflete golpes e Almas do Véu, recarrega `+25` bateria e carrega um **Contra-Ataque Crítico de `1.5x` dano** com aura/faíscas diegéticas em pixel art), *squash & stretch*, partículas de impacto, **Hitstop** seguro por geração e **Camera Shake** baseado em trauma (`EffectsManager`).
- **Espada Lunar / Lanterna (`FlashlightDummy` × `LightArmor`):** textura do cone cacheada, oclusão por paredes (`occluder_collision_mask`), **caminhada lenta tática (`35%` velocidade)** durante a canalização no chão com cancelamento direto para Ataque (`LMB`) ou Dash (`Shift`), consumo de bateria com recarga automática, alerta visual/flicker abaixo de `25%` e superaquecimento com VFX puramente em pixel art (sem texto flutuante); drena o Véu dos inimigos com tremor progressivo, partículas, barra diegética e quebra explosiva.
- **Altar de Melhorias (`[U]` nas Fogueiras):** progressão direta de **1 Ponto de Ascensão e 1 melhoria por fase** (com indicador dourado discreto no HUD e na fogueira enquanto disponível), distribuível em 3 trilhas (níveis `0 → 2`):
  - **Lâmina do Alvorecer (`blade`):** dano `1 → 2 → 3` e velocidade de corte `+14%/nível`.
  - **Lente Lunar (`lantern`):** bateria máxima `100 → 135 → 170` e dreno de Véu `+32%/nível`.
  - **Vigor do Véu (`vigor`):** vida máxima `3 → 4 → 5` corações e recarga de Dash `0.65s → 0.50s → 0.35s`.
- **Inimigos com FSM & Boss em 2 Fases:**
  - **Esqueleto:** patrulha com proteção contra penhascos, percepção por linha de visão (LOS), golpes normal e pesado telegrafados, lentidão pesada (`25%` velocidade) sob a luz e atordoamento ao quebrar o Véu (`2.4`).
  - **Morcego (`Bat`):** emboscada aérea com navegação por 3 raios de desvio de obstáculos, mergulho preditivo telegrafado, lentidão sob a luz e quebra ágil do Véu (`1.0`).
  - **Guardião do Véu (Boss da Fase III):** combate em **2 fases** (`Fase II — Fúria do Véu` em `≤ 55%` HP) com *Corte do Véu*, *Investida Sombria* com mira telegrafada, canalização de *Recarga de Véu* interrompível com a lanterna (com onda de choque e partículas de leitura), invocação de *Almas do Véu* (purificáveis também pela lanterna ou Parry), proteção anti-stun infinito com janela de **Stagger (`1.5x` dano)** e reset blindado de arena/almas/áudio.
- **Narrativa Ambiental, Level Design & Direção de Arte:** 3 biomas com fundos exclusivos em pixel art (`320×180` quantizados em paleta fechada ≤ 20 cores, zero *mixels*) e **tilesets únicos por bioma** (*Floresta do Véu* com `Tiles.png`, *Ruínas das Colunas* com `Tiles_Fase2_Ruins.png` e rotas verticais alternativas, *Santuário do Véu* com `Tiles_Fase3_Sanctuary.png`, galeria vertical e Catedral do Guardião com piso firme, 2 níveis de plataformas e halo de leitura no Boss), decorados por `LevelDecorator`, `Fase2Decor` e `Fase3Decor` com alto espaço negativo, tochas cintilantes, névoa volumétrica (`fog.gdshader`), vinheta suavizada (`vignette_atmosphere.gdshader`), reset automático de plataformas que caem no respawn e **3 Relíquias de Lore (`LoreShrine`)** (`1` por fase, `+2 Fragmentos Lunares` cada).
- **UI Pixel-Medieval & HUD Dark Fantasy:** Main Screen estilo *Graveyard Keeper* com panorama Dark Fantasy, **4 camadas parallax de nuvens pixel-art estilo gravura Gustave Doré** e logo `UNVEIL` em pedra cinzelada, tipografia pixel-RPG (`Chomsky` + `BradleyGratis`), HUD ornamentado em latão/ouro (medalhão de retrato, barra de vida, barra da Lanterna e indicador dourado discreto de melhoria disponível — **sem barra de dash**), Tela de Ascensão em **cartas escuras em pixel art**, Menu de Pausa compacto com proteção contra sobreposição de telas/transições, Barra de Boss ornamentada com brasão rubi central e Tela de Vitória com tabela RPG em 2 colunas e **Rank S / A / B / C**.
- **Acessibilidade & Persistência (`GameState`):** toggles persistentes para **Screen Shake** e **Reduzir Flashes/Movimento** disponíveis no Menu Principal e no Menu de Pausa, além de salvamento automático em `user://savegame.cfg` (moedas coletadas por ID, checkpoints, upgrades, lore descoberta, estatísticas da run e volumes).
- **Áudio Original em 3 Camadas (`AudioManager`):** músicas com *crossfade* (`unveil_theme.ogg`, `boss_theme.ogg`), camada ambiente noturna dedicada (`noite.ogg`) e pool de 12 canais para SFX em disco + 12 SFX sintetizados proceduralmente em memória (PCM 16-bit).

## Controles
- **A / D**: Mover para esquerda / direita (também caminha devagar enquanto canaliza a Espada Lunar)
- **Espaço**: Pular (segure para pulo alto, solte cedo para pulo curto; **S + Espaço** desce por plataformas *one-way*; também pula a panorâmica inicial e a tela de morte)
- **Shift**: Dash com breve invulnerabilidade (cancela recuperação de ataque ou Espada Lunar)
- **Botão Direito do Mouse (`RMB`)**: Canalizar / recolher Espada Lunar (mira 360° pelo cursor; gerencie a bateria para não superaquecer)
- **Botão Esquerdo do Mouse (`LMB`)**: Ataque corpo a corpo (cancela Espada Lunar direto; frames iniciais realizam **Parry** que carrega **Contra-Ataque Crítico**)
- **E**: Interagir (acender fogueiras/checkpoints, ler Relíquias de Lore e atravessar portais)
- **U**: Abrir / fechar o **Altar de Melhorias** junto a uma fogueira
- **Esc**: Pausar / fechar menus

## Estrutura do Projeto

```text
Unveil/
├── project.godot
├── README.md
├── docs/
│   └── REFERENCES_AND_DESIGN.md  # Pilares de design, fórmulas matemáticas e arquitetura
├── assets/
│   ├── audio/
│   │   ├── music/                # Trilhas originais (.ogg): unveil_theme, boss_theme
│   │   ├── sfx/                  # Efeitos sonoros originais (.wav)
│   │   └── noite.ogg             # Camada de som ambiente noturno
│   ├── backgrounds/              # Fundos em camadas / parallax das fases 1, 2 e 3
│   └── sprites/
│       ├── character/            # Sprites e normal maps do jogador
│       ├── enemies/              # Sprites (e fontes .aseprite do Boss)
│       ├── environment/          # Tilesets, props, plataformas, portais, moedas e tochas
│       └── ui/                   # HUD, barras de vida, teclas e vídeo da tela de morte
├── shaders/                      # blink, fog, foreground, vignette_atmosphere (.gdshader) e .tres
├── scenes/
│   ├── levels/                   # Fase1.tscn, Fase2.tscn, Fase3.tscn
│   ├── entities/                 # player, skeleton, boss, boss_soul, bat
│   ├── mechanics/                # flashlight_dummy, checkpoints, portal, espinhos_area, camera_intro_pan
│   ├── platforms/                # falling_platform*, moving_platform*, plataforma
│   ├── collectibles/             # coin
│   └── ui/                       # main_menu, pause_menu, victory_screen, lifebar, deathscreen
└── scripts/
    ├── core/                     # AudioManager, GameState, EffectsManager, LevelBase, camera_intro_pan, gpu_particles_2d
    ├── levels/                   # fase1, fase_2, fase_3 (herdam de LevelBase)
    ├── player/                   # player, flashlight_dummy
    ├── enemies/                  # boss, boss_soul, skeleton, bat, arena_boss, light_armor
    ├── world/                    # portal, checkpoint, coin, espinhos_area, plataformas, lore_shrine, level_decorator, fase2_decor, fase3_decor
    └── ui/                       # main_menu, pause_menu, victory_screen, hud, deathscreen, upgrade_menu, theme_factory
```

## Requisitos
- **Godot 4.7+** (Desktop)

## Fluxo Git Recomendado
1. Crie uma branch a partir da `main`: `git checkout -b feat/nome-da-feature`
2. Use commits semânticos (`feat:`, `fix:`, `refactor:`, `chore:`).
3. Abra Pull Request ou faça merge na `main` após validar no Godot.
