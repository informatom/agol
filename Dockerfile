# syntax=docker/dockerfile:1
#
# Builds the agol release (DOCKER.md, backlog #016). The build needs no
# secrets; they come from .env at container start (config/runtime.exs).

# the versions of .tool-versions; check https://hub.docker.com/r/hexpm/elixir/tags
ARG ELIXIR_VERSION=1.20.4
ARG OTP_VERSION=29.1.1
ARG UBUNTU_TAG=noble-20260917
ARG BUILDER_IMAGE="hexpm/elixir:${ELIXIR_VERSION}-erlang-${OTP_VERSION}-ubuntu-${UBUNTU_TAG}"
ARG RUNNER_IMAGE="ubuntu:24.04"

# ---- Build stage ----
# libsctp1 (both stages): the Erlang VM loads it at start and otherwise logs
# "Failed open sctp dynamic library" (harmless, SCTP is not used).
FROM ${BUILDER_IMAGE} AS builder

RUN apt-get update -y && apt-get install -y --no-install-recommends \
      build-essential git curl ca-certificates libsctp1 \
    && apt-get clean && rm -rf /var/lib/apt/lists/*

# Rust for the NIF that computes generations (native/agol_life, Rustler)
ENV RUSTUP_HOME=/usr/local/rustup CARGO_HOME=/usr/local/cargo PATH=/usr/local/cargo/bin:$PATH
RUN curl -fsSL https://sh.rustup.rs | sh -s -- -y --profile minimal --default-toolchain stable

WORKDIR /app
ENV MIX_ENV=prod

RUN mix local.hex --force && mix local.rebar --force

# deps first, so this layer is cached unless mix.exs/mix.lock change
COPY mix.exs mix.lock ./
COPY config config
RUN mix deps.get --only $MIX_ENV
RUN mix deps.compile

# Tailwind and esbuild come as Mix tools (no Node/npm)
RUN mix assets.setup

COPY Cargo.toml Cargo.lock ./
COPY native native
COPY priv priv
COPY lib lib
COPY assets/css assets/css
COPY assets/js assets/js
COPY assets/vendor assets/vendor
COPY assets/tsconfig.json assets/

# compile first: builds the NIF and extracts colocated LiveView hooks for esbuild
RUN mix compile
RUN mix assets.deploy
RUN mix release

# ---- Runtime stage ----
FROM ${RUNNER_IMAGE} AS runner

RUN apt-get update -y && apt-get install -y --no-install-recommends \
      libstdc++6 openssl libncurses6 locales ca-certificates libsctp1 \
    && apt-get clean && rm -rf /var/lib/apt/lists/* \
    && sed -i '/en_US.UTF-8/s/^# //g' /etc/locale.gen && locale-gen

ENV LANG=en_US.UTF-8
ENV LANGUAGE=en_US:en
ENV LC_ALL=en_US.UTF-8
ENV MIX_ENV=prod
ENV PHX_SERVER=true

RUN useradd --create-home --shell /bin/bash agol
WORKDIR /app

COPY --from=builder --chown=agol:agol /app/_build/prod/rel/agol ./
COPY --chown=agol:agol docker/entrypoint.sh /app/entrypoint.sh
RUN chmod +x /app/entrypoint.sh

USER agol
EXPOSE 4000
ENTRYPOINT ["/app/entrypoint.sh"]
CMD ["start"]
