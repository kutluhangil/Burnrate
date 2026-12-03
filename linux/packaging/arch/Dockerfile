# Builds and installs the PKGBUILD on Arch Linux (x86_64) from this checkout, then smoke-tests it.
#   docker buildx build -f linux/packaging/arch/Dockerfile --target pkg --output dist/arch .
# Opens no ports. Arch Linux ARM (aarch64) builds the same PKGBUILD natively; see docs/linux.
FROM archlinux:latest AS build
RUN pacman -Syu --noconfirm --needed base-devel git go python python-gobject python-cairo gtk4 libadwaita \
 && useradd -m builder
ARG VERSION=0.2.0
COPY --chown=builder . /home/builder/src/UsageAI-Bar-${VERSION}
USER builder
WORKDIR /home/builder/pkg
RUN cp /home/builder/src/UsageAI-Bar-${VERSION}/linux/packaging/arch/PKGBUILD . \
 && sed -i "s/^pkgver=.*/pkgver=${VERSION}/" PKGBUILD \
 && tar -C /home/builder/src -czf usageai-bar-${VERSION}.tar.gz UsageAI-Bar-${VERSION} \
 && makepkg --skipchecksums --noconfirm
USER root
RUN pacman -U --noconfirm /home/builder/pkg/usageai-bar-*.pkg.tar.zst \
 && usageai-core version \
 && python3 -c "import sys; sys.path.insert(0, '/usr/lib/usageai-bar'); import usageai_bar.ui.app" \
 && mkdir /out && cp /home/builder/pkg/usageai-bar-*.pkg.tar.zst /out/

FROM scratch AS pkg
COPY --from=build /out/ /
