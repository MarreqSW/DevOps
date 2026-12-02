FROM rust:1-trixie AS builder
COPY tools/marreq-migrations/Cargo.toml ./tools/marreq-migrations/
COPY tools/marreq-release/Cargo.toml ./tools/marreq-release/
RUN mkdir -p tools/marreq-release/src && \
    for target in lib.rs main.rs; do \
        echo 'compile_error!("workspace placeholder must not be compiled");' > "tools/marreq-release/src/$target"; \
    done

RUN cargo fetch --locked
