#!/usr/bin/env bash
set -Eeuo pipefail

key_file=/data/mongodb.key
init_script=/tmp/initReplicaSet.js

if [ ! -f "${key_file}" ]; then
  openssl rand -base64 128 > "${key_file}"
  chmod 400 "${key_file}"
  chown 999:999 "${key_file}" || true
fi

cat > "${init_script}" <<'JS'
try {
  const status = rs.status();
  if (status.ok !== 1) {
    throw new Error('Replica set is not ready');
  }
} catch (error) {
  rs.initiate({
    _id: 'rs0',
    members: [{ _id: 0, host: 'fastgpt-mongo:27017' }]
  });
}
JS

docker-entrypoint.sh mongod --keyFile "${key_file}" --replSet rs0 &
mongo_pid=$!

until mongo -u "${MONGO_INITDB_ROOT_USERNAME}" -p "${MONGO_INITDB_ROOT_PASSWORD}" --authenticationDatabase admin --eval "print('waited for connection')" >/dev/null 2>&1; do
  echo 'Waiting for MongoDB to start...'
  sleep 2
done

mongo -u "${MONGO_INITDB_ROOT_USERNAME}" -p "${MONGO_INITDB_ROOT_PASSWORD}" --authenticationDatabase admin "${init_script}"

wait "${mongo_pid}"
