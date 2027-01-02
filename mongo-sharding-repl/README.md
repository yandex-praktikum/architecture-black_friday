# mongo-sharding-repl

Стенд `pymongo-api` с шардированной и реплицированной MongoDB (2 шарда `shard1` и `shard2` по 3 реплики в каждом, сервер конфигурации `configSrv` и маршрутизатор `mongos_router`).

## Запуск и инициализация

1. Перейдите в директорию проекта и поднимите контейнеры:

```bash
cd mongo-sharding-repl
docker compose up -d
```

2. Инициализируйте `configSrv`, группы репликации `shard1` (`shard1-1`, `shard1-2`, `shard1-3`) и `shard2` (`shard2-1`, `shard2-2`, `shard2-3`), подключите шарды к `mongos_router`, включите шардирование коллекции `somedb.helloDoc` по ключу `{ "name": "hashed" }` и наполните БД 1000 документами:

```bash
./scripts/mongo-init.sh
```

## Проверка

1. Проверьте статус контейнеров (все 9 сервисов должны быть `Up`):

```bash
docker compose ps
```

2. Откройте приложение в браузере или выполните запрос:

```bash
curl http://localhost:8080/
curl http://localhost:8080/helloDoc/count
```

В ответе `GET /` должны отображаться `"mongo_topology_type": "Sharded"`, `"mongo_is_mongos": true`, оба шарда со всеми тремя репликами в поле `"shards"` и `"documents_count": 1000`.

3. Проверьте распределение документов по шардам:

```bash
docker compose exec -T shard1-1 mongosh "mongodb://shard1-1:27018,shard1-2:27018,shard1-3:27018/somedb?replicaSet=shard1" --quiet --eval "db.helloDoc.countDocuments()"
docker compose exec -T shard2-1 mongosh "mongodb://shard2-1:27018,shard2-2:27018,shard2-3:27018/somedb?replicaSet=shard2" --quiet --eval "db.helloDoc.countDocuments()"
```

4. Проверьте состав и роли реплик в каждом шарде:

```bash
docker compose exec -T shard1-1 mongosh --port 27018 --quiet --eval "rs.status().members.map(m => ({ name: m.name, state: m.stateStr }))"
docker compose exec -T shard2-1 mongosh --port 27018 --quiet --eval "rs.status().members.map(m => ({ name: m.name, state: m.stateStr }))"
```

5. Документация API (Swagger): `http://localhost:8080/docs`.

## Остановка и очистка

```bash
docker compose down -v
```
