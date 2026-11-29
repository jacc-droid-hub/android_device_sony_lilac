### POWER
PRODUCT_COPY_FILES += \
    $(DEVICE_PATH)/config/power/powerhint.json:$(TARGET_COPY_OUT_VENDOR)/etc/powerhint.json

### Stock camera: whitelist CameraCommon like stock (see the file)
PRODUCT_COPY_FILES += \
    $(DEVICE_PATH)/config/sysconfig/sony-camera-sysconfig.xml:$(TARGET_COPY_OUT_SYSTEM)/etc/sysconfig/sony-camera-sysconfig.xml
