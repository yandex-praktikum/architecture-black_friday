# mongo-sharding

Стенд `pymongo-api` с шардированной MongoDB (2 шарда `shard1`, `shard2`, сервер конфигурации `configSrv` и маршрутизатор `mongos_router`).

## Запуск и инициализация

1. Перейдите в директорию проекта и поднимите контейнеры:

```bash
cd mongo-sharding
docker compose up -d
```

2. Инициализируйте `configSrv`, шарды `shard1`/`shard2`, настройте шардирование коллекции `somedb.helloDoc` по ключу `{ "name": "hashed" }` и наполните БД 1000 документами:

```bash
./scripts/mongo-init.sh
```

## Проверка

1. Проверьте статус контейнеров:

```bash
docker compose ps
```

2. Откройте приложение в браузере или выполните запрос:

```bash
curl http://localhost:8080/
curl http://localhost:8080/helloDoc/count
```

В ответе `GET /` должны отображаться `"mongo_topology_type": "Sharded"`, `"mongo_is_mongos": true`, оба шарда (`shard1`, `shard2`) и `"documents_count": 1000`.

3. Проверьте распределение документов по шардам:

```bash
docker compose exec -T shard1 mongosh --port 27018 --quiet <<EOF
use somedb
db.helloDoc.countDocuments()
EOF

docker compose exec -T shard2 mongosh --port 27018 --quiet <<EOF
use somedb
db.helloDoc.countDocuments()
EOF
```

4. Документация API (Swagger): `http://localhost:8080/docs`.

## Остановка и очистка

```bash
docker compose down -v
```
