# От чистой Ubuntu до первого графика

Пример для одной тестовой машины с Windows 11 x64 и отдельного сервера Ubuntu 24.04 LTS. Замени адреса на свои во всех командах.

| Пример | Что подставить |
|---|---|
| `192.0.2.10` | IPv4 сервера Ubuntu, с которого Windows видит запросы Prometheus |
| `192.0.2.20` | IPv4 компьютера с Windows. Посмотри через `ipconfig` |
| `operator` | Твой пользователь на Ubuntu с доступом по SSH и sudo |

## 1. Ubuntu · установка Docker

На чистом сервере выполни команды ниже. Если Docker с Compose уже установлен, переходи к шагу 2. Для машины с другой установкой Docker сначала сверься с [инструкцией Docker](https://docs.docker.com/engine/install/ubuntu/).

```bash
sudo apt update
sudo apt install -y ca-certificates curl git openssl
sudo install -m 0755 -d /etc/apt/keyrings
sudo curl -fsSL https://download.docker.com/linux/ubuntu/gpg -o /etc/apt/keyrings/docker.asc
sudo chmod a+r /etc/apt/keyrings/docker.asc

echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.asc] https://download.docker.com/linux/ubuntu noble stable" |
  sudo tee /etc/apt/sources.list.d/docker.list

sudo apt update
sudo apt install -y docker-ce docker-ce-cli containerd.io docker-compose-plugin
sudo systemctl enable --now docker
sudo docker compose version
```

## 2. Ubuntu · адреса и пароль

```bash
git clone https://github.com/Valery-Odd/windows-security-monitoring.git
cd windows-security-monitoring
cp -n prometheus/targets.example.yml prometheus/targets.yml
nano prometheus/targets.yml
```

Замени `192.0.2.20` на адрес Windows. Оставь порт 9182. Сохрани через Ctrl+O, Enter и Ctrl+X. Если используется другой антивирус, поставь `defender: "no"`. Это отключит проверку WinDefend в правилах, настройки самого антивируса не изменятся.

Создай пароль один раз. Сохрани значение после знака равенства в менеджере паролей.

```bash
(umask 077 && test ! -e .env && echo "GRAFANA_PASSWORD=$(openssl rand -hex 24)" > .env)
cat .env
```

## 3. Windows · установка экспортера

На тестовом ПК создай папку `C:\Monitoring`. Положи в неё два файла.

- [install.ps1](../windows/install.ps1) из этого проекта. На GitHub нажми **Download raw file**.
- `windows_exporter-0.32.2-amd64.msi` из раздела **Assets** [официального релиза](https://github.com/prometheus-community/windows_exporter/releases/tag/v0.32.2). Сверь SHA256 с опубликованной суммой командой `Get-FileHash C:\Monitoring\*.msi`.

Открой PowerShell **от имени администратора**. Здесь нужен адрес Ubuntu.

```powershell
cd C:\Monitoring
.\install.ps1 -Server 192.0.2.10
Get-Service windows_exporter
```

Ожидаем `Running`. Скрипт ставит службу и запрашивает у MSI правило брандмауэра только для указанного IP. Проверь область действия правила в `wf.msc`. Если политика блокирует скрипт, используй согласованный с администратором способ установки. Для уже установленной службы скрипт завершится без переустановки.

## 4. Ubuntu · проверка и запуск

Вернись в папку проекта на Ubuntu. В первой команде укажи адрес Windows.

```bash
curl -fsS --max-time 10 http://192.0.2.20:9182/metrics | grep '^windows_system_boot_time_timestamp '
sudo docker compose config -q
sudo docker compose run --rm --no-deps --entrypoint promtool prometheus check config /etc/prometheus/prometheus.yml
sudo docker compose run --rm --no-deps --entrypoint promtool prometheus test rules /etc/prometheus/test.yml
sudo docker compose up -d
sudo docker compose ps
```

Если метрики нет, проверь IP, службу и правило брандмауэра. При ошибке тестов сначала исправь конфигурацию. Тесты подставляют вымышленные значения. На ПК ничего останавливать не нужно.

## 5. Компьютер дежурного · вход

В PowerShell или терминале открой туннель и оставь окно открытым.

```bash
ssh -N -L 3000:127.0.0.1:3000 -L 9090:127.0.0.1:9090 operator@192.0.2.10
```

1. Через минуту открой [Targets](http://127.0.0.1:9090/targets). У нужного ПК должно быть **UP**.
2. Войди в [Grafana](http://127.0.0.1:3000) под `admin` с паролем из шага 2. Открой **Dashboards → Windows → 01 · Офис в целом**. В списке один ПК, отвечает один. Для CPU и сети нужны хотя бы два опроса.
3. Проверь [Alerts](http://127.0.0.1:9090/alerts). **Pending** означает, что порог уже пройден, но выдержка времени ещё не истекла.

## Как добавить второй ПК

Повтори шаг 3 на новом ПК. На Ubuntu добавь адрес в `prometheus/targets.yml`. Пример с разными антивирусами выглядит так.

```yaml
- targets: ["192.0.2.20:9182"]
  labels:
    defender: "yes"
- targets: ["192.0.2.21:9182"]
  labels:
    defender: "no"
```

Prometheus перечитает список автоматически. Каждый адрес указывай один раз. Если менял сами правила, повтори проверки шага 4 и выполни `sudo docker compose restart prometheus`.

## Если что-то пошло не так

- Нет панелей — посмотри `sudo docker compose logs --tail=60 grafana`.
- Нет целей — проверь имя и отступы в `prometheus/targets.yml`, затем `sudo docker compose logs --tail=60 prometheus`.
- Пароль из .env не подходит — Grafana применяет его при создании базы. Изменение файла не сбрасывает действующий пароль.
- Для остановки выполни `sudo docker compose down`. Именованные тома сохранятся. Для повторного запуска используй `sudo docker compose up -d`.
