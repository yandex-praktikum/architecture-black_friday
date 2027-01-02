#!/bin/bash
set -euo pipefail

wait_for_primary() {
  local service="$1"
  local port="$2"
  echo "Waiting for PRIMARY on ${service}:${port}..."
  for _ in $(seq 1 30); do
    if docker compose exec -T "${service}" mongosh --port "${port}" --quiet \
      --eval "quit(db.hello().isWritablePrimary ? 0 : 1)" >/dev/null 2>&1; then
      echo "${service} is PRIMARY"
      return 0
    fi
    sleep 1
  done
  echo "ERROR: ${service} did not become PRIMARY in time" >&2
  return 1
}

wait_for_mongos() {
  echo "Waiting for mongos_router:27017..."
  if ! docker compose exec -T mongos_router mongosh --port 27017 --quiet \
    --eval "db.adminCommand('ping')" >/dev/null 2>&1; then
    docker compose restart mongos_router >/dev/null 2>&1 || true
  fi
  for _ in $(seq 1 30); do
    if docker compose exec -T mongos_router mongosh --port 27017 --quiet \
      --eval "db.adminCommand('ping')" >/dev/null 2>&1; then
      echo "mongos_router is ready"
      return 0
    fi
    sleep 1
  done
  echo "ERROR: mongos_router did not become ready in time" >&2
  return 1
}

init_rs() {
  local service="$1"
  local port="$2"
  local cfg="$3"
  docker compose exec -T "${service}" mongosh --port "${port}" --quiet --eval "
    try {
      rs.status();
      print('${service} already initialized');
    } catch (e) {
      if (e.codeName !== 'NotYetInitialized' && e.code !== 94) { throw e; }
      var r = rs.initiate(${cfg});
      if (!r.ok) { throw new Error('rs.initiate failed: ' + JSON.stringify(r)); }
      print('${service} initialized');
    }
  "
}

echo "1. Initializing configSrv..."
init_rs configSrv 27019 '{ _id: "config_server", configsvr: true, members: [{ _id: 0, host: "configSrv:27019" }] }'
wait_for_primary configSrv 27019

echo "2. Initializing shard1..."
init_rs shard1 27018 '{ _id: "shard1", members: [{ _id: 0, host: "shard1:27018" }] }'
wait_for_primary shard1 27018

echo "3. Initializing shard2..."
init_rs shard2 27018 '{ _id: "shard2", members: [{ _id: 0, host: "shard2:27018" }] }'
wait_for_primary shard2 27018

wait_for_mongos

echo "4. Adding shards and enabling sharding on somedb.helloDoc..."
docker compose exec -T mongos_router mongosh --port 27017 --quiet --eval '
  var existing = db.adminCommand({ listShards: 1 }).shards.map(function(s) { return s._id; });
  if (existing.indexOf("shard1") === -1) {
    var r1 = sh.addShard("shard1/shard1:27018");
    if (!r1.ok) { throw new Error("addShard shard1 failed: " + JSON.stringify(r1)); }
  }
  if (existing.indexOf("shard2") === -1) {
    var r2 = sh.addShard("shard2/shard2:27018");
    if (!r2.ok) { throw new Error("addShard shard2 failed: " + JSON.stringify(r2)); }
  }
  try {
    sh.enableSharding("somedb");
  } catch (e) {
    if (e.codeName !== "AlreadyInitialized") { throw e; }
  }
  if (!db.getSiblingDB("config").collections.findOne({ _id: "somedb.helloDoc" })) {
    var sRes = sh.shardCollection("somedb.helloDoc", { name: "hashed" });
    if (!sRes.ok) { throw new Error("shardCollection failed: " + JSON.stringify(sRes)); }
  }
  var coll = db.getSiblingDB("somedb").helloDoc;
  var count = coll.countDocuments();
  if (count === 0) {
    var docs = [];
    for (var i = 0; i < 1000; i++) {
      docs.push({ age: i, name: "ly" + i });
    }
    var res = coll.insertMany(docs);
    print("Inserted: " + Object.keys(res.insertedIds).length);
  } else {
    print("Skipping seed: somedb.helloDoc already has " + count + " documents");
  }
  print("Total documents in somedb.helloDoc: " + coll.countDocuments());
'

echo "5. Document counts per shard:"
echo -n "shard1: "
docker compose exec -T shard1 mongosh --port 27018 --quiet --eval "db.getSiblingDB('somedb').helloDoc.countDocuments()"
echo -n "shard2: "
docker compose exec -T shard2 mongosh --port 27018 --quiet --eval "db.getSiblingDB('somedb').helloDoc.countDocuments()"
