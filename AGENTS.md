# AGENTS.md

Diretrizes para agentes de código atuando neste repositório.

## Visão Geral do Projeto

Este repositório contém utilitários em Bash para gerenciar versões, atualizar e executar o **Google Antigravity App** no Linux:

- `antigravity`: CLI principal e launcher (`set -euo pipefail`).
- `antigravity_test.sh`: suíte de testes de unidade e integração.

## Regras e Convenções

1. **Zero dependências externas no runtime**:
   - O script `antigravity` deve funcionar apenas com `bash`, `curl`, `tar` e `coreutils` (`od`, `head`, `grep`, `sed`, `tail`, `readlink`, `sort`).
   - Não introduza dependências como `jq`, `node`, `npx` ou `python3` no script principal `antigravity` (`python3` é usado apenas em `antigravity_test.sh` para gerar o `app.asar` sintético de teste).
2. **Portabilidade**:
   - Nunca hardcode caminhos específicos do usuário (como `/home/ronoaldo/...`). Use `ANTIGRAVITY_HOME`, `ANTIGRAVITY_DESKTOP_DIR` e `$HOME`/`XDG_DATA_HOME`.
3. **Verificação obrigatória**:
   - Após qualquer alteração em `antigravity` ou `antigravity_test.sh`, execute `./antigravity_test.sh` e garanta que todas as asserções passem.
4. **Arquivos ignorados**:
   - Diretórios de versões instaladas (`antigravity_*/`, `antigravity-ide_*/`), `dl/`, `current` e `icon.png` são artefatos locais de controle e não devem ser versionados.
