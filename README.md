# Unveil

Jogo 2D de ação e plataforma feito na **Godot Engine 4.7** (GDScript, renderer `Mobile`, pixel art + iluminação 2D), evoluído a partir do projeto base `PedroDuarte123/trabalho-cg`.

## Mecânica Principal
Explore fases sombrias usando sua **lanterna direcional** (com oclusão real por paredes) para revelar, paralisar e drenar a **armadura de luz (`LightArmor`)** dos inimigos e chefes — deixando-os vulneráveis aos seus ataques corpo a corpo.

## Recursos Implementados
- **Ciclo completo de jogo:** Menu Principal (`Continuar`, `Novo Jogo`, `Controles`, volumes), Menu de Pausa (`Esc`), Tela de Morte e Tela de Vitória após derrotar o Boss.
- **HUD completa:** corações de vida, contador persistente de moedas e barra dinâmica de vida + escudo de luz do Boss.
- **Game Feel aprimorado:** Coyote Time, Jump Buffering, altura de pulo fixa consistente, Dash (`Shift`) com esquiva e rastro visual, e Hitstop nos impactos.
- **Lanterna & `LightArmor`:** textura do feixe cacheada, bloqueio por paredes (`occluder_collision_mask`), reação animada do inimigo sob a luz (recuo/tensão, tremor progressivo, partículas de luz, som de dreno e barra de escudo).
- **Inimigos & Boss:** Esqueletos patrulheiros, Morcegos (`Bat`) que dormem até serem despertados pelo jogador ou pela lanterna, e Boss na Fase 3 com reset completo da arena ao morrer, animações de invocação/almas e checkpoint pré-arena.
- **Áudio original:** `AudioManager` com pool de SFX procedurais e trilhas ambiente/boss próprias (sem material com direitos autorais).
- **Persistência (`GameState`):** salva moedas, checkpoints por fase, fase atual e volumes em `user://savegame.cfg`.

## Controles
- **A / D**: Mover para esquerda / direita
- **Espaço**: Pular (altura fixa; `S + Espaço` para descer de plataformas one-way)
- **Shift**: Dash com breve invulnerabilidade
- **Botão Direito do Mouse**: Ligar / desligar lanterna (mira segue o cursor)
- **Botão Esquerdo do Mouse**: Ataque corpo a corpo
- **E**: Interagir (checkpoints e portais)
- **Esc**: Pausar

## Estrutura do Projeto

```text
Unveil/
├── project.godot
├── assets/
│   ├── audio/
│   │   ├── music/          # Trilhas originais (.ogg): unveil_theme, boss_theme
│   │   ├── sfx/            # Efeitos sonoros originais (.wav)
│   │   └── noite.ogg       # Som ambiente noturno
│   ├── backgrounds/        # Fundos em camadas / parallax das fases 1, 2 e 3
│   └── sprites/
│       ├── character/      # Sprites e normal maps do jogador
│       ├── enemies/        # Sprites (e fontes .aseprite do Boss)
│       ├── environment/    # Tilesets, props, plataformas, portais e moedas
│       └── ui/             # HUD, barras de vida, teclas e tela de morte
├── shaders/                # Shaders 2D (blink, fog, foreground) e materiais (.tres)
├── scenes/
│   ├── levels/             # Fase1.tscn, Fase2.tscn, Fase3.tscn
│   ├── entities/           # player, skeleton, boss, boss_soul, bat
│   ├── mechanics/          # flashlight_dummy, checkpoints, portal, espinhos_area, camera_intro_pan
│   ├── platforms/          # falling_platform*, moving_platform*, plataforma
│   ├── collectibles/       # coin
│   └── ui/                 # main_menu, pause_menu, victory_screen, lifebar, deathscreen
└── scripts/
    ├── core/               # AudioManager, GameState, LevelBase, camera_intro_pan, gpu_particles_2d
    ├── levels/             # fase1, fase_2, fase_3 (herdam de LevelBase)
    ├── player/             # player, flashlight_dummy
    ├── enemies/            # boss, boss_soul, skeleton, bat, arena_boss, light_armor
    ├── world/              # portal, checkpoint, coin, espinhos_area, plataformas, totem_pergunta
    └── ui/                 # main_menu, pause_menu, victory_screen, hud, deathscreen
```

## Requisitos
- **Godot 4.7+** (Desktop)

## Fluxo Git Recomendado
1. Crie uma branch a partir da `main`: `git checkout -b feat/nome-da-feature`
2. Use commits semânticos (`feat:`, `fix:`, `refactor:`, `chore:`).
3. Abra Pull Request ou faça merge na `main` após validar no Godot.
