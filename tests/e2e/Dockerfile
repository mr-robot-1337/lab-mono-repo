FROM mcr.microsoft.com/playwright/python:v1.66.1-noble@sha256:1d5f6a9023d01cfbde83df74ac04bd7993bdde2ca3533ae78d1d06db8a2bc9f2

RUN apt-get update \
  && apt-get install -y --no-install-recommends ca-certificates libnss3-tools \
  && rm -rf /var/lib/apt/lists/* \
  && pip install --no-cache-dir \
    playwright==1.49.0 \
    pytest==8.3.4 \
    pytest-html==4.1.1

WORKDIR /tests
