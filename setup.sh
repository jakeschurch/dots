#!/usr/bin/env bash

set -Eeuo pipefail

(
  read -rsp 'Forgejo token: ' FORGEJO_TOKEN
  echo
  export FORGEJO_TOKEN
  export GIT_CONFIG_COUNT=2
  export GIT_CONFIG_KEY_0=credential.https://git.jakeschurch.com.helper
  export GIT_CONFIG_VALUE_0=
  export GIT_CONFIG_KEY_1=credential.https://git.jakeschurch.com.helper
  export GIT_CONFIG_VALUE_1='!f() { [ "$1" = get ] && printf "username=jake\npassword=%s\n" "$FORGEJO_TOKEN"; }; f'
  nix run
)

nix run "$*" --accept-flake-config
