# void-mango

Setup pessoal para **Void Linux (x86_64 / glibc / runit)** com o compositor Wayland
**[MangoWC](https://github.com/DreamMaoMao/mangowc)** (mangowm), Waybar, Mako,
Swaylock, Swayidle, Fuzzel, Kitty e os scripts de apoio do dia a dia.

Este repositório une duas coisas num lugar só:

- **instalação do sistema** — pacotes XBPS por categoria (`packages/`), serviços
  runit, grupos, PipeWire e ajustes pós-instalação (`install.sh` / `setup-void.sh`);
- **dotfiles do ambiente** — configs e scripts do MangoWC/Wayland (`.config/`,
  `defaults/`, `deploy.sh`).

> Use a ISO **glibc** do Void Linux (não musl). Wine, Steam, driver NVIDIA e
> alguns apps fechados não funcionam bem em musl.

## Filosofia do projeto

`void-mango` é o meu ambiente pessoal Void Linux + MangoWC, mantido como backup
versionado do meu setup diário.

Este repositório reflete meu workflow real, preferências, escolhas de hardware,
scripts e configurações. O objetivo principal é tornar meu ambiente reproduzível
e recuperável — não ser uma distribuição genérica nem atender a todo hardware.

Você pode usar o repositório inteiro, pegar configurações isoladas, adaptar
scripts ou só usar como inspiração.

**Este é o meu ambiente, compartilhado abertamente. Faça dele o seu.**

## Captura

![Desktop no MangoWC com Waybar e tty-clock](screenshots/mango-desktop.png)

*Sessão Wayland no Void Linux com MangoWC, Waybar e utilitários de terminal.*

## Restauração (máquina nova ou formatada)

Ordem curta para reconstruir o ambiente sem depender de memória:

1. **Base do sistema** (máquina vazia): siga
   [`docs/install-from-scratch.md`](docs/install-from-scratch.md)
   (`install/disk-install.sh` — padrão ext4, Btrfs/LUKS2 opcionais — + `install/chroot-install.sh`) e depois
   [`docs/post-install.md`](docs/post-install.md) para rede/energia/áudio/Flatpak.
2. **Instalar este ambiente** (Void já instalado, usuário com `sudo` e internet):

   ```sh
   sh -c "$(curl -fsSL https://raw.githubusercontent.com/souandresouza/void-mango/main/bootstrap.sh)" -s -- -y
   # ou, com o repo já clonado:
   sudo ./install.sh -y
   ```
3. **Aplicar os dotfiles** (como seu usuário, dentro do repo):

   ```sh
   ./deploy.sh --generate   # copia dotfiles e gera as cores do wallpaper
   ```
4. **Ajustes manuais da máquina**: regenere monitores
   (`~/.config/scripts/detect-monitors.sh --write`), confira teclado/layout,
   conecte rede/VPN e restaure o que é pessoal (chaves SSH, senhas, documentos,
   wallpapers próprios, Flatpaks, etc.).
5. **Validar**:

   ```sh
   ./check.sh --all
   ./maintain.sh missing
   mango -p -c ~/.config/mango/config.toml
   ```

> O que o repo *não* restaura por design: dados pessoais, segredos/SSH keys,
> senhas e wallpapers pessoais (apenas `defaults/wallpapers/default-dark.png` é
> versionado). O `deploy.sh` faz backup do que substitui em
> `~/.cache/void-mango/backups/<timestamp>/`, mas não é backup dos seus dados.

Para a referência completa, veja também
[`void_install_guide.md`](void_install_guide.md).

O instalador trabalha com **dois níveis** sobre as 7 listas de `packages/`:

| Nível | Listas | Como ativar |
| :--- | :--- | :--- |
| **Obrigatórias** (padrão) | `base`, `hardware`, `desktop`, `audio` | padrão do `install.sh` / `maintain.sh install` |
| **Opcionais** | `applications`, `development`, `optional` (utilitários extras) | `install.sh --extras` ou `maintain.sh install extras` |

Outras opções do instalador (`install.sh`, repassadas pelo `bootstrap.sh`):

| Opção | Efeito |
| :--- | :--- |
| `-y`, `--yes` | Aceita os padrões sem perguntar (instalação não interativa) |
| `--extras` | Instala também o nível opcional (todas as 7 listas) |
| `--packages base,audio` | Escolhe categorias específicas |
| `--user USER` | Usuário alvo (padrão: `SUDO_USER` ou primeiro UID ≥ 1000) |

Só clonar, sem rodar nada:

```sh
sh bootstrap.sh --clone-only
```

O instalador é **idempotente**: sem `-y`, faz uma única pergunta e segue com os
padrões (`elogind`, `greetd` + `tuigreet`, multilib, `dracut`); para escolher
cada etapa individualmente, use `setup-void.sh --help`. Não copia arquivos para
`$HOME` nem altera `~/.config` — os dotfiles são aplicados só por `deploy.sh`.

## O que o instalador configura

- Sincroniza o índice XBPS e valida **todos** os pacotes das listas escolhidas
  antes de instalar qualquer um, reportando nomes ausentes dos repositórios;
  instala o nível obrigatório (`base`, `hardware`, `desktop`, `audio`) — ou
  todos com `--extras` — via `install_packages()` em `maintain.sh`.
- Habilita serviços runit: `dbus`, **elogind**, `NetworkManager`, `bluetoothd`,
  `cronie`, `tlp`, `zramen`, `iptables` e `greetd` (login TUI com `tuigreet`),
  verificando o socket `/run/dbus/system_bus_socket` antes de seguir.
- Configura o `greetd` lendo o `Exec=` do arquivo de sessão do `mangowc`
  (fallback: `mango`), preserva o original em
  `/etc/greetd/config.toml.orig`, detecta outros display managers e mantém o
  `greetd` parado até o reboot (evita o erro `"couldn't create a backend"`).
- Define o Firefox como navegador padrão do usuário via `xdg-mime` (quando
  instalado).
- Ajusta grupos do usuário (`wheel`, `audio`, `video`, `input`, `network`,
  `storage`, etc.) e habilita `sudo` para `wheel` se necessário.
- Configura PipeWire + WirePlumber + interface PulseAudio.
- Opcionalmente habilita `multilib`/`multilib-nonfree` e troca `dracut` por
  `mkinitcpio`.

## Estrutura

```
void-mango/
├── bootstrap.sh            # Clona/atualiza o repo e repassa opções ao instalador
├── install.sh              # Instalador único: pacotes + setup-void.sh
├── setup-void.sh           # Pós-instalação Void (runit, grupos, pipewire, ...)
├── maintain.sh             # Manutenção: instalar/listar/conferir pacotes e atualizar
├── deploy.sh               # Copia dotfiles do repo para ~/.config / ~
├── check.sh                # Valida listas, scripts e dependências
├── packages/               # Listas XBPS por categoria (fonte única de verdade)
│   ├── base.txt            ├── hardware.txt        ├── desktop.txt
│   ├── audio.txt           ├── applications.txt    ├── development.txt
│   ├── optional.txt        └── README.md
├── void_install_guide.md   # Guia de instalação/adaptação (índice)
├── install/                # disk-install.sh (NVMe+ext4 padrão; Btrfs/LUKS opcionais), crypt-install.sh, chroot-install.sh
├── services/               # runit-services.txt (catálogo de serviços)
├── docs/                   # install-from-scratch.md, post-install.md, maintenance.md, troubleshooting.md
├── defaults/               # Fonte versionada dos arquivos gerados de tema
└── .config/
    ├── mango/              # Config do MangoWC (config/bind/env/rule + scripts)
    ├── scripts/            # Scripts compartilhados (lock, record, wallpaper, ...)
    ├── waybar/ mako/ fuzzel/ kitty/ swaylock/ swayidle/ zathura/ cava/ mpv/ ...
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
./audit.sh               # avisa o que em ~/.config ainda não está no backup
```

O `audit.sh` lê `TARGETS` diretamente do `deploy.sh` e só informa: não copia nem
altera nada. Use `--all` para incluir os itens ignorados por padrão (runtime/cache)
ou `AUDIT_IGNORE="nome1 nome2"` para silenciar entradas locais.

Para capturar mudanças feitas direto em `~/.config`:

```sh
./deploy.sh --pull       # ~/.config -> repo (só default-dark.png nos wallpapers)
git diff
```

Backups ficam em `~/.cache/void-mango/backups/<timestamp>/`.

## Manutenção

`maintain.sh` centraliza o trabalho com pacotes e a rotina do XBPS:

```sh
./maintain.sh list                     # lista combinada (útil p/ mklive.sh)
./maintain.sh missing                  # o que falta das listas no sistema
./maintain.sh check                    # valida listas e scripts
./maintain.sh install                  # garante o nível obrigatório (padrão)
./maintain.sh install all              # obrigatórias + opcionais
./maintain.sh install extras           # só aplicações, dev e utilitários extras
sudo ./maintain.sh -y update           # xbps-install -Syu + limpeza + reconfig
./maintain.sh services                 # status dos serviços runit
```

Para adicionar pacotes, edite a categoria correspondente em `packages/`
(veja [`packages/README.md`](packages/README.md)) e rode `./maintain.sh check`.
Rotina completa em [`docs/maintenance.md`](docs/maintenance.md).

## Arquivos gerados de tema

As cores mudam a cada wallpaper, então os arquivos gerados não são versionados.
A fonte fica em `defaults/` e o `deploy.sh`:

1. copia as configs do repo para `~/.config`;
2. **semeia** de `defaults/` os arquivos gerados que faltarem;
3. com `--generate`, roda `~/.config/scripts/run-scripts.sh` para renderizar a
   paleta do wallpaper atual (usa `pywal`).

Gerados assim: `mango/theme.toml`, `mango/monitor.toml`,
`waybar/colors-waybar.css`, `fuzzel/colors.ini`,
`kitty/colors-kitty.conf`, `swaylock/config`,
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
./check.sh               # listas de pacotes + sintaxe dos scripts
./check.sh --shellcheck  # + shellcheck (se instalado)
./check.sh --deps        # confere comandos da sessão
./check.sh --all         # tudo
mango -p -c ~/.config/mango/config.toml
```

## Login (padrão: greetd + tuigreet)

O login **padrão do repo** é `greetd` + `tuigreet` direto no VT 1 — sem Xorg,
sem Qt e sem display manager gráfico. O `/etc/greetd/config.toml` inicia a
sessão com:

```toml
[terminal]
vt = 1

[default_session]
command = "tuigreet --time --remember --cmd 'dbus-run-session -- <Exec= do mangowc>'"
user = "_greeter"
```

O comando entre `<...>` é resolvido a partir do `.desktop` de sessão enviado
pelo pacote `mangowc` (com fallback para `mango`). O `setup-void.sh` também
guarda uma cópia do arquivo original em `/etc/greetd/config.toml.orig`, mantém
o `greetd` com `down` até o próximo boot (evita `"couldn't create a backend"`)
e avisa se outro display manager (`gdm`, `lightdm`, etc.) estiver habilitado.

`dbus-run-session` é obrigatório: o serviço `dbus` fornece só o barramento de
sistema, e sem o barramento de sessão o mako, os portais, o polkit e o Thunar
não enxergam pendrives. O `setup-void.sh` (e `~/.config/scripts/setup-root-void.sh`)
também desabilita `agetty-tty1` e um eventual `sddm` para não disputar o VT.
No `exec_once` de `.config/mango/config.toml`,
`dbus-update-activation-environment WAYLAND_DISPLAY XDG_CURRENT_DESKTOP`
exporta as variáveis da sessão para o barramento, ajudando portais e apps
Flatpak.

### Alternativa pessoal (autologin no TTY, sem greeter)

> **Decisão pessoal deste setup (não é o padrão do repo).** Por preferência
> pessoal, eu (André) uso **autologin no TTY1 + auto-start do Mango** em vez do
> `greetd`/`tuigreet`: login direto, sem greeter. Isso **não** é recomendado
> como padrão geral, porque quem tiver acesso físico ao teclado na `tty1` entra
> na sessão sem senha.

Como fica (runit + `agetty`):

```sh
# /etc/sv/agetty-tty1/conf — autologin SOMENTE na tty1
if [ -x /sbin/agetty -o -x /bin/agetty ]; then
	if [ "${tty}" = "tty1" ]; then
		GETTY_ARGS="--autologin andre --noclear"
	fi
fi

BAUD_RATE=38400
TERM_NAME=linux
```

```sh
# habilitar o agetty-tty1 e desabilitar o greetd (não usar os dois juntos)
sudo rm -f /var/service/greetd
sudo rm -f /etc/sv/agetty-tty1/down
sudo ln -s /etc/sv/agetty-tty1 /var/service/
```

E no `~/.bash_profile` (há um exemplo no repo em `.bash_profile`), iniciar o
Mango só na `tty1`:

```sh
if [ -z "${DISPLAY:-}" ] && [ -z "${WAYLAND_DISPLAY:-}" ] && [ "$(tty)" = "/dev/tty1" ]; then
    dbus-run-session -- mango
fi
```

Para voltar ao padrão do repo: reative o `greetd`, remova o `agetty-tty1` de
`/var/service/` e apague o bloco de auto-start do `~/.bash_profile`.

Sem greeter/autologin, você também pode iniciar manualmente no tty com
`dbus-run-session -- mango`.

## Notas (Void / runit)

- Serviços: `ln -s /etc/sv/<nome> /var/service/` (sem systemd). Energia/sessão via `loginctl` (elogind).
- PipeWire: habilitado por symlinks em `/etc/pipewire/pipewire.conf.d/` (WirePlumber + PulseAudio).
- Pastas XDG em pt_BR: o `xdg-user-dirs-update` do Void procura traduções em
  `/usr/local/share/locale`, mas o pacote instala em `/usr/share/locale`, e por
  isso gera nomes em inglês mesmo com `LANG=pt_BR.UTF-8`. O script
  `~/.config/scripts/user-dirs-ptbr.sh` (exec_once, antes do update) mantém
  `user-dirs.dirs`/`user-dirs.locale` em pt_BR e cria as pastas; sem `--force`,
  o update preserva esses caminhos.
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

## Licença

MIT. Veja [LICENSE](LICENSE).
