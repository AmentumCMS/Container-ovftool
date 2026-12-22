# Use Red Hat Universal Base Image 8
ARG UBIVER=10
ARG GOVC_VER=v0.56.2
ARG GO_VER=1.27.5
ARG BUILD_IMAGE=registry1.dso.mil/ironbank/redhat/ubi/ubi${UBIVER}
ARG BASE_IMAGE=registry1.dso.mil/ironbank/redhat/ubi/ubi${UBIVER}-minimal

# Build govc from source so it links the latest patched Go stdlib
FROM docker.io/library/golang:${GO_VER} AS govc-builder

ARG GOVC_VER

RUN git clone --quiet --depth 1 --branch "${GOVC_VER}" https://github.com/vmware/govmomi.git /src && \
    cd /src/govc && \
    CGO_ENABLED=0 go build -trimpath -ldflags="-s -w -X github.com/vmware/govmomi/cli/flags.BuildVersion=${GOVC_VER#v}" -o /staging/usr/local/bin/govc .

FROM ${BUILD_IMAGE} AS builder

ARG UBIVER
ARG GOVC_VER
ENV GOVC_VERSION=${GOVC_VER}

LABEL maintainer="Amentum CMS NISSC2" \
    description="Containerized OVF export tool with govc and ovftool on UBI"

# Install builder dependencies
RUN dnf update -y &&\
    dnf install -y \
    jq unzip tar findutils && \
    dnf clean all

# Install govc into a staging path
RUN mkdir -p /staging/usr/local/bin && \
    curl -sL "https://github.com/vmware/govmomi/releases/download/${GOVC_VERSION}/govc_Linux_x86_64.tar.gz" \
    | tar -xzvC /staging/usr/local/bin/ &&\
    chmod +x /staging/usr/local/bin/govc

# Download and install the latest OVF Tool into a staging path
COPY scripts/get_ovftool_latest.sh /usr/local/bin/get_ovftool_latest.sh
RUN chmod +x /usr/local/bin/get_ovftool_latest.sh && \
    OVFTOOL_INSTALL_DIR=/staging/opt /usr/local/bin/get_ovftool_latest.sh && \
    rm -rvf /tmp/ovftool-download

FROM ${BASE_IMAGE} AS runtime

ARG UBIVER
ARG GOVC_VER
ENV GOVC_VERSION=${GOVC_VER}

LABEL maintainer="Amentum CMS NISSC2" \
    description="Containerized OVF export tool with govc and ovftool on UBI"

# Install runtime dependencies only
RUN microdnf distro-sync -y &&\
    microdnf update -y &&\
    # Install required packages
    microdnf install -y \
    jq unzip tar pigz gzip \
    libnsl glibc-langpack-en libxcrypt-compat \
    && microdnf clean all

# Remove packages not needed at runtime that carry unfixed Critical/High CVEs (python3-pip-wheel,
# unbound-libs, expat). Verified chain: python3 stack <- crypto-policies-scripts; unbound-libs <- gnutls-dane <- gnutls-utils.
RUN microdnf remove -y \
    python3 python3-libs python3-pip-wheel python-unversioned-command \
    crypto-policies-scripts gnutls-utils gnutls-dane unbound-libs expat && \
    microdnf clean all

RUN cd /usr/lib64 &&\
    ln -vs libnsl.so.1 libnsl.so &&\
    ln -vs libnsl.so.1 libnsl.so.3 &&\
    ln -vs libnsl.so.1 libnsl.so.2 &&\
    echo -e "\nLibnsl Listing:\n$(ls -Alht libnsl.so*)\n"

COPY --from=govc-builder /staging/usr/local/bin/govc /usr/local/bin/govc
COPY --from=builder /staging/opt/ovftool /opt/ovftool

ENV PATH="/opt/ovftool:$PATH"

# Optional: working directory
WORKDIR /workspace

# Check that stuff runs
RUN echo -e "Opt Listing:\n$(ls -Alht /opt/*)\n" &&\
    govc version &&\
    ovftool --version || exit 1

# Default entrypoint
ENTRYPOINT ["/bin/bash"]
