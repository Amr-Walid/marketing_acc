FROM alpine:3.20

# pg_dump 16 لازم يطابق نسخة السيرفر (16). alpine 3.20 يوفّر postgresql16-client.
RUN apk add --no-cache \
      postgresql16-client \
      mysql-client \
      restic \
      curl \
      tzdata \
      gzip \
      dcron \
      bash \
      coreutils

COPY backup.sh  /usr/local/bin/backup.sh
COPY restore.sh /usr/local/bin/restore.sh
COPY entrypoint.sh /usr/local/bin/entrypoint.sh
RUN chmod +x /usr/local/bin/*.sh

ENTRYPOINT ["/usr/local/bin/entrypoint.sh"]
