# Stand-in for sarojsanyasi/dso202-backend:1.1 (not published). Built for DSO202 Assignment 4, Task 7.
FROM sarojsanyasi/dso202-backend:1.0
LABEL org.opencontainers.image.version="1.1" \
      org.opencontainers.image.description="Self-built stand-in for the unpublished dso202-backend:1.1 (requires APP_ENV)"
COPY --chown=app:app preflight.js /app/src/preflight.js
CMD ["node", "src/preflight.js"]
