# sharding-repl-cache

Стенд `pymongo-api` с шардированной и реплицированной MongoDB (2 шарда `shard1` и `shard2` по 3 реплики в каждом, `configSrv`, `mongos_router`) и кешированием в `redis`.

## Запуск и инициализация

1. Перейдите в директорию проекта и поднимите контейнеры:

```bash
cd sharding-repl-cache
docker compose up -d
```

2. Инициализируйте кластер MongoDB (`configSrv`, реплики `shard1`/`shard2`, шардирование `somedb.helloDoc` по `{ "name": "hashed" }`) и наполните БД 1000 документами:

```bash
./scripts/mongo-init.sh
```

## Проверка

1. Проверьте статус контейнеров (все 10 сервисов должны быть `Up`):

```bash
docker compose ps
```

2. Откройте приложение в браузере или выполните запрос:

```bash
curl http://localhost:8080/
curl http://localhost:8080/helloDoc/count
```

В ответе `GET /` должны отображаться `"mongo_topology_type": "Sharded"`, `"mongo_is_mongos": true`, оба шарда со всеми тремя репликами в поле `"shards"`, `"documents_count": 1000` и `"cache_enabled": true`.

3. Проверьте распределение документов по шардам и состав реплик:

```bash
docker compose exec -T shard1-1 mongosh "mongodb://shard1-1:27018,shard1-2:27018,shard1-3:27018/somedb?replicaSet=shard1" --quiet --eval "db.helloDoc.countDocuments()"
docker compose exec -T shard2-1 mongosh "mongodb://shard2-1:27018,shard2-2:27018,shard2-3:27018/somedb?replicaSet=shard2" --quiet --eval "db.helloDoc.countDocuments()"

docker compose exec -T shard1-1 mongosh --port 27018 --quiet --eval "rs.status().members.map(m => ({ name: m.name, state: m.stateStr }))"
docker compose exec -T shard2-1 mongosh --port 27018 --quiet --eval "rs.status().members.map(m => ({ name: m.name, state: m.stateStr }))"
```

4. Проверьте работу кеширования на эндпоинте `/helloDoc/users` (первый запрос ~1 с, второй и последующие `< 100 мс`):

```bash
curl -o /dev/null -s -w "Call 1: %{time_total}s\n" http://localhost:8080/helloDoc/users
curl -o /dev/null -s -w "Call 2: %{time_total}s\n" http://localhost:8080/helloDoc/users
curl -o /dev/null -s -w "Call 3: %{time_total}s\n" http://localhost:8080/helloDoc/users
```

5. Документация API (Swagger): `http://localhost:8080/docs`.

## Остановка и очистка

```bash
docker compose down -v
```
