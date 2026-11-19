# Antigravity Linux Utils

Utilitários em Bash para gerenciar versões, atualizar e iniciar o **Google Antigravity App** no Linux (`x86_64` e `arm64`), sem dependências externas além de ferramentas padrão (`bash`, `curl`, `tar`, `coreutils`).

## Instalação rápida

Clone o repositório e adicione o script `antigravity` ao seu `PATH` (por exemplo, via symlink em `~/.local/bin`):

```bash
git clone <URL_DO_REPOSITORIO> ~/Software/Antigravity
mkdir -p ~/.local/bin
ln -sf ~/Software/Antigravity/antigravity ~/.local/bin/antigravity
```

Na primeira execução, rode:

```bash
antigravity update
```

Isso irá baixar a versão mais recente, extrair em `$ANTIGRAVITY_HOME`, atualizar o symlink `current`, extrair o ícone e criar o atalho `.desktop` em `~/.local/share/applications`.

## Uso

- `antigravity` — Inicia a versão ativa apontada por `current` (aceita flags do app).
- `antigravity update [--dry-run|-n]` — Verifica a versão mais recente, faz o download, instala, atualiza `current` e o atalho `.desktop`.
- `antigravity list` — Lista todas as versões instaladas localmente e destaca a ativa.
- `antigravity use <versão>` — Alterna o symlink `current` para uma versão já instalada (ex.: `antigravity use 2.33.0`).
- `antigravity help` — Exibe a ajuda.

## Variáveis de ambiente

O script é portável e pode ser configurado pelas seguintes variáveis:

| Variável | Padrão | Descrição |
|---|---|---|
| `ANTIGRAVITY_HOME` | `$HOME/Software/Antigravity` | Diretório base onde as versões, downloads (`dl/`) e o symlink `current` são armazenados. |
| `ANTIGRAVITY_DESKTOP_DIR` | `${XDG_DATA_HOME:-$HOME/.local/share}/applications` | Diretório onde o arquivo `.desktop` é instalado. |
| `ANTIGRAVITY_ARCH` | `$(uname -m)` | Sobrescreve a detecção de arquitetura (`x86_64`/`amd64` ou `aarch64`/`arm64`). |
| `ANTIGRAVITY_RELEASES_URL` | *(URL oficial de releases)* | Endpoint JSON do manifesto de releases. |
| `ANTIGRAVITY_ARTIFACT_BASE_URL` | *(URL oficial de artefatos)* | URL base para download dos tarballs. |

## Testes

O projeto inclui uma suíte de testes automatizados de unidade e integração usando `file://` e um `app.asar` sintético:

```bash
./antigravity_test.sh
```
