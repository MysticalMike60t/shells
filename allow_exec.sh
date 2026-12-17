#!/usr/bin/env bash

[[ "$EUID" == 0 ]] || exec sudo bash "$0" "$@"

SCRIPT_DIR="$( cd -- "$( dirname -- "${BASH_SOURCE[0]}" )" &> /dev/null && pwd )"

sudo setfacl -Rm u::rwx "${SCRIPT_DIR}"/*
sudo setfacl -Rm d:u::rwx "${SCRIPT_DIR}"/*
echo "Set all files perms in ${SCRIPT_DIR} to allow exec, and set exec as new default ACL."
