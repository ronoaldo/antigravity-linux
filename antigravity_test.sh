#!/usr/bin/env bash
# Testes automatizados de unidade e integração para o CLI antigravity.

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CLI="$SCRIPT_DIR/antigravity"

TESTS_RUN=0
TESTS_FAILED=0

assert_eq() {
    local expected="$1"
    local actual="$2"
    local msg="${3:-Valores divergem}"
    TESTS_RUN=$((TESTS_RUN + 1))
    if [[ "$expected" != "$actual" ]]; then
        echo "FAIL: $msg" >&2
        echo "  Esperado: '$expected'" >&2
        echo "  Obtido  : '$actual'" >&2
        TESTS_FAILED=$((TESTS_FAILED + 1))
        return 1
    fi
}

assert_contains() {
    local haystack="$1"
    local needle="$2"
    local msg="${3:-Texto esperado não encontrado}"
    TESTS_RUN=$((TESTS_RUN + 1))
    if [[ "$haystack" != *"$needle"* ]]; then
        echo "FAIL: $msg" >&2
        echo "  Procurado: '$needle'" >&2
        echo "  Em       : '$haystack'" >&2
        TESTS_FAILED=$((TESTS_FAILED + 1))
        return 1
    fi
}

assert_file_exists() {
    local path="$1"
    local msg="${2:-Arquivo deveria existir: $path}"
    TESTS_RUN=$((TESTS_RUN + 1))
    if [[ ! -e "$path" ]]; then
        echo "FAIL: $msg" >&2
        TESTS_FAILED=$((TESTS_FAILED + 1))
        return 1
    fi
}

