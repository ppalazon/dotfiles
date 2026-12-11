# shellcheck shell=bash

# Let Herdr own completion alerts without changing OMP outside Herdr.
if [[ ${HERDR_ENV:-} == 1 ]]; then
  _herdr_omp_config="${XDG_CONFIG_HOME:-$HOME/.config}/herdr/omp-notifications.yml"
  case ":${PI_CONFIG_FILES:-}:" in
    *":$_herdr_omp_config:"*) ;;
    *) export PI_CONFIG_FILES="${PI_CONFIG_FILES:+$PI_CONFIG_FILES:}$_herdr_omp_config" ;;
  esac
  unset _herdr_omp_config
fi
