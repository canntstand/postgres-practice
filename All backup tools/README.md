# PostgreSQL Backup Lab

Небольшой лабораторный стенд для изучения резервного копирования и восстановления PostgreSQL. В проекте подготовлена тестовая база, проверено логическое резервное копирование через `pg_dump` и физическое резервирование через `pg_basebackup`.

## Состав проекта

- `docker-compose.yaml` — запуск PostgreSQL 18 и временного сервиса для проверки физического восстановления.
- `.env.example` — шаблон переменных окружения.
- `sql/init.sql` — создание схемы и тестовых данных.
- `backups/` — локальное хранение созданных резервных копий. Каталог исключён из Git.

Тестовая база содержит четыре связанные таблицы: `users`, `products`, `orders` и `order_items`. При первоначальном запуске создаётся по 10 000 записей в каждой таблице. Используются первичные и внешние ключи, ограничения и дополнительные индексы.

## 1. Запуск стенда

Команды ниже выполняются из каталога `All backup tools`.

Создать локальный файл окружения на основе шаблона:

```powershell
Copy-Item .env.example .env
```

Заполнить `.env` собственными значениями `POSTGRES_USER` и `POSTGRES_PASSWORD`, затем запустить основной PostgreSQL:

```powershell
docker compose up -d db
docker compose ps
```

PostgreSQL доступен с хоста на `127.0.0.1:55432`.

Скрипт `sql/init.sql` выполняется автоматически только при первой инициализации пустого Docker volume. Если нужно заново создать лабораторную базу с нуля, можно выполнить:

```powershell
docker compose down -v
docker compose up -d db
```

**Внимание:** `docker compose down -v` удаляет volume вместе с данными PostgreSQL. Использовать эту команду следует только тогда, когда данные стенда больше не нужны.

## 2. Проверка тестовой базы

Подключиться к исходной базе:

```powershell
docker compose exec db sh -c 'psql -U "$POSTGRES_USER" -d db'
```

Проверить количество записей:

```sql
SELECT 'users' AS table_name, COUNT(*) AS row_count FROM users
UNION ALL
SELECT 'products', COUNT(*) FROM products
UNION ALL
SELECT 'orders', COUNT(*) FROM orders
UNION ALL
SELECT 'order_items', COUNT(*) FROM order_items;
```

Ожидаемый результат — по 10 000 записей в каждой таблице.

Проверить, что стоимость заказов совпадает с суммой их позиций:

```sql
SELECT COUNT(*) AS mismatched_orders
FROM orders o
LEFT JOIN (
    SELECT
        order_id,
        SUM(quantity * unit_price)::INTEGER AS total_cost
    FROM order_items
    GROUP BY order_id
) AS sub ON sub.order_id = o.id
WHERE o.cost IS DISTINCT FROM COALESCE(sub.total_cost, 0);
```

Проверить внешние ключи:

```sql
SELECT 'orders.user_id -> users.id' AS fk_check, COUNT(*) AS orphan_rows
FROM orders o
LEFT JOIN users u ON u.id = o.user_id
WHERE u.id IS NULL
UNION ALL
SELECT 'order_items.order_id -> orders.id', COUNT(*)
FROM order_items oi
LEFT JOIN orders o ON o.id = oi.order_id
WHERE o.id IS NULL
UNION ALL
SELECT 'order_items.product_id -> products.id', COUNT(*)
FROM order_items oi
LEFT JOIN products p ON p.id = oi.product_id
WHERE p.id IS NULL;
```

Оба запроса проверки целостности должны возвращать нули.

## 3. Создание логической резервной копии

Для создания дампа используется `pg_dump` из контейнера PostgreSQL. Формат Custom (`-Fc`) позволяет просматривать архив и восстанавливать его с помощью `pg_restore`.

Создать дамп базы `db` во временном каталоге контейнера:

```powershell
docker compose exec -T db sh -c 'pg_dump -U "$POSTGRES_USER" -d db -Fc -f /tmp/db.dump'
```

Посмотреть список объектов в архиве:

```powershell
docker compose exec -T db pg_restore --list /tmp/db.dump
```

Скопировать архив из контейнера в локальный каталог `backups`:

```powershell
docker cp "$(docker compose ps -q db):/tmp/db.dump" ./backups/db.dump
```

## 4. Восстановление логической копии

Для проверки восстановления используется отдельная база `db_restore`. Исходная база `db` при этом не изменяется.

Скопировать дамп обратно в контейнер:

```powershell
docker cp ./backups/db.dump "$(docker compose ps -q db):/tmp/db-restore.dump"
```

Создать пустую базу:

```powershell
docker compose exec -T db sh -c 'createdb -U "$POSTGRES_USER" db_restore'
```

Восстановить архив:

```powershell
docker compose exec -T db sh -c 'pg_restore -U "$POSTGRES_USER" -d db_restore --exit-on-error --verbose /tmp/db-restore.dump'
```

После восстановления подключиться к `db_restore` и повторить SQL-проверки из раздела «Проверка тестовой базы». Количество записей и результаты проверок целостности должны совпасть с исходной базой.

В этом эксперименте восстановление выполнялось в отдельную базу того же PostgreSQL-кластера. Это проверяет логическое восстановление, но не заменяет проверку восстановления после потери всего сервера или его хранилища.

## 5. Резервная копия глобальных объектов

`pg_dump` сохраняет одну базу данных. Для сохранения глобальных объектов PostgreSQL, например ролей и табличных пространств, используется `pg_dumpall --globals-only`.

Создать SQL-файл внутри контейнера:

```powershell
docker compose exec -T db sh -c 'pg_dumpall -U "$POSTGRES_USER" --globals-only --file=/tmp/globals.sql'
```

