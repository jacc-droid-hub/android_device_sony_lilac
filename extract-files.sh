#!/bin/bash
#
# Copyright (C) 2016 The CyanogenMod Project
# Copyright (C) 2017-2026 The LineageOS Project
#
# SPDX-License-Identifier: Apache-2.0
#

LILAC_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# Called by yoshino-common's extract-files.sh with this device's blob root
function device_fixups() {
    local DEVICE_ROOT="$1"
    local PATCHELF="${PATCHELF:-${LILAC_DIR}/tools/patchelf-0_9}"

    # Fix referenced set_sched_policy for stock audio hal
    "${PATCHELF}" --replace-needed "libcutils.so" "libprocessgroup.so" "${DEVICE_ROOT}"/vendor/lib/hw/audio.primary.msm8998.so

    # Read a finger that is already on the power key when the lock screen starts listening
    # (yoshino-common/hardware/fpc-shim)
    local FPC_SERVICE="${DEVICE_ROOT}"/vendor/bin/hw/fpc_fingerprint@2.1_HIDL-service
    grep -q libfpc_held_finger_shim.so "${FPC_SERVICE}" ||
        "${PATCHELF}" --add-needed libfpc_held_finger_shim.so "${FPC_SERVICE}"

    torch_150ma "${DEVICE_ROOT}"/vendor/lib/libcameralight.so 0x4d52 3c 3b 0x4dcc 00e0ffe746f2a810 44f6f010c0f20200
}

# If we're being sourced by the common script that we called,
# stop right here. No need to go down the rabbit hole.
if [ "${BASH_SOURCE[0]}" != "${0}" ]; then
    return
fi

set -e

export DEVICE=lilac
export DEVICE_COMMON=yoshino-common
export VENDOR=sony

export DEVICE_BRINGUP_YEAR=2017

"${LILAC_DIR}/../${DEVICE_COMMON}/extract-files.sh" "$@"
