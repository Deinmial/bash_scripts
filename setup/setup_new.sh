#!/bin/bash
# Скрипт первоначальной настройки Alt Linux
# Запускать от root
# Перед запуском убедиться, что в SRC_DIR (ниже в коде есть переменная) есть
# 1) ssh ключи
# 2) шрифт
# 3) openssh
# 4) klnagent64
# 5) r7-office
# Также убедиться, что настроена сеть, поставлен прокси и исключение для справок БК (127.0.0.1,localhost,::1)
# После выполнения скрипта нужно поставить криптопро (драйвера), настроить screensaver, импортировать сертификаты, поставить ПО для документооборта, настроить печать, поставить лицензию на р7

set -e # Останавливать выполнение при ошибке

# Цвета для логов
GREEN='\033[0;32m'
RED='\033[0;31m'
NC='\033[0m'

REBOOT_AFTER="${REBOOT_AFTER:-yes}"

log() {
    echo -e "${GREEN}[INFO] $1${NC}"
}

error_exit() {
    echo -e "${RED}[ERROR] $1${NC}" >&2
    exit 1
}

# Проверка прав root
if [ "$(id -u)" != "0" ]; then
   error_exit "Скрипт должен выполняться от root"
fi

# Путь к исходным файлам
# Автоматическое определение пути к скрипту
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SRC_DIR="$SCRIPT_DIR"

# ---------------------------------------------------------
# >>> ПРОКСИ И СЕРТИФИКАТЫ
# ---------------------------------------------------------
log "Настройка системных прокси в /etc/sysconfig/network..."

NETWORK_CFG="/etc/sysconfig/network"

# Резервная копия исходного файла
if [ -f "$NETWORK_CFG" ] && [ ! -f "${NETWORK_CFG}.bak" ]; then
    cp "$NETWORK_CFG" "${NETWORK_CFG}.bak"
fi

# Удаляем всё, начиная с 14-й строки (старые настройки прокси)
if [ -f "$NETWORK_CFG" ]; then
    sed -i '14,$d' "$NETWORK_CFG"
else
    touch "$NETWORK_CFG"
fi

# Гарантируем, что в файле есть хотя бы 13 строк (иначе sed '13a' не сработает)
while [ "$(wc -l < "$NETWORK_CFG")" -lt 13 ]; do
    echo "" >> "$NETWORK_CFG"
done

# Добавляем настройки прокси после 13-й строки
# ВАЖНО: 10.3.2.135 добавлен в NO_PROXY, чтобы apt/wget к локальному зеркалу шли напрямую
sed -i '13a\HTTP_PROXY=http://10.3.1.4:8080' "$NETWORK_CFG"
sed -i '14a\HTTPS_PROXY=http://10.3.1.4:8080' "$NETWORK_CFG"
sed -i '15a\FTP_PROXY=http://10.3.1.4:8080' "$NETWORK_CFG"
sed -i '16a\NO_PROXY="10.3.2.135,10.*.*.*,172.16.*.*,172.17.*.*,vsp,*.govirk.ru,*.irkobl.ru,irkobl.ru,gossluzhba.gov.ru,*.gossluzhba.gov.ru,gz.gfu.ru,*.rts-tender.ru,rts-tender.ru,10.38.94.136,test.govirk.ru,127.0.0.1,localhost,::1,*.gfu.ru,sbi.sberbank.ru,ftls.sberbank.ru,auth.kontur.ru,check.kontur.ru,r38-extern.kontur.ru,pfr.kontur.ru,gosuslugi.ru,vks.minzdrav-irkutsk.ru,vks.irzs.ru,tls.gfu.ru,*.roskazna.local,*.ufk34.roskazna.local,ir.nalog.ru,gasu-office.roskazna.ru"' "$NETWORK_CFG"

log "Прокси настроены:"
grep -E '^(HTTP_PROXY|HTTPS_PROXY|FTP_PROXY|NO_PROXY)=' "$NETWORK_CFG" || true