# Cria um arquivo app.asar sintético válido contendo icon.png
create_mock_asar() {
    local out_asar="$1"
    local png_content="MOCK_PNG_DATA_512x512"
    local size=${#png_content}
    local json="{\"files\":{\"icon.png\":{\"size\":${size},\"offset\":\"0\"}}}"
    local json_len=${#json}
    # Alinha para 4 bytes
    local pad=$(( (4 - (json_len % 4)) % 4 ))
    local aligned_json_len=$(( json_len + pad ))
    local header_size=$(( aligned_json_len + 8 ))
    local pickle_str_size=$(( aligned_json_len + 4 ))

    mkdir -p "$(dirname "$out_asar")"
    # Escreve os 4 uint32 little-endian do cabeçalho Pickle do ASAR
    python3 -c '
import struct, sys
header_size = int(sys.argv[1])
pickle_str_size = int(sys.argv[2])
json_len = int(sys.argv[3])
pad = int(sys.argv[4])
json_bytes = sys.argv[5].encode("utf-8")
png_bytes = sys.argv[6].encode("utf-8")
with open(sys.argv[7], "wb") as f:
    f.write(struct.pack("<IIII", 4, header_size, pickle_str_size, json_len))
    f.write(json_bytes + b"\0" * pad)
    f.write(png_bytes)
' "$header_size" "$pickle_str_size" "$json_len" "$pad" "$json" "$png_content" "$out_asar"
}

create_mock_tarball() {
    local tarball_path="$1"
    local version="$2"
    local bin_name="${3:-antigravity}"
    local work_dir
    work_dir="$(mktemp -d)"

    mkdir -p "$work_dir/Antigravity-x64/resources"
    cat > "$work_dir/Antigravity-x64/$bin_name" <<EOF
#!/usr/bin/env bash
echo "RUNNING_ANTIGRAVITY_${version} ARGS:\$*"
EOF
    chmod +x "$work_dir/Antigravity-x64/$bin_name"
    create_mock_asar "$work_dir/Antigravity-x64/resources/app.asar"

    mkdir -p "$(dirname "$tarball_path")"
    tar -czf "$tarball_path" -C "$work_dir" Antigravity-x64
    rm -rf "$work_dir"
}

run_tests() {
    local tmp_root
    tmp_root="$(mktemp -d)"
    trap "rm -rf '$tmp_root'" EXIT

    export ANTIGRAVITY_HOME="$tmp_root/Software/Antigravity"
    export ANTIGRAVITY_DESKTOP_DIR="$tmp_root/applications"
    export ANTIGRAVITY_ARCH="x86_64"
    mkdir -p "$ANTIGRAVITY_HOME" "$ANTIGRAVITY_DESKTOP_DIR"

    # Carrega funções para testes de unidade
    # shellcheck source=/dev/null
    source "$CLI"

    # 1. Teste de normalize_version e detect_platform
    assert_eq "2.26.0" "$(normalize_version "antigravity_2.26.0")" "normalize_version com prefixo"
    assert_eq "2.26.0" "$(normalize_version "/path/to/antigravity_2.26.0/")" "normalize_version com caminho"
    assert_eq "2.26.0" "$(normalize_version "v2.26.0")" "normalize_version com v"
    assert_eq "linux-x64" "$(detect_platform)" "detect_platform x86_64"

    # 2. Prepara servidor mock via file:// para releases e artefatos
    local mock_server="$tmp_root/server"
    mkdir -p "$mock_server/antigravity-hub/2.28.2-5937220255875072/linux-x64"
    cat > "$mock_server/releases.json" <<'EOF'
[{"version":"2.28.2","execution_id":"5937220255875072"},{"version":"2.26.0","execution_id":"6546645232517120"}]
EOF
    create_mock_tarball "$mock_server/antigravity-hub/2.28.2-5937220255875072/linux-x64/Antigravity.tar.gz" "2.28.2"

    export ANTIGRAVITY_RELEASES_URL="file://$mock_server/releases.json"
    export ANTIGRAVITY_ARTIFACT_BASE_URL="file://$mock_server/antigravity-hub"

    # 3. Teste de fetch_latest_release
    local rel
    rel="$(fetch_latest_release)"
    assert_eq "2.28.2 5937220255875072" "$rel" "fetch_latest_release deve extrair a primeira versão e execution_id"

    # 4. Instala manualmente duas versões iniciais (2.23.1 e 2.26.0)
    local t1="$tmp_root/t1.tar.gz"
    local t2="$tmp_root/t2.tar.gz"
    create_mock_tarball "$t1" "2.23.1"
    create_mock_tarball "$t2" "2.26.0"
    mkdir -p "$ANTIGRAVITY_HOME/antigravity_2.23.1" "$ANTIGRAVITY_HOME/antigravity_2.26.0"
    tar -xzf "$t1" -C "$ANTIGRAVITY_HOME/antigravity_2.23.1" --strip-components=1
    tar -xzf "$t2" -C "$ANTIGRAVITY_HOME/antigravity_2.26.0" --strip-components=1

    # 5. Testa comando 'use' e criação do symlink 'current', ícone e .desktop
    local use_out
    use_out="$("$CLI" use 2.23.1)"
    assert_contains "$use_out" "2.23.1" "use 2.23.1 deve ativar a versão"
    assert_eq "2.23.1" "$(get_current_version)" "get_current_version após use 2.23.1"
    assert_file_exists "$ANTIGRAVITY_HOME/current/resources/icon.png" "icon.png extraído do app.asar"
    assert_eq "MOCK_PNG_DATA_512x512" "$(cat "$ANTIGRAVITY_HOME/current/resources/icon.png")" "Conteúdo do icon.png extraído"
    assert_file_exists "$ANTIGRAVITY_DESKTOP_DIR/antigravity.desktop" "Arquivo .desktop criado"
    assert_contains "$(cat "$ANTIGRAVITY_DESKTOP_DIR/antigravity.desktop")" "Categories=Utility;" ".desktop na categoria Utilitários"
    assert_contains "$(cat "$ANTIGRAVITY_DESKTOP_DIR/antigravity.desktop")" "Icon=$ANTIGRAVITY_HOME/current/resources/icon.png" ".desktop aponta para o ícone"

    # 6. Testa comando 'list'
    local list_out
    list_out="$("$CLI" list)"
    assert_contains "$list_out" "* 2.23.1" "list destaca 2.23.1 como current"
    assert_contains "$list_out" "  2.26.0" "list exibe 2.26.0"

    # 7. Testa alternância para 2.26.0 e execução sem argumentos (launcher)
    "$CLI" use antigravity_2.26.0 >/dev/null
    assert_eq "2.26.0" "$(get_current_version)" "get_current_version após use antigravity_2.26.0"
    local launch_out
    launch_out="$("$CLI")"
    assert_eq "RUNNING_ANTIGRAVITY_2.26.0 ARGS:" "$launch_out" "Execução sem argumentos deve lançar current"

    # 8. Testa 'update --dry-run' (não deve baixar nem alterar current)
    local dry_out
    dry_out="$("$CLI" update --dry-run)"
    assert_contains "$dry_out" "[DRY-RUN]" "Saída de --dry-run"
    assert_contains "$dry_out" "2.28.2" "Saída de --dry-run menciona 2.28.2"
    assert_eq "2.26.0" "$(get_current_version)" "--dry-run não deve mudar versão ativa"

    # 9. Testa 'update' real (deve baixar 2.28.2, extrair, atualizar current e .desktop)
    local upd_out
    upd_out="$("$CLI" update)"
    assert_contains "$upd_out" "Versão ativa definida para: 2.28.2" "update deve ativar 2.28.2"
    assert_file_exists "$ANTIGRAVITY_HOME/dl/Antigravity-2.28.2.tar.gz" "Tarball baixado em dl/"
    assert_eq "2.28.2" "$(get_current_version)" "current deve apontar para 2.28.2 após update"
    assert_eq "RUNNING_ANTIGRAVITY_2.28.2 ARGS:--flag" "$("$CLI" --flag)" "Launcher executa 2.28.2 recém-instalado"
    assert_contains "$(cat "$ANTIGRAVITY_DESKTOP_DIR/antigravity.desktop")" "Exec=$ANTIGRAVITY_HOME/current/antigravity %U" ".desktop aponta para binário legado antigravity"

    # 10. Testa compatibilidade com o novo binário 'antigravity-app' (>= 2.42.0)
    local t_new="$tmp_root/t_new.tar.gz"
    create_mock_tarball "$t_new" "2.42.0" "antigravity-app"
    mkdir -p "$ANTIGRAVITY_HOME/antigravity_2.42.0"
    tar -xzf "$t_new" -C "$ANTIGRAVITY_HOME/antigravity_2.42.0" --strip-components=1

    assert_eq "$ANTIGRAVITY_HOME/antigravity_2.26.0/antigravity" "$(resolve_app_binary "$ANTIGRAVITY_HOME/antigravity_2.26.0")" "resolve_app_binary encontra binário legado"
    assert_eq "$ANTIGRAVITY_HOME/antigravity_2.42.0/antigravity-app" "$(resolve_app_binary "$ANTIGRAVITY_HOME/antigravity_2.42.0")" "resolve_app_binary encontra binário antigravity-app"

    list_out="$("$CLI" list)"
    assert_contains "$list_out" "  2.42.0" "list exibe 2.42.0 com binário antigravity-app"

    use_out="$("$CLI" use 2.42.0)"
    assert_contains "$use_out" "2.42.0" "use 2.42.0 deve ativar a versão com antigravity-app"
    assert_eq "2.42.0" "$(get_current_version)" "get_current_version após use 2.42.0"
    assert_contains "$(cat "$ANTIGRAVITY_DESKTOP_DIR/antigravity.desktop")" "Exec=$ANTIGRAVITY_HOME/current/antigravity-app %U" ".desktop aponta para antigravity-app"
    assert_eq "RUNNING_ANTIGRAVITY_2.42.0 ARGS:--new-flag" "$("$CLI" --new-flag)" "Launcher executa 2.42.0 via antigravity-app"

    # 11. Testa update e detecção de instalação já existente para release com antigravity-app
    mkdir -p "$mock_server/antigravity-hub/2.43.0-9999999999999999/linux-x64"
    cat > "$mock_server/releases.json" <<'EOF'
[{"version":"2.43.0","execution_id":"9999999999999999"},{"version":"2.42.0","execution_id":"8888888888888888"}]
EOF
    create_mock_tarball "$mock_server/antigravity-hub/2.43.0-9999999999999999/linux-x64/Antigravity.tar.gz" "2.43.0" "antigravity-app"

    upd_out="$("$CLI" update)"
    assert_contains "$upd_out" "Versão ativa definida para: 2.43.0" "update deve ativar 2.43.0 com antigravity-app"
    assert_eq "RUNNING_ANTIGRAVITY_2.43.0 ARGS:" "$("$CLI")" "Launcher executa 2.43.0 via antigravity-app"

    dry_out="$("$CLI" update --dry-run)"
    assert_contains "$dry_out" "já está instalada" "update --dry-run reconhece 2.43.0 já instalada via antigravity-app"

    # 12. Testa fallback do launcher quando symlink current não existe e a última versão usa antigravity-app
    rm -f "$ANTIGRAVITY_HOME/current"
    assert_eq "RUNNING_ANTIGRAVITY_2.43.0 ARGS:--auto" "$("$CLI" --auto)" "Launcher faz fallback para versão mais nova com antigravity-app"
    assert_eq "2.43.0" "$(get_current_version)" "Fallback do launcher restaura current para 2.43.0"

    if [[ "$TESTS_FAILED" -gt 0 ]]; then
        echo "FALHA: $TESTS_FAILED de $TESTS_RUN asserções falharam." >&2
        return 1
    fi
    echo "SUCESSO: Todas as $TESTS_RUN asserções passaram!"
}

run_tests
