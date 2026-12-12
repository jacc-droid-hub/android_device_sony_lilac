#!/bin/bash
#
# Copyright (C) 2017-2026 The LineageOS Project
#
# SPDX-License-Identifier: Apache-2.0
#

set -e

export DEVICE=lilac
export DEVICE_COMMON=yoshino-common
export VENDOR=sony

export DEVICE_BRINGUP_YEAR=2017

"$(dirname "${BASH_SOURCE[0]}")/../${DEVICE_COMMON}/setup-makefiles.sh" "$@"
