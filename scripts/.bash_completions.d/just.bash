if command -v just >/dev/null 2>&1; then
  eval "$(just --completions bash)"

  _just_recipes_first() {
    if ((COMP_CWORD == 1)) && [[ ${COMP_WORDS[1]} != -* ]]; then
      compopt +o bashdefault +o default +o nospace
      mapfile -t COMPREPLY < <(
        compgen -W "$(just --summary 2>/dev/null)" \
          -- "${COMP_WORDS[1]}"
      )
    else
      _clap_complete_just
    fi
  }

  complete -o nospace -o bashdefault -o nosort \
    -F _just_recipes_first just
fi
