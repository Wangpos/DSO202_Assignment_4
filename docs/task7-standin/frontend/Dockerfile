# Stand-in for sarojsanyasi/dso202-frontend:1.1 (not published). Built for DSO202 Assignment 4, Task 7.
FROM sarojsanyasi/dso202-frontend:1.0
LABEL org.opencontainers.image.version="1.1" \
      org.opencontainers.image.description="Self-built stand-in for the unpublished dso202-frontend:1.1"
USER root
RUN sed -i 's|task tracker &mdash; unit i deployment demo|task tracker \&mdash; release 1.1|' /usr/share/nginx/html/index.html \
 && grep -q "release 1.1" /usr/share/nginx/html/index.html
USER nginx
