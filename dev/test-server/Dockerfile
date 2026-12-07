# A disposable Ubuntu server with sshd, systemd and the Docker CLI, for trying Rackside locally.
# See dev/test-server/run.sh. systemd mounts a fresh /run, so the host's Docker socket is
# mounted at /mnt and linked into place at boot.
FROM ubuntu:24.04
ENV DEBIAN_FRONTEND=noninteractive
RUN apt-get update \
    && apt-get install -y --no-install-recommends systemd systemd-sysv openssh-server sudo docker.io cron procps iproute2 \
    && rm -rf /var/lib/apt/lists/* \
    && systemctl enable ssh cron \
    && systemctl mask docker.service docker.socket containerd.service \
    && useradd -m -s /bin/bash -G sudo dev \
    && echo 'dev:rackside-dev' | chpasswd \
    && echo 'root:rackside-root' | chpasswd \
    && sed -i 's/^#\?PermitRootLogin.*/PermitRootLogin yes/; s/^#\?PasswordAuthentication.*/PasswordAuthentication yes/' /etc/ssh/sshd_config \
    && rm -f /etc/ssh/sshd_config.d/*.conf \
    && echo 'L /run/docker.sock - - - - /mnt/docker.sock' > /etc/tmpfiles.d/docker-sock.conf
STOPSIGNAL SIGRTMIN+3
CMD ["/sbin/init"]
