#!/bin/sh
# PID 1: bring ProtonVPN up as root, then hand off to the official s6 entrypoint.
# v0.20+ drops the container CMD to user hermes, so VPN/iptables cannot run there.
set -eu
start-protonvpn
exec /opt/hermes/docker/entrypoint-dispatch.sh "$@"
