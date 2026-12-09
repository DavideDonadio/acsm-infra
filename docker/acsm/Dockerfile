FROM ubuntu:24.04 AS builder

ARG ACSM_VERSION=2.5.0

RUN apt-get update && apt-get install -y --no-install-recommends \
    ca-certificates \
    curl \
    unzip \
  && rm -rf /var/lib/apt/lists/*

WORKDIR /tmp/acsm

RUN curl -fsSL "https://dl.emperorservers.com/acsm/v${ACSM_VERSION}/acsm_v${ACSM_VERSION}_linux-arm64.zip" -o acsm.zip \
  && unzip acsm.zip \
  && chmod +x /tmp/acsm/server-manager \
  && rm -f acsm.zip

FROM ubuntu:24.04

RUN apt-get update && apt-get install -y --no-install-recommends \
    ca-certificates \
  && rm -rf /var/lib/apt/lists/*

COPY --from=builder /tmp/acsm/server-manager /usr/local/bin/server-manager

USER ubuntu
WORKDIR /data

EXPOSE 8772

ENTRYPOINT ["/usr/local/bin/server-manager"]
