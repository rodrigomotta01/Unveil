# Unveil

Jogo 2D de ação e plataforma feito na **Godot Engine 4.7** (GDScript, renderer `Mobile`, pixel art + iluminação 2D), evoluído a partir do projeto base `PedroDuarte123/trabalho-cg`.

## Mecânica Principal
Explore fases sombrias usando sua **lanterna direcional** para revelar, paralisar e quebrar a **armadura de luz (`LightArmor`)** dos inimigos e chefes — deixando-os vulneráveis aos seus ataques.

## Controles Atuais
- **A / D**: Mover para esquerda / direita
- **Espaço**: Pular (`S + Espaço` para descer de plataformas one-way)
- **Botão Direito do Mouse**: Ligar / desligar lanterna (mira segue o cursor)
- **Botão Esquerdo do Mouse**: Ataque corpo a corpo
- **E**: Interagir (checkpoints e portais)

## Estrutura do Projeto

```text
Unveil/
├── project.godot
├── assets/
│   ├── audio/              # Sons ambiente (.ogg) — sem músicas com direitos autorais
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
│   └── ui/                 # lifebar, deathscreen
└── scripts/
    ├── core/               # LevelBase, camera_intro_pan, gpu_particles_2d
    ├── levels/             # fase1, fase_2, fase_3 (herdam de LevelBase)
    ├── player/             # player, flashlight_dummy
    ├── enemies/            # boss, boss_soul, skeleton, arena_boss, light_armor
    ├── world/              # portal, checkpoint, coin, espinhos_area, plataformas, totem_pergunta
    └── ui/                 # deathscreen
```

## Requisitos
- **Godot 4.7+** (Desktop ou Android Editor)

## Fluxo Git Recomendado
1. Crie uma branch a partir da `main`: `git checkout -b feat/nome-da-feature`
2. Use commits semânticos (`feat:`, `fix:`, `refactor:`, `chore:`).
3. Abra Pull Request ou faça merge na `main` após validar no Godot.
