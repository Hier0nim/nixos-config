# Keep application settings writable and preserve edits across activations.
lib: destination: source:
lib.hm.dag.entryAfter [ "linkGeneration" ] ''
  settingsFile=${lib.escapeShellArg destination}
  if [[ ! -e "$settingsFile" && ! -L "$settingsFile" ]]; then
    run install -Dm600 ${source} "$settingsFile"
  fi
''
