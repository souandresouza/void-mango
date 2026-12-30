# Manutenção — Void Linux + MangoWM

Rotina para manter o sistema e o `void-mango` alinhados após a instalação.

## 1) Dois níveis de pacotes

As listas ficam em [`packages/`](../packages/README.md) e são a única fonte de
verdade. O `install.sh` e o `maintain.sh` usam os mesmos dois níveis:

| Nível | Listas | Comando |
| :--- | :--- | :--- |
| **Obrigatórias** (padrão) | `base`, `hardware`, `desktop`, `audio` | `sudo ./maintain.sh -y install` |
| **Opcionais** | `applications`, `development`, `optional` | `sudo ./maintain.sh -y install extras` |
| Tudo | obrigatórias + opcionais | `sudo ./maintain.sh -y install all` |

Na instalação inicial, use `sudo ./install.sh -y` (obrigatórias) ou
`sudo ./install.sh -y --extras` (todas). Categorias individuais também são
aceitas: `sudo ./maintain.sh install base,audio`.

## 2) Conferir e ajustar pacotes

```sh
./maintain.sh list                # lista combinada do nível obrigatório
./maintain.sh list all            # todas as 7 listas
./maintain.sh missing             # o que falta do nível obrigatório
./maintain.sh missing all         # o que falta de todas as listas
./maintain.sh check               # valida sintaxe, duplicatas e listas
```

Para adicionar um pacote:

1. Escolha a categoria certa em `packages/*.txt` e insira em ordem alfabética.
2. Rode `./maintain.sh check` para detectar duplicatas entre listas.
3. Instale com `sudo ./maintain.sh install <categoria>` (usa a função
   reutilizável `install_packages()`).
4. Se for comando usado pela sessão, inclua em `check.sh` (`REQUIRED` ou
   `OPTIONAL`).

Para remover algo do nível opcional:

```sh
sudo xbps-remove <pacote>        # e remova o nome da lista correspondente
```

> `tesseract` no Void é um jogo e conflita com `tesseract-ocr`; o
> `maintain.sh install` remove o jogo automaticamente quando instala o OCR.

## 3) Atualização e limpeza do sistema

```sh
sudo ./maintain.sh -y update
```

Equivale a (com confirmação em cada etapa quando não se usa `-y`):

```sh
sudo xbps-install -Syu           # atualiza repos e pacotes
sudo xbps-remove -Oo             # remove órfãos e limpa cache antigo
sudo vkpurge rm all              # remove kernels antigos
sudo xbps-reconfigure -fa        # regenera configs/initramfs
```

Se o `xbps` foi atualizado, rode `xbps-install -Syu` uma segunda vez até não
restar nada.

## 4) Serviços (runit)

```sh
./maintain.sh services                     # sv status /var/service/*
sudo sv restart <servico>                  # reiniciar um serviço
sudo ln -s /etc/sv/<servico> /var/service/ # habilitar
sudo rm /var/service/<servico>             # desabilitar (remove o symlink)
```

Catálogo comentado em [`services/runit-services.txt`](../services/runit-services.txt).
Não habilite `sddm` ou `agetty-tty1` junto com `greetd`: disputam o VT 1.

Para reexecutar a configuração do sistema (idempotente):

```sh
sudo sh setup-void.sh --yes                 # padrões
sudo sh setup-void.sh --help                # opções fino-a-fino
```

## 5) Dotfiles e tema

```sh
./deploy.sh --dry-run     # prevê alterações sem tocar em ~/.config
./deploy.sh               # repo -> ~/.config (backup do substituído)
./deploy.sh --generate    # + regenera cores a partir do wallpaper
./deploy.sh --pull        # ~/.config -> repo (para commitar mudanças)
./deploy.sh --prune       # remove em ~/.config o que saiu do repo
./audit.sh                # avisa o que em ~/.config não está em TARGETS
```

O `audit.sh` compara o topo de `~/.config` com o `TARGETS` de `deploy.sh` (lido
diretamente, sem duplicar a lista) e apenas relata o que ainda não está no backup;
não copia nada. Ignora runtime/cache conhecidos (`--all` mostra tudo,
`AUDIT_IGNORE="nome1 nome2"` silencia outros).

Backups: `~/.cache/void-mango/backups/<timestamp>/`. Os arquivos gerados de
cor e `mango/monitor.toml` não são versionados (vêm de `defaults/`).

## 6) Disco e snapshots (NVMe, ext4)

Este setup usa NVMe + UEFI + ext4 em `/` (swap via `zramen`), sem subvolumes.
Isso significa que snapshots do sistema **não** são nativos como no Btrfs.

Antes de atualizações grandes, prefira um ponto de restauração explícito:

- `timeshift` em modo **RSYNC** (funciona em ext4; faça um snapshot antes de
  `xbps-install -Syu`);
- ou backup dos dados/dotfiles (o `deploy.sh` já guarda backup do que substitui).

Checagem básica do filesystem (faça com a partição desmontada, ex. pelo live USB):

```sh
lsblk -f
sudo e2fsck -fn /dev/nvme0n1p2   # só leitura; reparo real com a partição desmontada
```

> Se você optar por Btrfs (`FS=btrfs` em `install/disk-install.sh`), use
> snapshots de subvolume (`btrfs subvolume snapshot / /snapshots/@-$(date +%Y%m%d)`)
> e `btrfs scrub status /` para verificação.

## 7) Diagnóstico rápido

```sh
./check.sh --all
./maintain.sh missing
mango -p -c ~/.config/mango/config.toml
wpctl status
sudo sv status /var/service/*
```

Mais cenários em [`troubleshooting.md`](troubleshooting.md) e
[`post-install.md`](post-install.md).
