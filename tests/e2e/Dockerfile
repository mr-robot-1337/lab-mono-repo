FROM mcr.microsoft.com/playwright/python:v1.49.0-noble@sha256:35a390e70ab8ba7fbc909dc01af2329e287e89ccc8fb2f04a1a7ae94cacc5c30

RUN apt-get update \
  && apt-get install -y --no-install-recommends ca-certificates libnss3-tools \
  && rm -rf /var/lib/apt/lists/* \
  && pip install --no-cache-dir \
    playwright==1.49.0 \
    pytest==8.3.4 \
    pytest-html==4.1.1

WORKDIR /tests
