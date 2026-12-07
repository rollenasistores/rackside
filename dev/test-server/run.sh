#!/bin/sh
# Starts the test server on localhost:2222.
#   root / rackside-root   (full access)
#   dev  / rackside-dev    (sudo asks for the password)
# Pass a public key file to also allow key login for both users: ./run.sh ~/.ssh/id_ed25519.pub
set -eu
cd "$(dirname "$0")"
docker build -q -t rackside-test-server . >/dev/null
docker rm -f rackside-test-server >/dev/null 2>&1 || true
docker run -d --name rackside-test-server --privileged --cgroupns=host \
    -v /sys/fs/cgroup:/sys/fs/cgroup:rw \
    -v /var/run/docker.sock:/mnt/docker.sock \
    -p 127.0.0.1:2222:22 rackside-test-server >/dev/null
if [ "${1:-}" != "" ]; then
    for home in /root /home/dev; do
        docker exec rackside-test-server mkdir -p "$home/.ssh"
        docker cp "$1" "rackside-test-server:$home/.ssh/authorized_keys" >/dev/null
    done
    docker exec rackside-test-server sh -c 'chown -R root:root /root/.ssh; chown -R dev:dev /home/dev/.ssh; chmod 700 /root/.ssh /home/dev/.ssh; chmod 600 /root/.ssh/authorized_keys /home/dev/.ssh/authorized_keys'
fi
echo "Test server is running: ssh -p 2222 root@127.0.0.1"
