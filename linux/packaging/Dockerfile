# Burnrate for Linux: build the core, test and package in Ubuntu (24.04 by default; the
# tests also run on 26.04 with --build-arg UBUNTU=26.04 --target test).
#   docker buildx build -f linux/packaging/Dockerfile --target deb --output dist/linux .
# The containers open no ports; they only run tests and build files.
ARG UBUNTU=24.04
FROM golang:1.27-bookworm AS core
WORKDIR /src/core
COPY core/go.mod core/go.sum ./
RUN go mod download
COPY core/ ./
ARG VERSION=0.6.3
RUN go test ./... \
 && for arch in amd64 arm64; do \
      CGO_ENABLED=0 GOOS=linux GOARCH=$arch go build -trimpath -ldflags "-s -w -X main.version=$VERSION" \
        -o /out/burnrate-core-linux-$arch ./cmd/burnrate-core; \
    done

FROM ubuntu:${UBUNTU} AS base
ENV DEBIAN_FRONTEND=noninteractive LANG=C.UTF-8
RUN apt-get update && apt-get install -y --no-install-recommends \
      python3 python3-gi python3-gi-cairo python3-pytest \
      gir1.2-gtk-4.0 gir1.2-adw-1 adwaita-icon-theme librsvg2-common \
      xvfb xauth dbus-x11 dpkg-dev \
    && rm -rf /var/lib/apt/lists/*
WORKDIR /src

FROM base AS test
ARG TARGETARCH
COPY linux/ linux/
COPY core/testdata/ core/testdata/
COPY licenses/core.txt licenses/
COPY --from=core /out/ /core-bin/
ENV BURNRATE_CORE=/core-bin/burnrate-core-linux-${TARGETARCH}
RUN cd linux && xvfb-run -a dbus-run-session -- python3 -m pytest -q tests

FROM test AS build
ARG VERSION=0.6.3
RUN for arch in amd64 arm64; do \
      linux/packaging/build-deb.sh "$VERSION" "$arch" "/core-bin/burnrate-core-linux-$arch" /out; \
    done \
 && cp /core-bin/burnrate-core-linux-* /out/

FROM scratch AS deb
COPY --from=build /out/ /

# The window, a tool page, Settings and the welcome as PNG (fonts only here, not in the tests).
FROM test AS shots
RUN apt-get update && apt-get install -y --no-install-recommends fonts-cantarell fonts-dejavu-core \
    && rm -rf /var/lib/apt/lists/*
RUN cd linux && TZ=Europe/Istanbul xvfb-run -a -s "-screen 0 1600x1200x24" dbus-run-session -- \
      python3 scripts/screenshots.py /shots

FROM scratch AS screenshots
COPY --from=shots /shots/ /
