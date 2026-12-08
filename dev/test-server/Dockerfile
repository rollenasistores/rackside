# A disposable Ubuntu server with sshd, systemd, the Docker CLI, ufw and two sample
# certificates, for trying Rackside locally.
# See dev/test-server/run.sh. systemd mounts a fresh /run, so the host's Docker socket is
# mounted at /mnt and linked into place at boot.
FROM ubuntu:24.04
ENV DEBIAN_FRONTEND=noninteractive
RUN apt-get update \
    && apt-get install -y --no-install-recommends systemd systemd-sysv openssh-server sudo docker.io cron procps iproute2 ufw openssl \
    && rm -rf /var/lib/apt/lists/* \
    && systemctl enable ssh cron \
    && systemctl mask docker.service docker.socket containerd.service \
    && useradd -m -s /bin/bash -G sudo dev \
    && echo 'dev:rackside-dev' | chpasswd \
    && echo 'root:rackside-root' | chpasswd \
    && sed -i 's/^#\?PermitRootLogin.*/PermitRootLogin yes/; s/^#\?PasswordAuthentication.*/PasswordAuthentication yes/' /etc/ssh/sshd_config \
    && rm -f /etc/ssh/sshd_config.d/*.conf \
    && echo 'L /run/docker.sock - - - - /mnt/docker.sock' > /etc/tmpfiles.d/docker-sock.conf
# Sample certificates where Let's Encrypt and nginx keep theirs, and firewall rules that let SSH in.
RUN mkdir -p /etc/letsencrypt/live/shop.example.test /etc/ssl/private /etc/nginx/conf.d \
    && cd /etc/letsencrypt/live/shop.example.test \
    && openssl req -x509 -newkey rsa:2048 -nodes -keyout privkey.pem -out cert.pem -days 20 \
        -subj "/CN=shop.example.test/O=Example Shop" \
        -addext "subjectAltName=DNS:shop.example.test,DNS:www.shop.example.test" 2>/dev/null \
    && cp cert.pem fullchain.pem \
    && openssl req -x509 -newkey rsa:2048 -nodes -keyout /etc/ssl/private/api.key -out /etc/ssl/api.pem -days 400 \
        -subj "/CN=api.example.test" 2>/dev/null \
    && printf 'server {\n    listen 443 ssl;\n    ssl_certificate /etc/ssl/api.pem;\n    ssl_certificate_key /etc/ssl/private/api.key;\n}\n' > /etc/nginx/conf.d/api.conf \
    && sed -i 's/^ENABLED=.*/ENABLED=no/' /etc/ufw/ufw.conf \
    && ufw allow 22/tcp >/dev/null && ufw deny 3306 >/dev/null
STOPSIGNAL SIGRTMIN+3
CMD ["/sbin/init"]
