# Архитектура онлайн-магазина «Мобильный мир» (`pymongo-api`)

Реализация масштабируемого и отказоустойчивого стенда `pymongo-api` (`kazhem/pymongo_api:1.0.0`) на базе шардированной и реплицированной MongoDB с кешированием в Redis, а также схема целевой архитектуры с API Gateway, HashiCorp Consul и CDN.

## Структура репозитория

- [schema.drawio](schema.drawio) — архитектурные схемы: первая вкладка (`Итоговая схема (CDN)`) содержит финальную архитектуру целиком, остальные вкладки показывают пошаговую эволюцию (`1. Шардирование`, `2. Репликация`, `3. Кеширование`, `4. Service Discovery и API Gateway`).
- [mongo-sharding/](mongo-sharding/README.md) — шардированная MongoDB (2 шарда `shard1`, `shard2`, `configSrv`, `mongos_router`).
- [mongo-sharding-repl/](mongo-sharding-repl/README.md) — шардированная MongoDB с репликацией (по 3 реплики на каждый шард).
- [sharding-repl-cache/](sharding-repl-cache/README.md) — **финальный стенд**: шардирование, репликация и кеширование ответов API в Redis.

## Запуск финального стенда (`sharding-repl-cache`)

Минимальные требования: 2 CPU и 4 ГБ ОЗУ, Docker Engine + Docker Compose v2.

1. Перейдите в директорию финального стенда и запустите контейнеры:

```bash
cd sharding-repl-cache
docker compose up -d
```

2. Инициализируйте кластер MongoDB (`configSrv`, группы репликации `shard1` и `shard2` по 3 реплики, шардирование коллекции `somedb.helloDoc` по ключу `{ "name": "hashed" }`) и наполните базу 1000 документами:

```bash
./scripts/mongo-init.sh
```

## Проверка

1. Проверьте статус сервисов (все 10 контейнеров должны быть в статусе `Up`):

```bash
docker compose ps
```

2. Откройте приложение в браузере или выполните запрос:

- Локально: `http://localhost:8080/` (Swagger UI: `http://localhost:8080/docs`)
- На удалённой ВМ: узнайте внешний IP командой `curl --silent http://ifconfig.me` и откройте `http://<ip>:8080/`

```bash
curl http://localhost:8080/
curl http://localhost:8080/helloDoc/count
```

В ответе `GET /` отображаются:
- `"mongo_topology_type": "Sharded"` и `"mongo_is_mongos": true`;
- `"documents_count": 1000` в коллекции `helloDoc`;
- оба шарда со всеми тремя репликами в поле `"shards"` (`shard1/shard1-1:27018,shard1-2:27018,shard1-3:27018` и `shard2/shard2-1:27018,shard2-2:27018,shard2-3:27018`);
- `"cache_enabled": true` и `"status": "OK"`.

3. Проверьте распределение документов по шардам и состав реплик:

```bash
docker compose exec -T shard1-1 mongosh "mongodb://shard1-1:27018,shard1-2:27018,shard1-3:27018/somedb?replicaSet=shard1" --quiet --eval "db.helloDoc.countDocuments()"
docker compose exec -T shard2-1 mongosh "mongodb://shard2-1:27018,shard2-2:27018,shard2-3:27018/somedb?replicaSet=shard2" --quiet --eval "db.helloDoc.countDocuments()"

docker compose exec -T shard1-1 mongosh --port 27018 --quiet --eval "rs.status().members.map(m => ({ name: m.name, state: m.stateStr }))"
docker compose exec -T shard2-1 mongosh --port 27018 --quiet --eval "rs.status().members.map(m => ({ name: m.name, state: m.stateStr }))"
```

4. Проверьте работу кеширования на эндпоинте `/helloDoc/users` (первый вызов ~1 с, второй и последующие `< 100 мс`):

```bash
curl -o /dev/null -s -w "Call 1: %{time_total}s\n" http://localhost:8080/helloDoc/users
curl -o /dev/null -s -w "Call 2: %{time_total}s\n" http://localhost:8080/helloDoc/users
curl -o /dev/null -s -w "Call 3: %{time_total}s\n" http://localhost:8080/helloDoc/users
```

## Остановка и очистка

```bash
docker compose down -v
```
