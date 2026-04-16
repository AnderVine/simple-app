#!/usr/bin/env bash
#
# server-info.sh — диагностика сервера и проверка доступности HTTP-сервисов.
#
# Скрипт:
#   - выводит сведения о системе (hostname, ОС, uptime, kernel);
#   - показывает использование CPU (load average), RAM и диска /;
#   - перечисляет запущенные Docker-контейнеры (если Docker установлен);
#   - проверяет HTTP-доступность сервисов, URL которых передаются аргументами;
#   - дублирует вывод в лог-файл с timestamp;
#   - возвращает exit code 1, если хотя бы один сервис недоступен.

set -euo pipefail

# ----- Цвета (включаются только если stdout — терминал) ---------------------
if [[ -t 1 ]]; then
    C_RESET=$'\033[0m'
    C_RED=$'\033[0;31m'
    C_GREEN=$'\033[0;32m'
    C_YELLOW=$'\033[0;33m'
    C_BLUE=$'\033[0;34m'
else
    C_RESET=""
    C_RED=""
    C_GREEN=""
    C_YELLOW=""
    C_BLUE=""
fi

# ----- Логирование ----------------------------------------------------------
LOG_DIR="${LOG_DIR:-./logs}"
LOG_FILE=""

init_log() {
    mkdir -p "${LOG_DIR}"
    local timestamp
    timestamp="$(date +'%Y-%m-%d_%H-%M-%S')"
    LOG_FILE="${LOG_DIR}/server-info-${timestamp}.log"
    : > "${LOG_FILE}"
}

# Вывод в stdout и в лог (без ANSI-кодов в лог-файле).
log() {
    local message="$*"
    printf '%s\n' "${message}"
    # shellcheck disable=SC2001
    printf '%s\n' "${message}" | sed 's/\x1b\[[0-9;]*m//g' >> "${LOG_FILE}"
}

log_info() { log "${C_BLUE}[INFO]${C_RESET}  $*"; }
log_ok()   { log "${C_GREEN}[OK]${C_RESET}    $*"; }
log_warn() { log "${C_YELLOW}[WARN]${C_RESET}  $*"; }
log_err()  { log "${C_RED}[FAIL]${C_RESET}  $*"; }

# ----- Справка --------------------------------------------------------------
show_help() {
    cat <<'HELP'
server-info.sh — диагностика сервера и проверка доступности сервисов.

Использование:
    server-info.sh [URL ...]
    server-info.sh --help

Аргументы:
    URL       один или несколько HTTP(S)-адресов для проверки доступности.

Опции:
    -h, --help    показать эту справку.

Переменные окружения:
    LOG_DIR       директория для лог-файла (по умолчанию ./logs).
    CURL_TIMEOUT  таймаут curl в секундах (по умолчанию 5).

Коды возврата:
    0   все сервисы доступны (или URL не переданы).
    1   хотя бы один сервис недоступен или не хватает зависимостей.

Примеры:
    server-info.sh
    server-info.sh http://localhost:5000/health http://localhost:8080/health
HELP
}

# ----- Проверка зависимостей ------------------------------------------------
require_cmd() {
    if ! command -v "$1" >/dev/null 2>&1; then
        log_err "Не найдена обязательная утилита: $1"
        return 1
    fi
    return 0
}

check_dependencies() {
    local missing=0
    require_cmd curl || missing=1
    return "${missing}"
}

# ----- Блоки вывода ---------------------------------------------------------
print_header() {
    log ""
    log "${C_BLUE}=== $1 ===${C_RESET}"
}

