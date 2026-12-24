#!/bin/bash

# Added as an extra script to avoid distributing proprietary firmware in the image

root=$(mktemp -d)
git clone https://github.com/yurinogueira/rtl8761bu-firmware.git $root/rtl8761bu-firmware

sudo mkdir -p /etc/firmware/rtl_bt
sudo install -m 644 $root/rtl8761bu-firmware/rtl8761bu_fw.bin     /etc/firmware/rtl_bt/rtl8761bu_fw.bin
sudo install -m 644 $root/rtl8761bu-firmware/rtl8761bu_config.bin /etc/firmware/rtl_bt/rtl8761bu_config.bin

if command -v zstd >/dev/null 2>&1; then
  sudo zstd -q -f -k /etc/firmware/rtl_bt/rtl8761bu_fw.bin
  sudo zstd -q -f -k /etc/firmware/rtl_bt/rtl8761bu_config.bin
fi

# cleanup
rm -rf $root
