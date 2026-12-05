# nginx-unprivileged runs as a non-root user (uid 101) and listens on 8080.
FROM nginxinc/nginx-unprivileged:1.31-alpine

LABEL org.opencontainers.image.title="green" \
      org.opencontainers.image.description="Color demo app (green)"

COPY --chown=nginx:nginx index.html /usr/share/nginx/html/green/index.html

EXPOSE 8080

HEALTHCHECK --interval=30s --timeout=3s --start-period=5s --retries=3 \
  CMD wget -qO- http://127.0.0.1:8080/green/index.html >/dev/null 2>&1 || exit 1