Скопировать его в локальный каталог:

```powershell
docker cp "$(docker compose ps -q db):/tmp/globals.sql" ./backups/globals.sql
```

`globals.sql` — обычный SQL-скрипт, а не архив Custom. Он может содержать хеши паролей ролей, поэтому его нельзя публиковать или добавлять в Git. Восстановление глобальных объектов в рамках этого эксперимента не выполнялось.

## 6. Физическое резервное копирование через pg_basebackup

В отличие от `pg_dump`, `pg_basebackup` создаёт физическую копию всего кластера PostgreSQL. В эксперименте использовался PostgreSQL 18.7.

Перед созданием копии проверили параметры сервера:

```sql
SHOW wal_level;
SHOW max_wal_senders;
SHOW data_directory;
```

Получили `wal_level = replica`, `max_wal_senders = 10`. Также проверили правила `pg_hba.conf` для подключений с базой `replication`.

Создать физическую копию в каталоге контейнера:

```powershell
docker compose exec -T db sh -c 'pg_basebackup -h 127.0.0.1 -U "$POSTGRES_USER" -D /tmp/basebackup -Fp -Xs -P -v'
```

В этой команде:

- `-D` задаёт каталог резервной копии;
- `-Fp` выбирает обычный файловый формат (plain);
- `-Xs` включает потоковую передачу WAL во время копирования;
- `-P` показывает прогресс;
- `-v` включает подробный вывод.

После завершения команда вывела `base backup completed`.

Проверить физическую копию по манифесту:

```powershell
docker compose exec -T db pg_verifybackup -P /tmp/basebackup
```

Успешная проверка заканчивается сообщением:

```text
backup successfully verified
```

Скопировать каталог на хост:

```powershell
docker cp "$(docker compose ps -q db):/tmp/basebackup" ./backups/basebackup
```

## 7. Проверка запуска физической копии

Чтобы не изменять исходную физическую копию, для запуска PostgreSQL подготовили её отдельную копию:

```powershell
New-Item -ItemType Directory -Force .\backups\basebackup-test
robocopy .\backups\basebackup .\backups\basebackup-test /E
```

В `docker-compose.yaml` для проверки добавлен сервис `restore-test`. Он использует образ PostgreSQL 18, отдельный порт `127.0.0.1:55433` и каталог `backups/basebackup-test`, смонтированный в `/var/lib/postgresql`. Для этого сервиса задано `PGDATA=/var/lib/postgresql`, потому что файлы физической копии находятся непосредственно в корне каталога.

Запустить проверочный экземпляр:

```powershell
docker compose up restore-test
```

В логах нужно дождаться сообщения:

```text
database system is ready to accept connections
```

Подключиться к восстановленному экземпляру:

```powershell
docker compose exec restore-test sh -c 'psql -U "$POSTGRES_USER" -d db'
```

Проверить версию PostgreSQL и состояние recovery:

```sql
SELECT version();
SELECT pg_is_in_recovery();
```

В эксперименте сервер запустился на PostgreSQL 18.7, а `pg_is_in_recovery()` вернул `false`. Также проверили количество записей и целостность данных: все четыре таблицы содержали по 10 000 записей, ошибок в проверках не обнаружено.

**Важно:** PostgreSQL изменяет файлы каталога при запуске. Поэтому для тестового запуска использовалась копия `basebackup-test`, а исходный каталог `basebackup` оставался нетронутым.

После проверки остановить временный сервис:

```powershell
docker compose stop restore-test
```

## 8. Результаты экспериментов

Зафиксированные результаты конкретных запусков:

| Показатель | Результат |
| --- | --- |
| Версия PostgreSQL | 18.7 |
| Записей в каждой тестовой таблице | 10 000 |
| Объектов в логическом архиве (`pg_restore --list`) | 28 |
| Размер `backups/db.dump` | 283 878 байт |
| SHA-256 `db.dump` | `7E2464E483F1A6889DAA46C274B1F190C2C1CAD55CB07D6AF2D7F4E305297CD2` |
| Размер `backups/globals.sql` | 671 байт |
| Логическое восстановление в `db_restore` | Успешно |
| Размер физической копии `basebackup` | 67 828 702 байта (1 622 файла) |
| SHA-256 файла `basebackup/backup_manifest` | `CA5E728FBD98E4B78C3F2D4D53D8762F5476A97D7A089E840124A1F405205465` |
| Проверка `pg_verifybackup` | Успешно |
| Запуск PostgreSQL из `basebackup-test` | Успешно |
| Проверка количества записей и целостности после физического восстановления | Успешно |

Размер и контрольные суммы относятся к конкретным созданным копиям и могут измениться при повторном запуске эксперимента. SHA-256 физической копии рассчитан для файла `backup_manifest`, а не для всего каталога.

Проверить размер и контрольные суммы в PowerShell:

```powershell
Get-Item .\backups\db.dump | Select-Object Name, Length
Get-FileHash .\backups\db.dump -Algorithm SHA256

$files = Get-ChildItem .\backups\basebackup -Recurse -File
$files | Measure-Object -Property Length -Sum
Get-FileHash .\backups\basebackup\backup_manifest -Algorithm SHA256
```

## Примечания

- Файлы `.env` и каталог `backups/` исключены из Git.
- Не добавляйте в репозиторий дампы, файлы с глобальными объектами и реальные пароли.
- `db.dump` восстанавливается через `pg_restore`, а `globals.sql` содержит SQL-команды для выполнения через `psql`.
- Эксперименты с WAL-архивированием и PITR находятся в отдельном каталоге репозитория `WAL, PITR etc`; они не повторялись в текущем стенде.
