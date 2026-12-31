FROM ghcr.io/actions/actions-runner:2.339.1

USER root
RUN apt-get update \
    && DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends dirmngr \
    && rm -rf /var/lib/apt/lists/*
ENV PATH="/home/runner/externals/node24/bin:${PATH}"
USER runner
