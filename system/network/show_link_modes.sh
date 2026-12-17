#!/usr/bin/env bash

[[ "$EUID" == 0 ]] || exec sudo bash "$0" "$@"

read -rp "Enter interface (Ex: eth0): " INTERFACE
sudo ethtool --show-eee "${INTERFACE}"
