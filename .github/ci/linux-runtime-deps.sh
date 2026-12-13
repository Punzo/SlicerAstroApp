#!/bin/bash
# The libraries of a desktop Linux that the application uses, and Xvfb (Ubuntu)
set -euo pipefail
# the Microsoft packages of the GitHub runners are not used, and an outage of
# their source fails apt-get update
sudo rm -f /etc/apt/sources.list.d/microsoft-prod.*
sudo apt-get update -q
sudo apt-get install -y -q xvfb xauth libegl1 libopengl0 libgl1 libglu1-mesa libxkbcommon0 libxkbcommon-x11-0 \
  libglib2.0-0 libdbus-1-3 libcups2 libfontconfig1 libfreetype6 libpcre2-16-0 libpulse0 libxrandr2 \
  libx11-6 libx11-xcb1 libxext6 libxt6 libsm6 libice6 libxcb1 libxcb-cursor0 libxcb-icccm4 \
  libxcb-image0 libxcb-keysyms1 libxcb-randr0 libxcb-render0 libxcb-render-util0 libxcb-shape0 \
  libxcb-shm0 libxcb-sync1 libxcb-util1 libxcb-xfixes0 libxcb-xinerama0 libxcb-xkb1
