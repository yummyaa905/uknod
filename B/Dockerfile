# B — shape-correct deployment. Same binary; XHTTP default (no Upgrade / no
# long-lived connection, so it survives strict PaaS probes and looks like a
# normal HTTPS request/response stream).
ARG BUSYBOX=busybox:1.36-musl
FROM ${BUSYBOX}

COPY bin/edge.core /srv/edge
COPY entry.sh /usr/local/bin/entry.sh
RUN chmod +x /usr/local/bin/entry.sh /srv/edge

ENV PORT=8080 TRANSPORT=xhttp
EXPOSE 8080

ENTRYPOINT ["/usr/local/bin/entry.sh"]
