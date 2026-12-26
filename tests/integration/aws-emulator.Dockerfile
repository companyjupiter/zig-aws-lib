# https://docs.aws.amazon.com/emulator/latest/userguide/getting-started-docker.html
ARG BASE_IMAGE=amazonlinux:2023
FROM ${BASE_IMAGE}
ARG RPM_ARCH=x86_64
# Pinned, because a new version can drop an operation: 1.0.1394.1 no longer answers TranslateText.
ARG EMULATOR_VERSION=1.0.1384
ADD https://downloads.aws.com/aws-emulator/packages/aws-emulator/LTS/aws-emulator-${EMULATOR_VERSION}-1-${RPM_ARCH}.rpm /tmp/aws-emulator.rpm
RUN rpm -i /tmp/aws-emulator.rpm && rm /tmp/aws-emulator.rpm \
    && mkdir -p /home/emulator && chown 1000 /home/emulator
USER 1000
ENV HOME=/home/emulator EMULATOR_BIND_ADDRESS=0.0.0.0
ENTRYPOINT ["aws-emulator"]
