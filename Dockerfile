# syntax=docker/dockerfile:1.7

FROM rockylinux:9

LABEL org.opencontainers.image.title="codex-hpc-minimal"
LABEL org.opencontainers.image.description="Codex CLI and basic shell utilities; bind R and Python at runtime"

SHELL ["/bin/bash", "-o", "pipefail", "-c"]

# Match the cluster's RHEL 9 software. EPEL supplies ripgrep. R and Python
# installations are supplied through binds; include shared libraries required
# by the cluster's R installation and its standard packages.
RUN dnf install -y --setopt=install_weak_deps=False epel-release

RUN dnf install -y --setopt=install_weak_deps=False \
        bash \
        ca-certificates \
        coreutils-single \
        curl-minimal \
        diffutils \
        findutils \
        gawk \
        git \
        grep \
        gzip \
        jq \
        less \
        lapack \
        libgcc \
        libicu \
        libstdc++ \
        libtiff \
        libtirpc \
        openblas-serial \
        openssh-clients \
        procps-ng \
        ripgrep \
        sed \
        tar \
        unzip \
        util-linux \
        vim-minimal \
        wget \
        which \
        xz \
    && dnf clean all \
    && rm -rf /var/cache/dnf

# Preserve the entire standalone package, including Codex's bundled helpers.
# /opt is readable by arbitrary Apptainer users. Scope CODEX_HOME to the install
# so runtime auth/config use the user's ~/.codex; never bake credentials in.
RUN curl -fsSL https://chatgpt.com/codex/install.sh -o /tmp/install-codex.sh \
    && CODEX_NON_INTERACTIVE=1 \
       CODEX_HOME=/opt/codex \
       CODEX_INSTALL_DIR=/usr/local/bin \
       sh /tmp/install-codex.sh \
    && rm -f /tmp/install-codex.sh \
    && rm -rf /opt/codex/packages/standalone/install.lock* \
    && chmod -R a+rX /opt/codex \
    && codex --version

RUN ln -s /usr/bin/vi /usr/local/bin/vim \
    && mkdir -p /workspace && chmod 0777 /workspace

WORKDIR /workspace

CMD ["bash"]
