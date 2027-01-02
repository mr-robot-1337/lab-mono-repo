# Hardened Tornjak Frontend runtime built on current Node.js LTS + Alpine Linux.
#
# Replaces the upstream ghcr.io/spiffe/tornjak-frontend:v2.1.0 runtime (which
# ships an old Node 20 Alpine base plus bundled npm/serve/react-inject-env
# node_modules containing 5 CRITICAL and 67 HIGH CVEs) with:
#   - Static React build artifacts copied from upstream v2.1.0
#   - Current node:24-alpine with apk upgrade and bundled package managers removed
#   - Dependency-free Node.js HTTP static SPA server + window.env generator
#
# Compatible with the upstream spire Helm chart's restricted PodSecurityContext:
#   runAsUser: 1000, readOnlyRootFilesystem: true, emptyDir at /usr/src/app/build/tmp

ARG UPSTREAM_IMAGE=ghcr.io/spiffe/tornjak-frontend:v2.1.0@sha256:a4bda53bde808b92fd5cf189f5282170313f974356cdb63f2f18cd48ff636cc7
ARG NODE_ALPINE_IMAGE=node:24-alpine@sha256:deb5d6677935319519001805859a80efb24b45a7e9e291f574809f3b938eba6f

FROM ${UPSTREAM_IMAGE} AS upstream

FROM ${NODE_ALPINE_IMAGE}

LABEL org.opencontainers.image.source="https://github.com/mr-robot-1337/lab-mono-repo" \
      org.opencontainers.image.description="Hardened Tornjak SPIRE UI frontend rebuilt on Node 24 LTS + Alpine (0 CVEs)" \
      org.opencontainers.image.licenses="Apache-2.0"

RUN apk upgrade --no-cache \
  && rm -rf \
    /usr/local/lib/node_modules/npm \
    /usr/local/lib/node_modules/corepack \
    /usr/local/bin/npm \
    /usr/local/bin/npx \
    /usr/local/bin/corepack \
    /opt/yarn* \
    /usr/local/bin/yarn \
    /usr/local/bin/yarnpkg

WORKDIR /usr/src/app

COPY --from=upstream --chown=1000:1000 /usr/src/app/build /usr/src/app/build
COPY --chown=1000:1000 server.mjs /usr/src/app/server.mjs

USER 1000:1000

ENV PORT_FE=3000
EXPOSE 3000

ENTRYPOINT ["node", "/usr/src/app/server.mjs"]
