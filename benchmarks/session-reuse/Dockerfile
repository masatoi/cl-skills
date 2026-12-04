FROM fukamachi/sbcl:2.5.10-debian
RUN apt-get update && apt-get install -y --no-install-recommends python3 ca-certificates && rm -rf /var/lib/apt/lists/*
RUN sbcl_bin="$(readlink -f /usr/local/bin/sbcl)" \
    && rm /usr/local/bin/sbcl \
    && cp "$sbcl_bin" /usr/local/bin/sbcl \
    && cp -a "$(dirname "$sbcl_bin")/../lib/sbcl" /usr/local/lib/sbcl
ENV SBCL_HOME=/usr/local/lib/sbcl
ARG BENCH_UID=1000
ARG BENCH_GID=1000
RUN groupadd -g "$BENCH_GID" bench && useradd -m -u "$BENCH_UID" -g "$BENCH_GID" bench
USER bench
WORKDIR /work
ENTRYPOINT []
