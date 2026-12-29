#!/bin/zsh
set -eu
cd "$(dirname "$0")/.."
dest=${1:?Provide a destination directory}
mkdir -p "$dest"
while read -r hash file; do
  id=${file%%[-.]*}
  proto=udp
  [[ $file == *-tcp.ovpn ]] && proto=tcp
  curl --ipv4 --fail --silent --show-error --retry 2 --max-time 25 \
    "https://downloads.nordcdn.com/configs/files/ovpn_$proto/servers/$id.nordvpn.com.$proto.ovpn" -o "$dest/$file"
  (cd "$dest" && print -r -- "$hash  $file" | shasum -a 256 -c -)
done < scripts/profiles.sha256
