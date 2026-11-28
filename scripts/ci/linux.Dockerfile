# Linux build image for GestoCore and GestoLinux (issues #166, #172).
# GTK 4.6 and libxcb from Ubuntu 22.04, the base of swift:6.0.
FROM swift:6.0
RUN apt-get update \
    && apt-get install -y --no-install-recommends libgtk-4-dev libxcb1-dev pkg-config \
    && rm -rf /var/lib/apt/lists/*
