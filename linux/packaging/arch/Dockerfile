# Builds and installs the PKGBUILD on Arch Linux (x86_64) from this checkout, then smoke-tests it.
#   docker buildx build -f linux/packaging/arch/Dockerfile --target pkg --output dist/arch .
# Opens no ports. Arch Linux ARM (aarch64) builds the same PKGBUILD natively; see docs/arch.
FROM archlinux:latest AS build
RUN pacman -Syu --noconfirm --needed base-devel git go python python-gobject python-cairo gtk4 libadwaita \
 && useradd -m builder
ARG VERSION=0.3.0
COPY --chown=builder . /home/builder/src/Burnrate-${VERSION}
USER builder
WORKDIR /home/builder/pkg
RUN cp /home/builder/src/Burnrate-${VERSION}/linux/packaging/arch/PKGBUILD . \
 && sed -i "s/^pkgver=.*/pkgver=${VERSION}/" PKGBUILD \
 && tar -C /home/builder/src -czf burnrate-${VERSION}.tar.gz Burnrate-${VERSION} \
 && makepkg --skipchecksums --noconfirm
USER root
RUN pacman -U --noconfirm /home/builder/pkg/burnrate-*.pkg.tar.zst \
 && burnrate-core version \
 && python3 -c "import sys; sys.path.insert(0, '/usr/lib/burnrate'); import burnrate.ui.app" \
 && mkdir /out && cp /home/builder/pkg/burnrate-*.pkg.tar.zst /out/

FROM scratch AS pkg
COPY --from=build /out/ /