system_info() {
    print_header "Server Diagnostics"
    log "Date:     $(date '+%Y-%m-%d %H:%M:%S')"
    log "Hostname: $(hostname)"

    local os_name="unknown"
    if [[ -r /etc/os-release ]]; then
        # shellcheck source=/dev/null
        os_name="$(. /etc/os-release && printf '%s' "${PRETTY_NAME:-${NAME:-unknown}}")"
    elif command -v uname >/dev/null 2>&1; then
        os_name="$(uname -s)"
    fi
    log "OS:       ${os_name}"

    if command -v uname >/dev/null 2>&1; then
        log "Kernel:   $(uname -r)"
    fi

    if command -v uptime >/dev/null 2>&1; then
        log "Uptime:   $(uptime -p 2>/dev/null || uptime)"
    fi
}

resource_info() {
    print_header "Resources"

    local cores="unknown"
    if command -v nproc >/dev/null 2>&1; then
        cores="$(nproc)"
    elif [[ -r /proc/cpuinfo ]]; then
        cores="$(grep -c '^processor' /proc/cpuinfo)"
    fi

    local load="n/a"
    if [[ -r /proc/loadavg ]]; then
        load="$(awk '{printf "%s, %s, %s", $1, $2, $3}' /proc/loadavg)"
    fi
    log "CPU:      ${cores} cores, load average: ${load}"

    if command -v free >/dev/null 2>&1; then
        local ram
        ram="$(free -h --si | awk '/^Mem:/ {printf "%s / %s (used/total)", $3, $2}')"
        log "RAM:      ${ram}"
    else
        log_warn "Утилита free недоступна — пропускаю информацию о RAM"
    fi

    if command -v df >/dev/null 2>&1; then
        local disk
        disk="$(df -h / | awk 'NR==2 {printf "%s / %s (%s used)", $3, $2, $5}')"
        log "Disk /:   ${disk}"
    else
        log_warn "Утилита df недоступна — пропускаю информацию о диске"
    fi
}

docker_info() {
    print_header "Docker"
    if ! command -v docker >/dev/null 2>&1; then
        log_warn "Docker не установлен — пропускаю"
        return 0
    fi

    if ! docker info >/dev/null 2>&1; then
        log_warn "Docker установлен, но демон недоступен"
        return 0
    fi

    local output
    output="$(docker ps --format 'table {{.ID}}\t{{.Image}}\t{{.Status}}' 2>/dev/null || true)"
    if [[ -z "${output}" ]]; then
        log "Нет запущенных контейнеров"
    else
        # Выводим как есть (табуляции), дублируем в лог.
        printf '%s\n' "${output}"
        printf '%s\n' "${output}" >> "${LOG_FILE}"
    fi
}

# Возвращает 0, если все URL доступны, 1 — иначе.
service_checks() {
    local urls=("$@")
    if [[ ${#urls[@]} -eq 0 ]]; then
        return 0
    fi

    print_header "Service Health Checks"

    local timeout="${CURL_TIMEOUT:-5}"
    local healthy=0
    local total=${#urls[@]}

    local url
    for url in "${urls[@]}"; do
        local response
        if response="$(curl --silent --show-error \
            --max-time "${timeout}" \
            --output /dev/null \
            --write-out '%{http_code} %{time_total}' \
            "${url}" 2>&1)"; then
            local code="${response%% *}"
            local time="${response##* }"
            if [[ "${code}" =~ ^2[0-9]{2}$ ]]; then
                log_ok "${url} (${code}, ${time}s)"
                healthy=$((healthy + 1))
            else
                log_err "${url} (HTTP ${code})"
            fi
        else
            log_err "${url} (${response})"
        fi
    done

    log ""
    log "Result: ${healthy}/${total} services healthy"

    if [[ "${healthy}" -lt "${total}" ]]; then
        return 1
    fi
    return 0
}

# ----- Точка входа ----------------------------------------------------------
main() {
    # Обработка --help до любых других действий.
    local arg
    for arg in "$@"; do
        case "${arg}" in
            -h|--help)
                show_help
                return 0
                ;;
        esac
    done

    init_log
    log_info "Лог пишется в: ${LOG_FILE}"

    if ! check_dependencies; then
        return 1
    fi

    system_info
    resource_info
    docker_info
    service_checks "$@"
}

main "$@"
