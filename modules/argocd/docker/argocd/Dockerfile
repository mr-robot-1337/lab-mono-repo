# Hardened Argo CD wrapper image based on official quay.io/argoproj/argocd:v3.6.7.
#
# Preserves the upstream Argo CD Go binary and React UI untouched while:
#   1. Applying latest Ubuntu security patches (apt-get upgrade)
#   2. Removing unused /usr/bin/pebble left over from the Ubuntu base image
#   3. Rebuilding bundled helper CLIs (git-lfs, helm, kustomize) on Go 1.27.5
#      with patched Go module dependencies (klauspost/compress, x/net, x/crypto, x/text)
#
# Note: CVE-2026-37236 (grpc-gateway v1 inside /usr/local/bin/argocd) is mitigated
# at runtime by stripping X-HTTP-Method-Override in modules/argocd/charts/argocd-route.

ARG ARGOCD_VERSION=v3.6.7@sha256:a7a33ec4006a976e962585ba7333777e5c065ba92e7860b4d5f8a91f6e826910
ARG HELM_VERSION=v4.3.3
ARG KUSTOMIZE_VERSION=kustomize/v5.8.3
ARG GIT_LFS_VERSION=v3.8.1

FROM --platform=$BUILDPLATFORM golang:1.27-alpine@sha256:8a75a689dd0c842764e6df05ff6d8a06fd2c2824f3668352f747bef28e6b39fa AS cli-builder

ARG TARGETOS=linux
ARG TARGETARCH=amd64
ARG HELM_VERSION
ARG KUSTOMIZE_VERSION
ARG GIT_LFS_VERSION

RUN apk add --no-cache git ca-certificates

ENV CGO_ENABLED=0 \
    GOOS=${TARGETOS} \
    GOARCH=${TARGETARCH}

WORKDIR /src

# 1. git-lfs (fixes klauspost/compress, x/crypto, x/net, x/text, and Go stdlib CVEs)
RUN git clone --depth 1 --branch "${GIT_LFS_VERSION}" https://github.com/git-lfs/git-lfs.git /src/git-lfs \
  && cd /src/git-lfs \
  && go get \
       github.com/klauspost/compress@v1.20.2 \
       golang.org/x/net@v0.64.0 \
  && go mod tidy \
  && go build -trimpath -ldflags="-s -w" -o /out/git-lfs .

# 2. helm (fixes x/net and Go stdlib CVEs)
RUN git clone --depth 1 --branch "${HELM_VERSION}" https://github.com/helm/helm.git /src/helm \
  && cd /src/helm \
  && go get golang.org/x/net@v0.64.0 \
  && go mod tidy \
  && go build -trimpath -ldflags="-s -w -X helm.sh/helm/v4/internal/version.version=${HELM_VERSION}" -o /out/helm ./cmd/helm

# 3. kustomize (recompiled on Go 1.27.5 to clear Go stdlib CVEs)
RUN git clone --depth 1 --branch "${KUSTOMIZE_VERSION}" https://github.com/kubernetes-sigs/kustomize.git /src/kustomize \
  && cd /src/kustomize/kustomize \
  && go build -trimpath -ldflags="-s -w" -o /out/kustomize .

FROM quay.io/argoproj/argocd:${ARGOCD_VERSION}

LABEL org.opencontainers.image.source="https://github.com/mr-robot-1337/lab-mono-repo" \
      org.opencontainers.image.description="Hardened Argo CD v3.6.7 wrapper with Ubuntu security upgrades and Go 1.27.5-rebuilt helper CLIs" \
      org.opencontainers.image.licenses="Apache-2.0"

USER root

RUN apt-get update \
  && DEBIAN_FRONTEND=noninteractive apt-get upgrade -y --no-install-recommends \
  && apt-get clean \
  && rm -rf /var/lib/apt/lists/* /usr/bin/pebble

COPY --from=cli-builder --chmod=0755 /out/git-lfs /usr/local/bin/git-lfs
COPY --from=cli-builder --chmod=0755 /out/helm /usr/local/bin/helm
COPY --from=cli-builder --chmod=0755 /out/kustomize /usr/local/bin/kustomize

USER 999