# Экспортируем переменные в текущую сессию, чтобы apt и wget в этом же скрипте их видели
export HTTP_PROXY="http://10.3.1.4:8080"
export HTTPS_PROXY="http://10.3.1.4:8080"
export FTP_PROXY="http://10.3.1.4:8080"
export NO_PROXY="10.3.2.135,10.*.*.*,172.16.*.*,172.17.*.*,vsp,*.govirk.ru,*.irkobl.ru,irkobl.ru,gossluzhba.gov.ru,*.gossluzhba.gov.ru,gz.gfu.ru,*.rts-tender.ru,rts-tender.ru,zakupki.gov.ru,*.zakupki.gov.ru,10.38.94.136,test.govirk.ru,127.0.0.1,localhost,::1,*.gfu.ru,sbi.sberbank.ru,ftls.sberbank.ru,auth.kontur.ru,check.kontur.ru,r38-extern.kontur.ru,pfr.kontur.ru,gosuslugi.ru,vks.minzdrav-irkutsk.ru,vks.irzs.ru,tls.gfu.ru,*.roskazna.local,*.ufk34.roskazna.local,ir.nalog.ru,gasu-office.roskazna.ru"
export http_proxy="$HTTP_PROXY"
export https_proxy="$HTTPS_PROXY"
export ftp_proxy="$FTP_PROXY"
export no_proxy="$NO_PROXY"

# Загрузка корневых сертификатов с локального сервера
log "Загрузка корневых сертификатов с 10.3.2.135..."
CA_DIR="/etc/pki/ca-trust/source/anchors"
mkdir -p "$CA_DIR"

wget -P "$CA_DIR" "http://10.3.2.135/certs//ideco_ca.crt"
wget -P "$CA_DIR" "http://10.3.2.135/certs//utm.crt"

log "Обновление хранилища доверенных сертификатов..."
update-ca-trust

log "Прокси и сертификаты настроены"
# ---------------------------------------------------------
# <<< КОНЕЦ БЛОКА ПРОКСИ И СЕРТИФИКАТОВ
# ---------------------------------------------------------

# ---------------------------------------------------------
# НАСТРОЙКИ XRDP
# ---------------------------------------------------------
DESKTOP_ENV="mate"

case "$DESKTOP_ENV" in
    mate)     SESSION_CMD="mate-session" ;;
    xfce4)    SESSION_CMD="startxfce4" ;;
    gnome)    SESSION_CMD="gnome-session" ;;
    kde)      SESSION_CMD="startkde" ;;       # startplasma-x11 для новых версий
    cinnamon) SESSION_CMD="cinnamon-session" ;;
    *)        SESSION_CMD="mate-session" ;;     # По умолчанию
esac

# Пользователи для RDP для группы tsusers
RDP_USERS=("d.homyakov" "altws10admin" "a.shapkin")

# ---------------------------------------------------------
# ФУНКЦИИ
# ---------------------------------------------------------

# Настройки для sshd_config
apply_ssh_config() {
    local file=$1
    # Port
    sed -i 's/^#*Port .*/Port 25372/' "$file"
    grep -q "^Port " "$file" || echo "Port 25372" >> "$file"

    # PermitRootLogin
    sed -i 's/^#*PermitRootLogin .*/PermitRootLogin without-password/' "$file"
    grep -q "^PermitRootLogin " "$file" || echo "PermitRootLogin without-password" >> "$file"

    # MaxAuthTries
    sed -i 's/^#*MaxAuthTries .*/MaxAuthTries 3/' "$file"
    grep -q "^MaxAuthTries " "$file" || echo "MaxAuthTries 3" >> "$file"

    # PubkeyAuthentication
    sed -i 's/^#*PubkeyAuthentication .*/PubkeyAuthentication yes/' "$file"
    grep -q "^PubkeyAuthentication " "$file" || echo "PubkeyAuthentication yes" >> "$file"

    # PasswordAuthentication
    sed -i 's/^#*PasswordAuthentication .*/PasswordAuthentication no/' "$file"
    grep -q "^PasswordAuthentication " "$file" || echo "PasswordAuthentication no" >> "$file"

    # PermitEmptyPasswords
    sed -i 's/^#*PermitEmptyPasswords .*/PermitEmptyPasswords no/' "$file"
    grep -q "^PermitEmptyPasswords " "$file" || echo "PermitEmptyPasswords no" >> "$file"

    # AllowAgentForwarding
    sed -i 's/^#*AllowAgentForwarding .*/AllowAgentForwarding no/' "$file"
    grep -q "^AllowAgentForwarding " "$file" || echo "AllowAgentForwarding no" >> "$file"

    # X11Forwarding
    sed -i 's/^#*X11Forwarding .*/X11Forwarding yes/' "$file"
    grep -q "^X11Forwarding " "$file" || echo "X11Forwarding yes" >> "$file"
}

