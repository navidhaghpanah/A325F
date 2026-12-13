FROM gitpod/workspace-full

# Everything the A325F kernel needs to compile on a fresh Ubuntu workspace
USER root
RUN apt-get update -y && \
    apt-get install -y --no-install-recommends \
        build-essential bc bison flex libssl-dev libelf-dev \
        git wget curl python3 zip unzip tar cpio \
        device-tree-compiler lz4 ccache patch && \
    rm -rf /var/lib/apt/lists/*
USER gitpod
