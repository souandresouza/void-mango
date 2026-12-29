# void-mango

Setup pessoal para **Void Linux (x86_64 / glibc / runit)** com o compositor Wayland
**[MangoWC](https://github.com/DreamMaoMao/mangowc)** (mangowm), Waybar, Mako,
Swaylock, Swayidle, Fuzzel, Kitty e os scripts de apoio do dia a dia.

Este repositório une duas coisas num lugar só:

- **instalação do sistema** — pacotes XBPS, serviços runit, grupos, PipeWire e
  ajustes pós-instalação (`install.sh` / `setup-void.sh`);
- **dotfiles do ambiente** — configs e scripts do MangoWC/Wayland (`.config/`,
  `defaults/`, `deploy.sh`).

> Use a ISO **glibc** do Void Linux (não musl). Wine, Steam, driver NVIDIA e
> alguns apps fechados não funcionam bem em musl.

## Captura

![Mangowm com Waybar](screenshots/mango-waybar.png)

## Instalação (máquina nova)

Para **instalar o Void do zero** (live USB, UEFI + LUKS2, chroot, GRUB/dracut)
e o pós-instalação detalhado no estilo do `voidlinux-i3`, siga:

- [`docs/install-from-scratch.md`](docs/install-from-scratch.md) + `install/crypt-install.sh` + `install/chroot-install.sh`
- [`docs/post-install.md`](docs/post-install.md) (rede, VPN, Bluetooth, áudio, energia, Flatpak, ISO customizada)
- [`void_install_guide.md`](void_install_guide.md) (resumo e referência rápida)

Se o Void **já está instalado**, basta o trecho abaixo.

Pré-requisito: Void Linux glibc instalado, usuário com `sudo` e internet.

```sh
# 1) Clonar
git clone https://github.com/souandresouza/void-mango.git
cd void-mango

# 2) Instalar pacotes + configurar serviços/grupos/pipewire (pergunta antes de cada etapa)
sudo sh install.sh

# 3) Copiar as configs para ~/.config
./deploy.sh
./deploy.sh --generate   # opcional: gera as cores a partir do wallpaper
```

Ou em um passo (clona e roda o instalador):

```sh
sh -c "$(curl -fsSL https://raw.githubusercontent.com/souandresouza/void-mango/main/bootstrap.sh)"
```

Só clonar, sem rodar nada:

```sh
sh bootstrap.sh --clone-only
```

O instalador é **idempotente** e pergunta antes de cada mudança relevante
(pacotes, seat manager/elogind, greetd/tuigreet, multilib, mkinitcpio, autostart
do PipeWire). Rode quantas vezes quiser.

## O que o instalador configura

- Instala os pacotes de `void_install_pkgs.txt` (lista XBPS).
- Habilita serviços runit: `dbus`, **elogind**, `NetworkManager`, `bluetoothd`,
  `cronie`, `tlp`, `zramen`, `iptables` e `greetd` (login TUI com `tuigreet`).
- Ajusta grupos do usuário (`wheel`, `audio`, `video`, `input`, `network`,
  `storage`, etc.) e habilita `sudo` para `wheel` se necessário.
- Configura PipeWire + WirePlumber + interface PulseAudio.
- Opcionalmente habilita `multilib`/`multilib-nonfree` e troca `dracut` por
  `mkinitcpio`.

## Estrutura

```
void-mango/
├── bootstrap.sh            # Clona/atualiza o repo e chama o instalador
├── install.sh              # Copia arquivos de referência e roda setup-void.sh
├── setup-void.sh           # Pós-instalação Void (runit, grupos, pipewire, ...)
├── deploy.sh               # Copia dotfiles do repo para ~/.config / ~
├── check.sh                # Valida scripts e dependências
├── void_install_pkgs.txt   # Lista limpa de pacotes XBPS
├── void_install_guide.md   # Guia de instalação/adaptação (índice)
├── install/                # crypt-install.sh + chroot-install.sh (UEFI/LUKS2/chroot)
├── services/               # runit-services.txt (catálogo de serviços)
├── docs/                   # install-from-scratch.md, post-install.md, troubleshooting.md
├── defaults/               # Fonte versionada dos arquivos gerados de tema
└── .config/
    ├── mango/              # Config do MangoWC (config/bind/env/rule + scripts)
    ├── scripts/            # Scripts compartilhados (lock, record, wallpaper, ...)
    ├── waybar/ swaync/ fuzzel/ kitty/ swaylock/ swayidle/ zathura/ cava/ mpv/ ...
    └── wallpapers/         # Apenas default-dark.png é versionado
```

`~/.config/mango/monitor.toml` e os arquivos de cor gerados **não** são
versionados: são semeados pelo `deploy.sh` a partir de `defaults/` (veja abaixo).

## Deploy e sincronização dos dotfiles

O `deploy.sh` copia arquivos (sem symlinks). Sentido padrão: repo → `~/.config`.

```sh
./deploy.sh              # copia e faz backup do que for substituído
./deploy.sh --dry-run    # mostra o que mudaria, sem alterar nada
./deploy.sh --generate   # regenera as cores a partir do wallpaper atual
./deploy.sh --prune      # remove em ~/.config arquivos que saíram do repo
```

Para capturar mudanças feitas direto em `~/.config`:

```sh
./deploy.sh --pull       # ~/.config -> repo (só default-dark.png nos wallpapers)
git diff
```

Backups ficam em `~/.cache/void-mango/backups/<timestamp>/`.

## Arquivos gerados de tema

As cores mudam a cada wallpaper, então os arquivos gerados não são versionados.
A fonte fica em `defaults/` e o `deploy.sh`:

1. copia as configs do repo para `~/.config`;
2. **semeia** de `defaults/` os arquivos gerados que faltarem;
3. com `--generate`, roda `~/.config/scripts/run-scripts.sh` para renderizar a
   paleta do wallpaper atual (usa `pywal`).

Gerados assim: `mango/theme.toml`, `mango/monitor.toml`,
`waybar/colors-waybar.css`, `swaync/colors-swaync.css`,
`fuzzel/colors.ini`, `kitty/colors-kitty.conf`, `swaylock/config`,
`zathura/zathurarc` e `cava/themes/colors`.

## Tema do Telegram

O tema do Telegram é gerado a partir da mesma paleta do pywal por
`~/.config/scripts/colors/wal-telegram`, uma implementação própria (em Python)
do [wal-telegram](https://github.com/guillaumeboehm/wal-telegram). O
`random-wallpaper.sh` chama o `run-scripts.sh` a cada troca de wallpaper, e este
regenera o `.tdesktop-theme` junto com os demais temas — **não depende do
comando `zip`** (empacota com o `zipfile` do Python). As definições de cores do
tema ficam em `~/.config/scripts/colors/colors.wt-constants`, herdadas do
projeto original.

```sh
wal-telegram                  # paleta do pywal + wallpaper atual
wal-telegram --tiled          # fundo de cor sólida
wal-telegram --gaussian-blur  # desfoca o wallpaper
wal-telegram --background ~/Imagens/fundo.png
wal-telegram --palette ~/.cache/wal/colors.sh
```

O resultado fica em `~/.cache/wal-telegram/{wal,palette}.tdesktop-theme`.
Para aplicar: Telegram → Configurações → Configurações de chat → Escolher do
arquivo. O comando `wal-telegram` no PATH é um symlink mantido à parte:

```sh
ln -sfn ~/.config/scripts/colors/wal-telegram ~/.local/bin/wal-telegram
```

Dependências: `python3`, `ImageMagick` e `pywal`; a largura da tela é detectada
por `mmsg`/`wlr-randr` (com fallback para 1920px).

## Monitores

Regras de monitor são específicas da máquina e ficam em
`~/.config/mango/monitor.toml` (fora do git). Para gerar a partir da sessão
atual:

```sh
~/.config/scripts/detect-monitors.sh            # mostra as regras
~/.config/scripts/detect-monitors.sh --write    # grava em monitor.toml
mmsg dispatch reload_config
```

## Ajustes que você provavelmente precisa fazer

- **Monitores** — regenere com `detect-monitors.sh --write` (veja acima).
- **Teclado** — `xkb_rules_layout = "br"` em `.config/mango/config.toml`.
- **Navegador** — `SUPER+B` abre o Firefox (`.config/mango/bind.toml`).
- **Fontes** — tema usa `JetBrainsMono Nerd Font`. Troque `FONT_FAMILY`/`FONT_SIZE`
  em `~/.local/state/cadrocspace/state/state.env` e rode `run-scripts.sh`.
- **Bateria** — detectada automaticamente; para forçar: `CADROC_BATTERY_DIR`.
- **wlsunset** — usa geoclue quando disponível; ajuste com `WLSUNSET_LAT`/`WLSUNSET_LON`.
- **Pastas** — screenshots em `~/Imagens/Screenshots`, gravações em `~/Vídeos`.

## Atalhos principais

| Atalho | Ação |
|:---|:---|
| `SUPER+Return` | Kitty |
| `SUPER+E` | Thunar |
| `SUPER+B` | Firefox |
| `SUPER+Space` | Fuzzel (launcher) |
| `SUPER+U` | Seletor de emoji (fuzzel + wtype) |
| `SUPER+L` | Bloquear a tela |
| `SUPER+R` | Recarregar config do MangoWC |
| `SUPER+P` | Recarregar Waybar |
| `SUPER+K` | Central de notificações |
| `SUPER+A` | Ver atalhos |
| `SUPER+H` | Sortear novo wallpaper |
| `SUPER+V` | Histórico do clipboard |
| `SUPER+SHIFT+G` | Gravar a tela |
| `SUPER+M` | Menu de saída/suspensão |
| `SUPER+Q` | Fechar janela |
| `ALT+1..9` / `SUPER+1..9` | Ir/mover para tag |
| `ALT+Tab` | Overview |
| `Print` / `ALT+Print` / `CTRL+Print` | Screenshots |

Lista completa em `.config/mango/bind.toml` (abra com `SUPER+A`).

## Apps via Flatpak (opcional)

O Flatpak não faz parte da instalação padrão. Se quiser usar:

```sh
sudo xbps-install -S flatpak
flatpak install -y flathub com.brave.Browser
flatpak install -y flathub org.localsend.localsend_app
```

## Validação

```sh
./check.sh               # sintaxe dos scripts
./check.sh --shellcheck  # + shellcheck (se instalado)
./check.sh --deps        # confere comandos da sessão
./check.sh --all         # tudo
mango -p -c ~/.config/mango/config.toml
```

## Login (greetd + tuigreet)

O login é feito por `greetd` + `tuigreet` direto no VT 1 — sem Xorg, sem Qt e
sem display manager gráfico. O `/etc/greetd/config.toml` inicia a sessão com:

```toml
[terminal]
vt = 1

[default_session]
command = "tuigreet --time --remember --cmd 'dbus-run-session -- mango'"
user = "_greeter"
```

`dbus-run-session` é obrigatório: o serviço `dbus` fornece só o barramento de
sistema, e sem o barramento de sessão o mako, os portais, o polkit e o Thunar
não enxergam pendrives. O `setup-void.sh` (e `~/.config/scripts/setup-root-void.sh`)
também desabilita `agetty-tty1` e um eventual `sddm` para não disputar o VT.

Sem greetd, inicie no tty com `dbus-run-session -- mango`.

## Notas (Void / runit)

- Serviços: `ln -s /etc/sv/<nome> /var/service/` (sem systemd). Energia/sessão via `loginctl` (elogind).
- PipeWire: habilitado por symlinks em `/etc/pipewire/pipewire.conf.d/` (WirePlumber + PulseAudio).
- O pacote da barra é `Waybar` (W maiúsculo); o binário é `waybar`.
- Para apps fora dos repos: use `xbps-src`, Flatpak ou binário manual.

## Notas

- **Wallpaper padrão**: só `~/.config/wallpapers/default-dark.png` é versionado.
- **Wallpaper**: `SUPER+H` (`random-wallpaper.sh`) sorteia e aplica um novo.
  No login, o autostart usa `random-wallpaper.sh --restore`, que mantém o último
  wallpaper e regenera a paleta e os temas (incluindo o do Telegram) a partir
  dele.
- **Sem systemd**: o setup usa runit (`sv`, `/var/service/`). Comandos de
  energia na UI usam `loginctl` (elogind).
- **Teclado virtual**: `wvkbd` (`SUPER+SHIFT+O`); para tecla `ç` dedicada, rode
  `.config/scripts/wvkbd/build-ptbr.sh`.

## Licença

MIT. Veja [LICENSE](LICENSE).