# Добавление SSH ключа
add_key_to_authorized() {
    local user=$1
    local key_file=$2
    local home_dir
    local user_group

    if [ "$user" == "root" ]; then
        home_dir="/root"
    else
        # Проверяем существование пользователя в системе
        if ! id -u "$user" >/dev/null 2>&1; then
            log "WARNING: Пользователь $user не найден в системе, ключи пропущены"
            return
        fi

        # Определяем домашнюю директорию из passwd
        home_dir=$(getent passwd "$user" | cut -d: -f6)

        # Если getent вернул пустоту или стандартный путь не подходит, используем статический путь
        if [ -z "$home_dir" ] || [ "$home_dir" == "/nonexistent" ]; then
            home_dir="/home/GOVIRK.RU/$user"
        fi
    fi

    local ssh_dir="$home_dir/.ssh"
    local auth_keys="$ssh_dir/authorized_keys"

    # Получаем основную группу пользователя
    user_group=$(id -gn "$user" 2>/dev/null)
    if [ -z "$user_group" ]; then
        user_group="$user"
    fi

    # ВАЖНО: Создаем домашнюю директорию, если её нет (для доменных пользователей)
    if [ ! -d "$home_dir" ]; then
        log "Создание домашней директории для $user: $home_dir"
        mkdir -p "$home_dir"
        chown "$user":"$user_group" "$home_dir"
        chmod 755 "$home_dir"
    fi

    # Создаем .ssh
    mkdir -p "$ssh_dir"
    chmod 700 "$ssh_dir"
    chown "$user":"$user_group" "$ssh_dir"

    if [ -f "$key_file" ]; then
        local key_content
        key_content=$(cat "$key_file")

        if [ -z "$key_content" ]; then
            log "WARNING: Файл ключа $key_file пустой"
            return
        fi

        # Создаем authorized_keys если нет
        if [ ! -f "$auth_keys" ]; then
            touch "$auth_keys"
            chmod 600 "$auth_keys"
            chown "$user":"$user_group" "$auth_keys"
        fi

        # Проверяем дубликаты
        if grep -qF "$key_content" "$auth_keys" 2>/dev/null; then
            log "Ключ для $user уже есть"
        else
            echo "$key_content" >> "$auth_keys"
            chmod 600 "$auth_keys"
            chown "$user":"$user_group" "$auth_keys"
            log "Ключ для $user добавлен из $(basename $key_file)"
        fi
    else
        log "WARNING: Файл ключа $key_file не найден"
    fi
}

# Поиск последнего RPM пакета по шаблону имени
find_latest_rpm() {
    local pattern=$1
    local dir=$2

    # Ищем файлы, сортируем по версии (естественная сортировка) и берем последний
    local latest=$(ls -1 "$dir"/$pattern 2>/dev/null | sort -V | tail -n 1)

    if [ -z "$latest" ]; then
        echo ""
    else
        echo "$latest"
    fi
}

# Состояние установки
SETUP_STATE_DIR="/var/lib/alt-setup"
mkdir -p "$SETUP_STATE_DIR"

# Установка пакета из SRC_DIR с fallback на "уже установлен"
install_pkg_if_present() {
    local pkg_path="$1"
    local rpm_name="$2"
    if [ -n "$pkg_path" ] && [ -f "$pkg_path" ]; then
        log "Найден пакет: $(basename "$pkg_path")"
        apt-get install -y "$pkg_path"
        return 0
    fi
    if rpm -q "$rpm_name" >/dev/null 2>&1; then
        log "$rpm_name уже установлен — пропуск установки"
        return 0
    fi
    error_exit "Пакет $rpm_name не найден в $SRC_DIR и не установлен"
}

# ---------------------------------------------------------
# 1. Подготовка SSH
# ---------------------------------------------------------
log "Настройка SSH ключей и базовой конфигурации..."

# 1. Мой ключ (в root и в мой пользователь)
add_key_to_authorized "root" "$SRC_DIR/1_ssh/id_ed25519.pub"
add_key_to_authorized "d.homyakov" "$SRC_DIR/1_ssh/id_ed25519.pub"

# 2. Ключ второго админа (только в root)
add_key_to_authorized "root" "$SRC_DIR/2_ssh/id_ed25519.pub"

