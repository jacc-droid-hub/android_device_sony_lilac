#!/bin/bash
#
# Copyright (C) 2016 The CyanogenMod Project
# Copyright (C) 2017-2020 The LineageOS Project
#
# SPDX-License-Identifier: Apache-2.0
#

set -e

DEVICE=lilac
VENDOR=sony

# Load extract_utils and do some sanity checks
MY_DIR="${BASH_SOURCE%/*}"
if [[ ! -d "$MY_DIR" ]]; then MY_DIR="$PWD"; fi

LINEAGE_ROOT="$MY_DIR"/../../..

HELPER="$LINEAGE_ROOT"/vendor/lineage/build/tools/extract_utils.sh
# RR-Q keeps the helper in vendor/rr
[ -f "$HELPER" ] || HELPER="$LINEAGE_ROOT"/vendor/rr/build/tools/extract_utils.sh
if [ ! -f "$HELPER" ]; then
    echo "Unable to find helper script at $HELPER"
    exit 1
fi

# Patch utils if not done
if ! grep -qF "# if line contains apk, jar or vintf fragment, it needs to be packaged" "$HELPER"; then
    patch --directory "$(dirname "$HELPER")" --quiet --no-backup-if-mismatch << 'EOF'
		Author: Michael Bestas <mkbestas@lineageos.org>
		Date:   Mon Nov 15 22:18:04 2021 +0200
		
		    extract_utils: Automatically add apk/jar/vintf fragments to PRODUCT_PACKAGES
		    
		    Change-Id: I9d12e00c294d02b40fde2b66d7797f69f6504c35
		diff --git a/extract_utils.sh b/extract_utils.sh
		index 455830f..b3dce4a 100644
		--- a/extract_utils.sh
		+++ b/extract_utils.sh
		@@ -1127,6 +1127,13 @@ function parse_file_list() {
		             PRODUCT_PACKAGES_LIST+=("${SPEC#-}")
		             PRODUCT_PACKAGES_HASHES+=("$HASH")
		             PRODUCT_PACKAGES_FIXUP_HASHES+=("$FIXUP_HASH")
		+        # if line contains apk, jar or vintf fragment, it needs to be packaged
		+        elif suffix_match_file ".apk" "$(src_file "$SPEC")" || \
		+             suffix_match_file ".jar" "$(src_file "$SPEC")" || \
		+             [[ "$SPEC" == *"etc/vintf/manifest/"* ]]; then
		+            PRODUCT_PACKAGES_LIST+=("$SPEC")
		+            PRODUCT_PACKAGES_HASHES+=("$HASH")
		+            PRODUCT_PACKAGES_FIXUP_HASHES+=("$FIXUP_HASH")
		         else
		             PRODUCT_COPY_FILES_LIST+=("$SPEC")
		             PRODUCT_COPY_FILES_HASHES+=("$HASH")
		@@ -1794,11 +1801,7 @@ function generate_prop_list_from_image() {
		         if array_contains "$FILE" "${skipped_vendor_files[@]}"; then
		             continue
		         fi
		-        if suffix_match_file ".apk" "$FILE" ; then
		-            echo "-vendor/$FILE" >> "$output_list_tmp"
		-        else
		-            echo "vendor/$FILE" >> "$output_list_tmp"
		-        fi
		+        echo "vendor/$FILE" >> "$output_list_tmp"
		     done
		 
		     # Sort merged file with all lists
EOF
fi
source "${HELPER}"

if [ -z "${PATCHELF}" ]; then
    PATCHELF="$MY_DIR"/tools/patchelf-0_9
fi

# Default to sanitizing the vendor folder before extraction
CLEAN_VENDOR=true

SECTION=

while [ "$1" != "" ]; do
    case $1 in
        -n | --no-cleanup )     CLEAN_VENDOR=false
                                ;;
        -s | --section )        shift
                                SECTION=$1
                                CLEAN_VENDOR=false
                                ;;
        * )                     SRC=$1
                                ;;
    esac
    shift
done

if [ -z "$SRC" ]; then
    SRC=adb
fi

# Initialize the helper
setup_vendor "$DEVICE" "$VENDOR" "$LINEAGE_ROOT" false "$CLEAN_VENDOR"

extract "$MY_DIR"/proprietary-files.txt "$SRC" "$SECTION"
extract "$MY_DIR"/proprietary-files-vendor.txt "$SRC" "$SECTION"

#
# Blobs fixup start
#

DEVICE_ROOT="$LINEAGE_ROOT"/vendor/"$VENDOR"/"$DEVICE"/proprietary

# Fix referenced set_sched_policy for stock audio hal
"${PATCHELF}" --replace-needed "libcutils.so" "libprocessgroup.so" "${DEVICE_ROOT}"/vendor/lib/hw/audio.primary.msm8998.so

# Let ffu load ufs firmare files from /etc
sed -i 's/\/lib\/firmware\/ufs/\/etc\/firmware\/ufs/g' "${DEVICE_ROOT}"/vendor/bin/ffu

# Add a restorecon for /persist/wlan to taimport_vendor.rc
sed -i '4 a\    restorecon /persist/wlan' "${DEVICE_ROOT}"/vendor/etc/init/taimport_vendor.rc

# Change xml version from 2.0 to 1.0
sed -i 's/version\=\"2\.0\"/version\=\"1\.0\"/g' "${DEVICE_ROOT}"/product/etc/permissions/vendor.qti.hardware.data.connection-V1.0-java.xml
sed -i 's/version\=\"2\.0\"/version\=\"1\.0\"/g' "${DEVICE_ROOT}"/product/etc/permissions/vendor.qti.hardware.data.connection-V1.1-java.xml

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

torch_150ma "${DEVICE_ROOT}"/vendor/lib/libcameralight.so 0x4d52 3c 3b 0x4dcc 00e0ffe746f2a810 44f6f010c0f20200

# Fix product path
function fix_product_path () {
    sed -i \
        's/\/system\/framework\//\/system\/product\/framework\//g' \
        "$DEVICE_ROOT"/"$1"
}

fix_product_path product/etc/permissions/com.qualcomm.qti.imscmservice-V2.0-java.xml
fix_product_path product/etc/permissions/com.qualcomm.qti.imscmservice-V2.1-java.xml
fix_product_path product/etc/permissions/com.qualcomm.qti.imscmservice.xml
fix_product_path product/etc/permissions/embms.xml
fix_product_path product/etc/permissions/lpa.xml
fix_product_path product/etc/permissions/qcrilhook.xml
fix_product_path product/etc/permissions/telephonyservice.xml

#
# Blobs fixup end
#

"$MY_DIR"/setup-makefiles.sh
