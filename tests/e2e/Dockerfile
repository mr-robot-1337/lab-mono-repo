FROM mcr.microsoft.com/playwright/python:v1.49.0-noble

RUN apt-get update \
  && apt-get install -y --no-install-recommends ca-certificates libnss3-tools \
  && rm -rf /var/lib/apt/lists/* \
  && pip install --no-cache-dir \
    playwright==1.49.0 \
    pytest==8.3.4 \
    pytest-html==4.1.1

WORKDIR /tests