# Применяем конфиг к текущему sshd (чтобы не потерять доступ до сборки нового)
SSHD_CONFIG_OLD="/etc/openssh/sshd_config"
if [ -f "$SSHD_CONFIG_OLD" ]; then
    apply_ssh_config "$SSHD_CONFIG_OLD"
    systemctl enable sshd
    systemctl is-active --quiet sshd && systemctl restart sshd || systemctl start sshd
fi

# ---------------------------------------------------------
# 2. Настройка /etc/hosts
# ---------------------------------------------------------
log "Настройка /etc/hosts..."
grep -qxF "10.3.1.201.1	Vs" /etc/hosts || echo "10.3.1.201.1	Vs" >> /etc/hosts
grep -qxF "10.3.1.25		Kodeks" /etc/hosts || echo "10.3.1.25		Kodeks" >> /etc/hosts
grep -qxF "10.38.94.5	glad1" /etc/hosts || echo "10.38.94.5	glad1" >> /etc/hosts

# ---------------------------------------------------------
# 3. Репозитории
# ---------------------------------------------------------
log "Настройка репозиториев..."
apt-repo rm all 2>/dev/null || true
apt-repo add rpm http://10.3.2.135/mirror p10/branch/noarch classic
apt-repo add rpm http://10.3.2.135/mirror p10/branch/x86_64 classic
apt-repo add rpm http://10.3.2.135/mirror p10/branch/x86_64-i586 classic
apt-repo add rpm http://10.3.2.135/own x86_64 own

# ---------------------------------------------------------
# 4. Обновление системы и зависимости для сборки
# ---------------------------------------------------------
log "Обновление пакетной базы и установка зависимостей..."
apt-get update -y
# gcc, make и devel-пакеты нужны для сборки OpenSSH из исходников
apt-get install -y libjansson4 p7zip expect newt52 gcc make zlib-devel openssl-devel pam-devel
apt-get dist-upgrade -y

# ---------------------------------------------------------
# 5. Сетевой диск (pam_mount + cifs)
# ---------------------------------------------------------
log "Установка пакетов для сетевого диска..."
apt-get install -y pam_mount cifs-utils systemd-settings-enable-kill-user-processes

log "Настройка PAM..."
PAM_FILE="/etc/pam.d/system-auth"

[ -f "${PAM_FILE}.bak" ] || cp "$PAM_FILE" "${PAM_FILE}.bak"

sed -i '/pam_mount.so/d' "$PAM_FILE"
sed -i '/pam_succeed_if.so.*systemd-user/d' "$PAM_FILE"

echo "session         [success=1 default=ignore] pam_succeed_if.so  service = systemd-user quiet" >> "$PAM_FILE"
echo "session         optional        pam_mount.so" >> "$PAM_FILE"

if [ -f "$SRC_DIR/pam_mount.conf.xml" ]; then
    cp -f "$SRC_DIR/pam_mount.conf.xml" /etc/security/pam_mount.conf.xml
    log "Конфиг pam_mount обновлен"
else
    error_exit "Файл $SRC_DIR/pam_mount.conf.xml не найден"
fi

# ---------------------------------------------------------
# 6. Установка R7-Office
# ---------------------------------------------------------
log "Поиск и установка последней версии R7-Office..."

# Ищем все rpm пакеты r7-office в директории
R7_PKG=$(find_latest_rpm "r7-office-*.rpm" "$SRC_DIR")
install_pkg_if_present "$R7_PKG" "r7-office"

# ---------------------------------------------------------
# 7. Шрифты
# ---------------------------------------------------------
log "Установка шрифтов..."
FONT_SRC="$SRC_DIR/fonts/TimesNewRomanRegular.ttf"
if [ -f "$FONT_SRC" ]; then
    cp -f "$FONT_SRC" /usr/share/fonts/
    fc-cache -f -v > /dev/null 2>&1
    log "Шрифт Times New Roman установлен"
else
    log "WARNING: Шрифт не найден"
fi

# ---------------------------------------------------------
# 8. Kaspersky klnagent64
# ---------------------------------------------------------
log "Поиск и установка последней версии Kaspersky klnagent64..."

KLN_PKG=$(find_latest_rpm "klnagent64-*.rpm" "$SRC_DIR")
install_pkg_if_present "$KLN_PKG" "klnagent64"

KLN_MARKER="$SETUP_STATE_DIR/klnagent.done"
KLN_SERVICE_ACTIVE=0
if systemctl is-active --quiet klpagent 2>/dev/null; then
    KLN_SERVICE_ACTIVE=1
fi

