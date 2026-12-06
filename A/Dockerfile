# A — static stealth. Minimal image + de-branded binary.
# Behind a platform that terminates TLS: plain HTTP in, 443 out.
ARG BUSYBOX=busybox:1.36-musl
FROM ${BUSYBOX}

COPY bin/edge.core /srv/edge
COPY entry.sh /usr/local/bin/entry.sh
RUN chmod +x /usr/local/bin/entry.sh /srv/edge

ENV PORT=8080 TRANSPORT=ws
EXPOSE 8080

ENTRYPOINT ["/usr/local/bin/entry.sh"]
