#!/bin/bash
#
# Copyright (C) 2016 The CyanogenMod Project
# Copyright (C) 2017-2026 The LineageOS Project
#
# SPDX-License-Identifier: Apache-2.0
#

LILAC_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# Bytes of the file at an offset, as lowercase hex
function hex_at() {
    od -An -tx1 -v -j "$(( $2 ))" -N "$(( ${#3} / 2 ))" "$1" | tr -d ' \n'
}

# Raise the flashlight from Sony's 25 mA to 150 mA (total for both LEDs): chip_vr_torch_turnon
# passes a fixed 25000 uA to chip_torch_set_current. Point its branch 2 bytes earlier and
# replace the two no-op branches and the 25000 load with a 150000 load (the XDA
# "low flashlight brightness fix" by S-trace). Patches nothing unless all the bytes match.
function torch_150ma() {
    local file="$1" branch="$2" old_branch="$3" new_branch="$4" load="$5" old_load="$6" new_load="$7"
    if [ "$(hex_at "$file" "$branch" "$old_branch")" != "$old_branch" ] ||
            [ "$(hex_at "$file" "$load" "$old_load")" != "$old_load" ]; then
        echo "${file##*/}: not the expected libcameralight, flashlight left at 25 mA" >&2
        return 0
    fi
    printf "$(sed 's/../\\x&/g' <<< "$new_branch")" | dd of="$file" bs=1 seek="$(( branch ))" conv=notrunc status=none
    printf "$(sed 's/../\\x&/g' <<< "$new_load")" | dd of="$file" bs=1 seek="$(( load ))" conv=notrunc status=none
}

# Called by yoshino-common's extract-files.sh with this device's blob root
function device_fixups() {
    local DEVICE_ROOT="$1"
    local PATCHELF="${PATCHELF:-${LILAC_DIR}/tools/patchelf-0_9}"

    # Fix referenced set_sched_policy for stock audio hal
    "${PATCHELF}" --replace-needed "libcutils.so" "libprocessgroup.so" "${DEVICE_ROOT}"/vendor/lib/hw/audio.primary.msm8998.so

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