if [ -f "$KLN_MARKER" ] || [ "$KLN_SERVICE_ACTIVE" = "1" ]; then
    log "Kaspersky Agent уже настроен (маркер/сервис klpagent активен) — пропуск postinstall"
    # На случай, если маркер есть, а сервис выключен — включим
    systemctl enable --now klpagent 2>/dev/null || true
else
    log "Запуск postinstall.pl для Kaspersky Agent..."
    set +e
    /usr/bin/expect << 'EOD'
    set timeout 60
    spawn /opt/kaspersky/klnagent64/lib/bin/setup/postinstall.pl

    # 1. Ждем немного, пока появится текст лицензии, и закрываем его (q)
    sleep 5
    send "q\r"

    # Небольшая пауза, чтобы установщик осознал, что текст прочитан
    sleep 5

    # 2. Принимаем соглашение (Y)
    send "Y\r"

    # 3. IP адрес сервера
    expect "DNS-name"
    send "10.38.94.5\r"

    # 4. Порт (Enter - по умолчанию 14000)
    expect "port number"
    send "\r"

    # 5. SSL Порт (Enter - по умолчанию 13000)
    expect "ssl port number"
    send "\r"

    # 6. Подтверждение SSL (Enter - по умолчанию Y)
    expect "SSL encryption"
    send "\r"

    # 7. Режим шлюза (Enter - по умолчанию 1)
    expect "gateway mode"
    send "\r"

    expect eof
EOD
    EXPECT_RC=$?
    set -e

    if [ $EXPECT_RC -eq 0 ] && systemctl is-active --quiet klpagent 2>/dev/null; then
        touch "$KLN_MARKER"
        log "Kaspersky Agent настроен (маркер создан: $KLN_MARKER)"
    else
        log "WARNING: postinstall.pl вернул код $EXPECT_RC или сервис klpagent не активен."
        log "WARNING: проверьте настройку агента вручную. Маркер не создан."
    fi
fi

# ---------------------------------------------------------
# 8.1. Kaspersky Endpoint Security (KESL)
# ---------------------------------------------------------
log "Поиск и установка последней версии Kaspersky Endpoint Security (KESL)..."

# Используем шаблон kesl-[0-9]*, чтобы случайно не захватить kesl-gui
KESL_PKG=$(find_latest_rpm "kesl-[0-9]*.rpm" "$SRC_DIR")
install_pkg_if_present "$KESL_PKG" "kesl"

KESL_MARKER="$SETUP_STATE_DIR/kesl.done"
KESL_SERVICE_ACTIVE=0
if systemctl is-active --quiet kesl 2>/dev/null; then
    KESL_SERVICE_ACTIVE=1
fi

if [ -f "$KESL_MARKER" ] || [ "$KESL_SERVICE_ACTIVE" = "1" ]; then
    log "KESL уже настроен (маркер/сервис kesl активен) — пропуск kesl-setup.pl"
    systemctl enable --now kesl 2>/dev/null || true
else
    log "Запуск автоматической настройки KESL (kesl-setup.pl)..."
    set +e
    /usr/bin/expect << 'EOD'
    set timeout 120
    spawn /opt/kaspersky/kesl/bin/kesl-setup.pl

    # Последовательность действий хз чё требуют
    expect "Light Agent mode"
    send "\r"
    sleep 5

    expect "Response Agent mode"
    send "\r"
    sleep 5

    expect "locales"
    send "\r"
    sleep 5

    expect "License Agreement"
    send "\r"
    sleep 5

    send "q\r"
    sleep 5

    expect "License Agreement"
    send "y\r"
    sleep 5

    expect "Privacy Policy"
    send "y\r"
    sleep 5

    expect "Kaspersky Security Network Statement"
    send "y\r"
    sleep 5

    send "\r"
    sleep 30

    expect "updatable kernel"
    send "\r"

    expect eof
EOD
    EXPECT_RC=$?
    set -e

    if [ $EXPECT_RC -eq 0 ] && systemctl is-active --quiet kesl 2>/dev/null; then
        touch "$KESL_MARKER"
        log "KESL успешно настроен (маркер создан: $KESL_MARKER)"
    else
        log "WARNING: kesl-setup.pl вернул код $EXPECT_RC или сервис kesl не активен."
        log "WARNING: проверьте настройку KESL вручную. Маркер не создан."
    fi
fi

# ---------------------------------------------------------
# 8.2. Kaspersky Endpoint Security GUI (KESL-GUI)
# ---------------------------------------------------------
log "Поиск и установка Kaspersky Endpoint Security GUI..."

