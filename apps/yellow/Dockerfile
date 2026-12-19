# nginx-unprivileged runs as a non-root user (uid 101) and listens on 8080.
FROM ghcr.io/nginx/nginx-unprivileged:1.31.11-alpine3.24@sha256:49e1d0154e09907c0042c8ac6c48b760c3f1a36d0859bbe29be7738134d794b8

# Patch Alpine packages before the upstream image is rebuilt. Keep the runtime non-root.
USER root
RUN apk add --no-cache --upgrade \
    'busybox>=1.37.0-r35' 'busybox-binsh>=1.37.0-r35' 'ssl_client>=1.37.0-r35'
USER 101

LABEL org.opencontainers.image.title="yellow" \
      org.opencontainers.image.description="Color demo app (yellow)"

COPY --chown=nginx:nginx index.html /usr/share/nginx/html/yellow/index.html

EXPOSE 8080

HEALTHCHECK --interval=30s --timeout=3s --start-period=5s --retries=3 \
  CMD wget -qO- http://127.0.0.1:8080/yellow/index.html >/dev/null 2>&1 || exit 1
