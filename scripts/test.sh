#!/bin/zsh
set -eu
cd "$(dirname "$0")/.."
stage=$(mktemp -d)
trap 'rm -rf "$stage"' EXIT
./scripts/profiles.sh "$stage"
common=(Config.swift Catalog.swift Probe.swift RoutingProtocol.swift)
for suite in Configurations Selection RoutingRequest Startup Modes; do
  extra=()
  if [[ $suite == Modes ]]; then
    sed "s/@main struct SwitchFree/struct SwitchFree/" UI.swift > "$stage/UI.swift"
    extra=(Engine.swift RouterClient.swift Vault.swift Brand.swift Controls.swift Atlas.swift Globe.swift VPN.swift Locations.swift "$stage/UI.swift")
  fi
  swiftc "${common[@]}" "${extra[@]}" "Tests/$suite.swift" -o "$stage/$suite"
  "$stage/$suite" > "$stage/result" 2>&1 || { tail -20 "$stage/result"; exit 1; }
  echo "$suite passed"
done
