FROM docker.io/library/ubuntu:24.04
COPY assets/ping-permissions.conf /etc/dpkg/dpkg.cfg.d/90-lab-ping
RUN apt-get update && DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends openssh-server curl ca-certificates zsh iputils-ping libcap2-bin net-tools build-essential cmake ninja-build pkg-config htop lsof strace ripgrep jq tree nvtop && rm -rf /var/lib/apt/lists/* /etc/ssh/ssh_host_*
COPY scripts/install-tailscale.sh /usr/local/sbin/install-tailscale.sh
RUN sh /usr/local/sbin/install-tailscale.sh
COPY scripts/install-cuda.sh /usr/local/sbin/install-cuda.sh
ARG CUDA_PACKAGE_VERSION=online
RUN sh /usr/local/sbin/install-cuda.sh "$CUDA_PACKAGE_VERSION"
ENV PATH="/usr/local/cuda/bin:${PATH}"
COPY scripts/init-user.sh /usr/local/sbin/init-user
ENTRYPOINT ["/bin/bash", "/usr/local/sbin/init-user"]
