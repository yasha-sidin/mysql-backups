# mysql-backups

Домашнее задание по восстановлению отдельной таблицы из физического бэкапа MySQL. Нужно расшифровать `backup.xbs.gz.aes`, распаковать `xbstream`, подготовить бэкап через Percona XtraBackup и импортировать только tablespace таблицы `world.city`.

В репозитории оставлены команды для воспроизводимого запуска через Docker. Восстановленные файлы складываются в `restore_tmp/`; каталог добавлен в `.gitignore`, потому что это рабочий артефакт, а не исходник решения.

## Что внутри

В проекте есть:

- `compose.yaml` - Percona Server 8.0 и контейнер с Percona XtraBackup;
- `Makefile` - короткие команды для расшифровки, подготовки, импорта и проверки;
- `world.dump.sql` - структура базы `world` из материалов задания;
- `sql/02_check.sql` - итоговый запрос из задания, записанный как валидный MySQL-запрос через `COUNT(*)`;
- `backups/` - исходный зашифрованный бэкап.

## Быстрый запуск

Выполнить весь сценарий восстановления:

```bash
make restore
```

Команда делает полный цикл:

1. расшифровывает `backup.xbs.gz.aes` паролем `password`;
2. распаковывает `gzip` и `xbstream`;
3. выполняет `xtrabackup --prepare --export`;
4. пересоздает контейнер Percona Server;
5. создает пустую структуру базы `world`;
6. импортирует только `world.city`;
7. запускает проверочный SELECT.

Остановить контейнер:

```bash
make down
```

Удалить контейнеры, volume и временный каталог `restore_tmp/`:

```bash
make clean
```

## Структура

```text
.
|-- backups/
|   `-- backup.xbs.gz-195395-cb4390.aes
|-- compose.yaml
|-- Makefile
|-- world.dump.sql
|-- sql/
|   `-- 02_check.sql
|-- .gitignore
`-- README.md
```

## Ход восстановления

Бэкап был сделан командой, где поток `xbstream` сначала сжимается через `gzip`, а потом шифруется через `openssl aes-256-cbc`. Поэтому восстановление идет в обратном порядке:

```bash
openssl aes-256-cbc -d -salt -pbkdf2 -k 'password' \
  -in '/work/backups/backup.xbs.gz-195395-cb4390.aes' \
| gzip -d \
| xbstream -x -C /work/restore_tmp/extracted
```

После распаковки выполняется подготовка бэкапа и экспорт метаданных transportable tablespace:

```bash
xtrabackup --prepare --export --target-dir=/work/restore_tmp/extracted
```

После этого рядом с `city.ibd` появляется `city.cfg`. Для импорта таблицы в MySQL:

```sql
ALTER TABLE city DISCARD TABLESPACE;
```

Затем в datadir копируются `city.ibd` и `city.cfg`, выставляется владелец `mysql:mysql`, и выполняется:

```sql
ALTER TABLE city IMPORT TABLESPACE;
```

Таблицы `country` и `countrylanguage` в этом решении только создаются из схемы и остаются пустыми. Это сделано намеренно: по заданию восстанавливается конкретная таблица `world.city`, а не вся база `world`.

## Проверка

В тексте задания указан `count()`, но MySQL 8.0 такой синтаксис не принимает. В проверочном SQL используется эквивалентный валидный вариант `COUNT(*)`:

```sql
SELECT 'city' AS t_name, COUNT(*) AS cnt FROM city
UNION ALL
SELECT 'city (RUS)', COUNT(*) FROM city WHERE CountryCode = 'RUS'
UNION ALL
SELECT 'country', COUNT(*) FROM country
UNION ALL
SELECT 'countrylanguage', COUNT(*) FROM countrylanguage;
```

Результат после восстановления `world.city`:

| t_name | cnt |
| --- | ---: |
| city | 4080 |
| city (RUS) | 190 |
| country | 0 |
| countrylanguage | 0 |
