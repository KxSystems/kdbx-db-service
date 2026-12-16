ARG KDBX_BASE_IMAGE=portal.dl.kx.com/kxi-kdbx-base:1.19.3
FROM ${KDBX_BASE_IMAGE}

# This image supplies the runtime only. Helm mounts the user's q files separately.
COPY rt/ /opt/kx/app/rt/
USER root
RUN chmod -R a+rX /opt/kx/app/rt
USER 65534:65534
ENV QHOME=/opt/kx RT_QPK_DIR=/opt/kx/app/rt
ENTRYPOINT ["/opt/kx/l64/q"]
