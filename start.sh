#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"

ip=${1:-}
targets=prometheus/targets.yml

fail() {
    echo "$1" >&2
    exit 1
}

if (( $# > 1 )) || [[ ! -e $targets && -z $ip ]]; then
    fail "Укажи один IPv4 компьютера с Windows. Пример команды — bash start.sh 192.0.2.20"
fi

if [[ -n $ip ]]; then
    octet='(0|[1-9][0-9]{0,2})'
    [[ $ip =~ ^$octet\.$octet\.$octet\.$octet$ ]] || fail "Нужен IPv4 без порта."
    IFS=. read -r a b c d <<< "$ip"
    (( a > 0 && a < 224 && a != 127 && b < 256 && c < 256 && d < 256 )) || fail "Проверь IPv4 компьютера."
fi

sudo docker compose version
if [[ ! -e $targets ]]; then
    (umask 022 && sed "s/192\.0\.2\.20/$ip/" prometheus/targets.example.yml > "$targets")
elif [[ -n $ip ]] && ! grep -Fq "\"$ip:9182\"" "$targets"; then
    fail "Список уже есть. Добавь адрес в $targets и запусти bash start.sh без аргументов."
fi
if [[ ! -e .env ]]; then
    password=$(openssl rand -hex 24)
    (umask 077 && printf 'GRAFANA_PASSWORD=%s\n' "$password" > .env)
fi

sudo docker compose config -q
sudo docker compose run --rm --no-deps --entrypoint promtool prometheus check config /etc/prometheus/prometheus.yml
sudo docker compose up -d
sudo docker compose ps
echo "Логин Grafana — admin. Начальный пароль можно посмотреть командой cat .env"
echo "Через минуту проверь статус ПК в Prometheus на странице /targets."
