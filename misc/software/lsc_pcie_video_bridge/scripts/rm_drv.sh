#!/bin/bash
# SPDX-License-Identifier: MIT
#
# Copyright (c) 2026 Lattice Semiconductor Corporation
#

MODULE_NAME="lsc_pcie_video_bridge"

sudo rmmod "$MODULE_NAME"

if [ $? -eq 0 ]; then
    echo "[INFO] $MODULE_NAME unloaded successfully."
else
    echo "[ERROR] Failed to unload $MODULE_NAME."
    exit 1
fi
