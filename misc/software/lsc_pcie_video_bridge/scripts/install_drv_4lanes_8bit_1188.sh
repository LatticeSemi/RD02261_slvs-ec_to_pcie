#!/bin/bash
# SPDX-License-Identifier: MIT
#
# Copyright (c) 2026 Lattice Semiconductor Corporation
#

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PROJECT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
KO_FILE="$PROJECT_DIR/src/lsc_pcie_video_bridge.ko"
MODULE_NAME="lsc_pcie_video_bridge"
# 1, 2, 4
LANES=4
# 8, 10, 12
BIT_WIDTH=8
# 1188000000, 2376000000, 4752000000
DATA_RATE=1188000000

echo "[INFO] Loading $MODULE_NAME with slvs_ec_lanes=$LANES, slvs_ec_bit_width=$BIT_WIDTH, slvs_ec_data_rate=$DATA_RATE..."
sudo modprobe videobuf2-common
sudo modprobe videobuf2-dma-sg
sudo modprobe videobuf2-v4l2
sudo modprobe v4l2-async
sudo modprobe v4l2-fwnode
sudo insmod "$KO_FILE" slvs_ec_lanes=$LANES slvs_ec_bit_width=$BIT_WIDTH slvs_ec_data_rate=$DATA_RATE
if [ $? -ne 0 ]; then
    echo "[ERROR] Failed to load $MODULE_NAME."
else
    echo "[INFO] $MODULE_NAME loaded successfully."
fi
