# Что попадает на графики

Опрос идёт раз в 30 секунд. Экспортер читает шесть групп счётчиков. [Фильтр Prometheus](../prometheus/prometheus.yml) оставляет в базе только нужные ряды. Передача с ПК до фильтрации включает и другие показатели этих групп.

| Метрика | Как читаем |
|---|---|
| `up{job="windows"}` | Сам Prometheus ставит 1 при успешном опросе и 0 при ошибке. Если адрес удалить из списка, ряд пропадёт |
| `windows_cpu_time_seconds_total` | Берём долю простоя idle за 5 минут, усредняем по ядрам и вычитаем из 100% |
| `windows_memory_available_bytes`, `windows_memory_physical_total_bytes` | Из 100% вычитаем долю доступной физической памяти |
| `windows_logical_disk_free_bytes`, `windows_logical_disk_size_bytes` | Для каждого тома с буквой и ненулевым размером показываем свободный объём в ГиБ и его долю в процентах. Формула — свободно / размер × 100 |
| `windows_system_boot_time_timestamp` | Текущее время минус время загрузки Windows |
| `windows_net_bytes_received_total`, `windows_net_bytes_sent_total` | Средняя скорость за 5 минут в байтах/с. Виртуальные адаптеры могут привести к двойному учёту |
| `windows_service_state{state="running"}` | 1 — работает, 0 — другое состояние. Пробел на графике означает отсутствие данных |

В первые пять минут после подключения ПК графики CPU и скорости сети могут искажать нагрузку. Дождись, пока накопится полное окно измерений.

Prometheus заранее вычисляет CPU, память и свободное место в [rules.yml](../prometheus/rules.yml). Дашборды и тревоги используют одни и те же результаты.

## Какие службы проверяем

| Имя | Назначение | Когда тревожимся |
|---|---|---|
| EventLog | Журнал событий Windows | Всегда при остановке дольше минуты |
| MpsSvc | Брандмауэр Windows | Как для EventLog. Работа службы не гарантирует, что включены все профили |
| W32Time | Служба времени | Как для EventLog. На ПК вне домена служба может штатно останавливаться между запусками. Проверяй это перед разбором тревоги |
| WinDefend | Антивирус Microsoft Defender | Только если у цели стоит `defender: "yes"`. Статус службы не показывает актуальность баз |
| TermService | Удалённый рабочий стол | Только график. Не показывает подключения пользователей |
| Spooler | Печать | Только график. Службу могут отключить по политике |

Для проверки открой [Prometheus](http://127.0.0.1:9090/query) и выполни запрос. Замени адрес на свой.

```promql
windows_service_state{instance="192.0.2.20:9182",state="running"}
```

Сравни результат с командой на Windows.

```powershell
Get-Service EventLog,MpsSvc,W32Time,WinDefend,TermService,Spooler
```

[Справочник Windows Exporter](https://github.com/prometheus-community/windows_exporter/tree/v0.32.2/docs) · [Правила оповещений Prometheus](https://prometheus.io/docs/prometheus/latest/configuration/alerting_rules/)
