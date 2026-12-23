# Linux build image for GestoCore and GestoLinux (issues #166, #172).
# Ubuntu 22.04 (jammy) on purpose: GTK 4.6 like Zorin OS 17, the oldest desktop Gesto supports.
# swift:6.0 without a suffix is Ubuntu 24.04 with GTK 4.14 and would hide APIs missing in 4.6.
FROM swift:6.0-jammy
# gjs runs the tests of the GNOME Shell extension; it has no shell modules, so only code without them is tested here.
RUN apt-get update \
    && apt-get install -y --no-install-recommends libgtk-4-dev libxcb1-dev libxcb-xinput-dev libxext-dev libcairo2-dev pkg-config gnupg gpgv gjs \
    && rm -rf /var/lib/apt/lists/*
