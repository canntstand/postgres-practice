# PostgreSQL Backup Lab

Небольшой лабораторный стенд для изучения резервного копирования и восстановления PostgreSQL. Сейчас в проекте подготовлена тестовая база, проверено логическое резервное копирование через `pg_dump` и восстановление через `pg_restore`.

## Состав проекта

- `docker-compose.yaml` — запуск PostgreSQL 18 в Docker.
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

Заполнить `.env` собственными значениями `POSTGRES_USER` и `POSTGRES_PASSWORD`, затем запустить PostgreSQL:

```powershell
docker compose up -d
docker compose ps
```

PostgreSQL доступен с хоста на `127.0.0.1:55432`.

Скрипт `sql/init.sql` выполняется автоматически только при первой инициализации пустого Docker volume. Если нужно заново создать лабораторную базу с нуля, можно выполнить:

```powershell
docker compose down -v
docker compose up -d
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

## 4. Восстановление дампа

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

## 6. Результаты эксперимента

Зафиксированные результаты одного запуска:

| Показатель | Результат |
| --- | --- |
| Версия PostgreSQL | 18.7 |
| Формат дампа базы | Custom |
| Записей в каждой тестовой таблице | 10 000 |
| Объектов в архиве (`pg_restore --list`) | 28 |
| Размер `backups/db.dump` | 283 878 байт |
| SHA-256 `db.dump` | `7E2464E483F1A6889DAA46C274B1F190C2C1CAD55CB07D6AF2D7F4E305297CD2` |
| Размер `backups/globals.sql` | 671 байт |
| Восстановление в `db_restore` | Успешно |
| Проверки количества записей и целостности | Успешно |

Размер и контрольная сумма относятся к конкретному созданному дампу и могут измениться при повторном создании резервной копии.

Размер и SHA-256 файла можно проверить в PowerShell:

```powershell
Get-Item .\backups\db.dump | Select-Object Name, Length
Get-FileHash .\backups\db.dump -Algorithm SHA256
```

## Примечания

- Файлы `.env` и `backups/` исключены из Git через `.gitignore`.
- Не добавляйте в репозиторий дампы, файлы с глобальными объектами и реальные пароли.
- `db.dump` восстанавливается через `pg_restore`, а `globals.sql` содержит SQL-команды для выполнения через `psql`.
