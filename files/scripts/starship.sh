#!/bin/bash

set -euo pipefail

root=$(mktemp -d)

#install_dir="/usr/bin"
install_dir="./test-install"

# prepare the download URL
repo="starship/starship"
version=$(curl -L -s -H 'Accept: application/json' https://github.com/${repo}/releases/latest | sed -e 's/.*"tag_name":"\([^"]*\)".*/\1/')

download_file="starship-x86_64-unknown-linux-gnu.tar.gz"
download_hash="${download_file}.sha256"
download_url="https://github.com/${repo}/releases/download/${version}/${download_file}"

echo "Installing starship @ ${version} from ${download_url}"

(
  cd $root
  curl -L -o starship.tar.gz $download_url
  tar xzvf starship.tar.gz
  install -Dm 755 starship -t "$install_dir"
)

# cleanup
rm -rf $root
