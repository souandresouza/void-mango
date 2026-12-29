# Listas de pacotes XBPS

Fonte única de verdade dos pacotes do `void-mango`. Cada pacote aparece em
**uma** categoria apenas; linhas em branco e comentários (`#`) são ignorados.

Há **dois níveis de instalação**, agrupando as 7 listas:

| Nível | Listas | Quando instalar |
| :--- | :--- | :--- |
| `required` (padrão) | `base.txt`, `hardware.txt`, `desktop.txt`, `audio.txt` | obrigatório para o sistema e a sessão Wayland |
| `extras` | `applications.txt`, `development.txt`, `optional.txt` | apps, toolchain e utilitários extras (`--extras`) |

| Arquivo | Conteúdo | Nível |
| :--- | :--- | :--- |
| `base.txt` | Base do sistema, boot, filesystems, rede, serviços, segurança e CLI | obrigatória |
| `hardware.txt` | Kernel, firmware, drivers, energia e diagnóstico | obrigatória |
| `desktop.txt` | Wayland/MangoWC, barra, launcher, fontes, portais, captura, temas | obrigatória |
| `audio.txt` | PipeWire/WirePlumber, ALSA, Bluetooth, GStreamer, áudio | obrigatória |
| `applications.txt` | Apps do dia a dia e utilitários usados por binds/scripts | opcional |
| `development.txt` | Toolchain, Git, linters e ferramentas de dev | opcional |
| `optional.txt` | Utilitários extras pessoais/pesados (LibreOffice, GIMP, Telegram, etc.) | opcional |

Atalhos: `required` (padrão), `extras` (só o nível opcional), `all` (os dois
níveis). Também é possível passar categorias individuais: `base,audio`.

## Uso

```sh
# Instalação (como root)
sudo ./maintain.sh -y install                 # obrigatórias (padrão)
sudo ./maintain.sh -y install all             # obrigatórias + opcionais
sudo ./install.sh -y --extras                 # instalador completo com opcionais
sudo ./maintain.sh install extras             # só aplicações/dev/extras
sudo ./maintain.sh install base,audio         # categorias específicas

# Consulta / manutenção (não exige root)
./maintain.sh list                            # imprime a lista combinada
./maintain.sh missing                         # o que das listas não está instalado
./maintain.sh check                           # valida duplicatas/sintaxe
```

A lista combinada também serve para o `mklive.sh` (ISO customizada):

```sh
sudo ./mklive.sh -a x86_64 -k br-abnt2 \
    -p "$(./maintain.sh list)" -o ~/void-mango-custom.iso
```

## Adicionar ou remover pacotes

1. Coloque o nome exato do pacote XBPS na categoria certa (em ordem alfabética).
2. Rode `./maintain.sh check` (detecta duplicatas entre listas).
3. Em uma máquina Void: `sudo ./maintain.sh install <categoria>` ou
   `sudo xbps-remove <pacote>` para remover.
4. Se o pacote for uma dependência de script/keybind, atualize também
   `check.sh` (lista `REQUIRED`/`OPTIONAL`) e `docs/maintenance.md`.

> `tesseract` no Void é um jogo e conflita com `tesseract-ocr`. O
> `maintain.sh install` remove o jogo automaticamente antes de instalar o OCR.
