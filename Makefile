BACKUP := backups/backup.xbs.gz-195395-cb4390.aes
RESTORE_DIR := restore_tmp/extracted
MYSQL := docker compose exec -T mysql mysql -uroot -ppassword
MYSQL_WORLD := docker compose exec -T mysql mysql -uroot -ppassword world

.PHONY: up recreate extract prepare schema import-city check restore mysql down clean

up:
	docker compose up -d mysql
	docker compose exec -T mysql sh -c 'until mysqladmin ping -uroot -ppassword --silent; do sleep 1; done'

recreate:
	docker compose up -d --force-recreate mysql
	docker compose exec -T mysql sh -c 'until mysqladmin ping -uroot -ppassword --silent; do sleep 1; done'

extract:
	docker compose run --rm xtrabackup bash -lc "rm -rf /work/$(RESTORE_DIR) && mkdir -p /work/$(RESTORE_DIR) && openssl aes-256-cbc -d -salt -pbkdf2 -k 'password' -in '/work/$(BACKUP)' | gzip -d | xbstream -x -C /work/$(RESTORE_DIR)"

prepare:
	docker compose run --rm xtrabackup xtrabackup --prepare --export --target-dir=/work/$(RESTORE_DIR)

schema:
	$(MYSQL) < world.dump.sql

import-city:
	$(MYSQL_WORLD) -e "SET FOREIGN_KEY_CHECKS=0; ALTER TABLE city DISCARD TABLESPACE;"
	docker compose exec -T -u root mysql sh -lc 'cp /backup/world/city.ibd /var/lib/mysql/world/city.ibd && cp /backup/world/city.cfg /var/lib/mysql/world/city.cfg && chown mysql:mysql /var/lib/mysql/world/city.ibd /var/lib/mysql/world/city.cfg'
	$(MYSQL_WORLD) -e "SET FOREIGN_KEY_CHECKS=0; ALTER TABLE city IMPORT TABLESPACE;"

check:
	$(MYSQL_WORLD) < sql/02_check.sql

restore: extract prepare recreate schema import-city check

mysql:
	docker compose exec mysql mysql -uroot -ppassword world

down:
	docker compose down

clean:
	docker compose run --rm xtrabackup bash -lc "rm -rf /work/restore_tmp"
	docker compose down -v
