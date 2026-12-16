FROM alpine:3.23
RUN apk add --no-cache openssh-client-default
COPY known_hosts /etc/ssh/ssh_known_hosts
USER 65534:65534
ENTRYPOINT ["ssh","-T","-o","StrictHostKeyChecking=yes","-o","BatchMode=yes","-o","ExitOnForwardFailure=yes","-o","ServerAliveInterval=20","-o","ServerAliveCountMax=3","-o","ConnectTimeout=12","-R","80:127.0.0.1:9080","nokey@localhost.run"]