KESL_GUI_PKG=$(find_latest_rpm "kesl-gui-*.rpm" "$SRC_DIR")
install_pkg_if_present "$KESL_GUI_PKG" "kesl-gui"

# ---------------------------------------------------------
# 9. Yandex Browser
# ---------------------------------------------------------
log "Установка Yandex Browser..."
apt-get install -y apt-conf-yandex-browser

# Функция: apt-get update с повторами (прокси бывает нестабилен)
apt_update_retry() {
    local max_attempts="${1:-3}"
    local attempt=1
    local delay=5

    while [ "$attempt" -le "$max_attempts" ]; do
        log "apt-get update — попытка $attempt из $max_attempts..."
        if apt-get update -y; then
            log "apt-get update успешен (попытка $attempt)"
            return 0
        fi
        log "WARNING: apt-get update упал (попытка $attempt)"
        apt-get clean
        rm -rf /var/lib/apt/lists/partial/*
        if [ "$attempt" -lt "$max_attempts" ]; then
            log "Пауза ${delay}с перед следующей попыткой..."
            sleep "$delay"
            delay=$((delay * 2))   # 5 -> 10 -> 20
        fi
        attempt=$((attempt + 1))
    done

    return 1
}

if ! apt_update_retry 3; then
    error_exit "apt-get update не удался после 3 попыток"
fi

apt-get install -y yandex-browser-stable

# ---------------------------------------------------------
# 10. Сборка и установка OpenSSH 10.3p1
# ---------------------------------------------------------
log "Проверка/сборка OpenSSH 10.3p1..."
OPENSSH_SRC="$SRC_DIR/openssh-10.3p1"
NEED_VER="10.3p1"

current_ver=$(ssh -V 2>&1 | sed -n 's/^OpenSSH_\([^ ,]*\).*/\1/p')

if [ "$current_ver" = "$NEED_VER" ]; then
    log "OpenSSH $NEED_VER уже установлен — пропуск сборки"
else
    if [ -d "$OPENSSH_SRC" ]; then
        cd "$OPENSSH_SRC"
        chmod +x configure
        [ -f ./ssh-keygen ] && chmod +x ssh-keygen
        ./configure --prefix=/usr --sysconfdir=/etc/ssh --with-pam --with-systemd
        make -j"$(nproc)"
        make install
        ssh -V
        mkdir -p /etc/ssh
        NEW_SSHD_CONFIG="/etc/ssh/sshd_config"
        if [ ! -f "$NEW_SSHD_CONFIG" ]; then
            if [ -f /etc/ssh/sshd_config.default ]; then
                cp /etc/ssh/sshd_config.default "$NEW_SSHD_CONFIG"
            elif [ -f /etc/openssh/sshd_config.default ]; then
                cp /etc/openssh/sshd_config.default "$NEW_SSHD_CONFIG"
            else
                printf '# Generated by setup script\nInclude /etc/ssh/sshd_config.d/*.conf\n' > "$NEW_SSHD_CONFIG"
            fi
        fi
        apply_ssh_config "$NEW_SSHD_CONFIG"
        systemctl daemon-reload
        systemctl restart sshd
        cd - >/dev/null
        log "OpenSSH $NEED_VER установлен и запущен"
    else
        error_exit "OpenSSH $NEED_VER не установлен и папка с исходниками не найдена: $OPENSSH_SRC"
    fi
fi

# ---------------------------------------------------------
# 11. Ядро
# ---------------------------------------------------------
log "Обновление ядра..."
apt-get install -y update-kernel
update-kernel -y

# ---------------------------------------------------------
# 12. XRDP
# ---------------------------------------------------------
log "Настройка XRDP для $DESKTOP_ENV..."

apt-get install -y xrdp

STARTWM="/etc/xrdp/startwm.sh"
sed -i '/mate-session/d; /startxfce4/d; /gnome-session/d; /startkde/d; /cinnamon-session/d' "$STARTWM"
if grep -q "exit 0" "$STARTWM"; then
    sed -i "/^exit 0/i\\$SESSION_CMD" "$STARTWM"
else
    printf '%s\nexit 0\n' "$SESSION_CMD" >> "$STARTWM"
fi

getent group tsusers >/dev/null 2>&1 || groupadd tsusers

for user in "${RDP_USERS[@]}"; do
    if id -u "$user" >/dev/null 2>&1; then
        usermod -aG tsusers "$user"
        log "Пользователь $user добавлен в tsusers"
    else
        log "WARNING: Пользователь $user не найден"
    fi
done

systemctl enable xrdp
systemctl is-active --quiet xrdp && log "xrdp уже запущен" || systemctl start xrdp
log "XRDP запущен"

# ---------------------------------------------------------
# 13. Node Exporter
# ---------------------------------------------------------
log "Установка Prometheus Node Exporter..."

NODE_EXPORTER_BIN="$SRC_DIR/node_exporter"

if [ -f "$NODE_EXPORTER_BIN" ]; then
    # Перемещаем бинарник
    cp -f "$NODE_EXPORTER_BIN" /usr/bin/node_exporter
    chmod +x /usr/bin/node_exporter
elif [ -x /usr/bin/node_exporter ]; then
    log "node_exporter уже установлен (/usr/bin/node_exporter) — пропуск копирования"
else
    error_exit "Бинарник node_exporter не найден и не установлен: $NODE_EXPORTER_BIN"
fi

# Создаем пользователя
if ! id -u node_exporter >/dev/null 2>&1; then
    useradd -rs /bin/false node_exporter
    log "Пользователь node_exporter создан"
else
    log "Пользователь node_exporter уже существует"
fi

# Меняем владельца
chown node_exporter:node_exporter /usr/bin/node_exporter

# Создаем systemd unit файл
cat > /etc/systemd/system/node_exporter.service << 'EOF'
[Unit]
Description=Prometheus Node Exporter
After=network.target

[Service]
User=node_exporter
Group=node_exporter
Type=simple
Restart=on-failure
ExecStart=/usr/bin/node_exporter

[Install]
WantedBy=multi-user.target
EOF

log "Systemd unit файл создан"

# Перезагружаем systemd и запускаем сервис
systemctl daemon-reload
systemctl enable --now node_exporter

log "Node Exporter установлен и запущен"

# ---------------------------------------------------------
# 14. Установка Справки БК
# ---------------------------------------------------------
log "Поиск и установка последней версии Справки БК..."

# Ищем все rpm пакеты SpravkiBk в директории
BK_PKG=$(find_latest_rpm "SpravkiBk-*.rpm" "$SRC_DIR")
install_pkg_if_present "$BK_PKG" "SpravkiBk"

if [ -f /opt/spravki-bk/chrome-sandbox ]; then
    chown root:root /opt/spravki-bk/chrome-sandbox
    chmod 4755 /opt/spravki-bk/chrome-sandbox
else
    log "/opt/spravki-bk/chrome-sandbox не найден — проверьте установку Справки БК"
fi

# ---------------------------------------------------------
# 15. Запрет USB-накопителей через udev
# ---------------------------------------------------------
log "Настройка запрета USB mass storage через udev..."

UDEV_RULE="/etc/udev/rules.d/99-block-usb-storage.rules"

cat > "$UDEV_RULE" <<'EOF'
# /etc/udev/rules.d/99-block-usb-storage.rules
# Блокировка USB-накопителей (сгенерировано alt-setup)

# 1. Деавторизуем USB-интерфейс mass storage (класс 08) на уровне ядра
SUBSYSTEM=="usb", ATTR{bInterfaceClass}=="08", ATTR{authorized}="0"

# 2. Дополнительно: говорим udisks/десктопу не трогать USB-блочные устройства
SUBSYSTEM=="block", ENV{ID_BUS}=="usb", ENV{UDISKS_IGNORE}="1"
SUBSYSTEM=="block", ENV{ID_BUS}=="usb", ENV{UDISKS_AUTO}="0"
EOF

chmod 644 "$UDEV_RULE"

log "Перезагрузка правил udev..."
udevadm control --reload-rules
udevadm trigger

log "Правило установлено: $UDEV_RULE"

# ---------------------------------------------------------
# 16. Перезагрузка
# ---------------------------------------------------------
log "========================================="
log "НАСТРОЙКА ЗАВЕРШЕНА"
log "========================================="

if [ "$REBOOT_AFTER" = "yes" ]; then
    log "Перезагрузка через 10 секунд (REBOOT_AFTER=no чтобы отменить)..."
    for i in {10..1}; do echo -n "$i "; sleep 1; done; echo ""
    reboot
else
    log "Перезагрузка пропущена (REBOOT_AFTER=no)"
fi
