# Установка и обслуживание

[Первый запуск на Windows и Ubuntu](../README.md#как-запустить)

## Если Docker уже есть

На Ubuntu проверь, что доступны Docker и Compose. Скрипту нужен вариант команды с пробелом — `docker compose`.

```bash
sudo docker info > /dev/null
sudo docker compose version
sudo apt update
sudo apt install -y git openssl curl
```

Если обе проверки прошли, пропусти установку Docker в README. Для Docker CE из репозитория Docker нужен пакет `docker-compose-plugin`, для `docker.io` из Ubuntu — `docker-compose-v2`. Не смешивай эти два способа установки.

При первом запуске сервер скачает образы `prom/prometheus:v3.17.0` и `grafana/grafana:13.4.1`. Если уже работаешь за этим сервером в браузере, можешь открыть Grafana и Prometheus на localhost без SSH-туннеля.

## Если Windows без интернета

С другого компьютера перенеси в `C:\Monitoring` два файла.

- [install.ps1](../windows/install.ps1) из этого проекта. На GitHub нажми **Download raw file**.
- [windows_exporter-0.32.2-amd64.msi](https://github.com/prometheus-community/windows_exporter/releases/download/v0.32.2/windows_exporter-0.32.2-amd64.msi) из [официального релиза](https://github.com/prometheus-community/windows_exporter/releases/tag/v0.32.2).

В PowerShell от имени администратора укажи адрес Ubuntu.

```powershell
cd C:\Monitoring
.\install.ps1 -Server 192.0.2.10
```

Скрипт проверит контрольную сумму локального файла. При несовпадении установка остановится. Если политика организации не позволяет запускать скрипты, используй согласованный способ развёртывания MSI.

## Как добавить ещё один ПК

1. Установи Windows Exporter на новом компьютере с тем же адресом Ubuntu в `-Server`.
2. В папке проекта на Ubuntu открой `prometheus/targets.yml` в текстовом редакторе. Например, `nano prometheus/targets.yml`.
3. Добавь адрес нового ПК в список. Оставь по два пробела на уровень отступа. В nano сохрани файл через Ctrl+O, Enter и выйди через Ctrl+X.

```yaml
- targets:
    - "192.0.2.20:9182"
    - "192.0.2.21:9182"
  labels:
    defender: "yes"
```

Prometheus подхватит изменение сам. Через минуту проверь оба адреса в [Targets](http://127.0.0.1:9090/targets). Для каждого ПК нужен только один адрес. Если он меняется после перезагрузки, закрепи адрес на DHCP-сервере или обнови список.

### Если установлен другой антивирус

Для таких ПК создай отдельную группу в том же файле. Перемести в неё нужные адреса.

```yaml
- targets:
    - "192.0.2.20:9182"
  labels:
    defender: "yes"

- targets:
    - "192.0.2.21:9182"
  labels:
    defender: "no"
```

Значение `"no"` отключает тревогу по WinDefend для этой группы. Статус службы останется виден на графике, если она установлена. Скрипты не меняют настройки антивируса.

## Если нет данных

Сначала посмотри на [Targets](http://127.0.0.1:9090/targets). Дальнейшие действия зависят от того, что там видно.

| Что видишь | Что проверить |
|---|---|
| Страница не открывается | Запущен ли SSH-туннель и работают ли контейнеры. На Ubuntu выполни `sudo docker compose ps` |
| Список пуст | Проверь имя `prometheus/targets.yml`, адреса и отступы. Посмотри `sudo docker compose logs --tail=50 prometheus` |
| У ПК стоит DOWN | Прочитай Last Error. Проверь службу на Windows и доступ с Ubuntu по командам ниже |
| У ПК стоит UP, но нет части графиков | Выбери нужный адрес и период в Grafana. Для CPU и сети подожди пять минут. При старой установке экспортера сверь включённые коллекторы |
| Нет папки Windows в Grafana | Выполни `sudo docker compose logs --tail=50 grafana` и проверь, что запускаешь проект из его папки |
| Пароль из .env не подходит | Это пароль для создания базы Grafana. После смены пароля в интерфейсе используй новый пароль |

**На Windows** проверь, что служба запущена и слушает порт.

```powershell
Get-Service windows_exporter
Get-NetTCPConnection -LocalPort 9182 -State Listen
```

При повторном запуске установщик пропускает существующую службу. В этом случае проверь в её свойствах список коллекторов `cpu,memory,logical_disk,net,system,service`. В `wf.msc` проверь, что входящее правило TCP 9182 разрешает запросы с IP сервера Ubuntu.

**На Ubuntu** подставь адрес Windows. Должна появиться строка с временем загрузки и числом.

```bash
curl -fsS --max-time 10 http://192.0.2.20:9182/metrics | grep '^windows_system_boot_time_timestamp '
```

## Если SSH пишет Address already in use

Так бывает, если на твоём компьютере уже запущена другая Grafana. Закрой предыдущий туннель через Ctrl+C и открой новый. Замени логин и адрес Ubuntu на свои.

```bash
ssh -N -o ExitOnForwardFailure=yes -L 13000:127.0.0.1:3000 -L 19090:127.0.0.1:9090 operator@192.0.2.10
```

Теперь открой [Grafana](http://127.0.0.1:13000) и [список ПК в Prometheus](http://127.0.0.1:19090/targets). Поменялись только порты на твоём компьютере. На Ubuntu всё остаётся как было.

## Команды на Ubuntu

Выполняй из папки `windows-security-monitoring`.

| Задача | Команда |
|---|---|
| Снова запустить с сохранёнными настройками | `bash start.sh` |
| Проверить контейнеры | `sudo docker compose ps` |
| Посмотреть последние сообщения | `sudo docker compose logs --tail=50` |
| Остановить без удаления истории | `sudo docker compose stop` |
| Запустить тесты правил без изменений на ПК | `sudo docker compose run --rm --no-deps --entrypoint promtool prometheus test rules /etc/prometheus/test.yml` |

Если менял [правила тревог](../prometheus/rules.yml) или [настройки сбора](../prometheus/prometheus.yml), сначала проверь их.

```bash
sudo docker compose run --rm --no-deps --entrypoint promtool prometheus check config /etc/prometheus/prometheus.yml
```

После успешной проверки выполни `sudo docker compose restart prometheus`. Для изменения списка ПК перезапуск не нужен.
