# Arducam 13MP (IMX258) ROS 2 Humble Integration

## Overview
This repository provides a fully containerized ROS 2 Humble pipeline for the **Arducam 13MP IMX258 OIS Motorized Focus USB 3.0 Camera** (Model: B0485). 

It is specifically engineered to handle the extremely high bandwidth requirements of streaming 4K (4208x3120) uncompressed YUYV frames over a ROS 2 network by utilizing FastDDS Shared Memory (SHM) and optimized V4L2 configurations.

## Key Features
- **Dynamic Device Detection**: Automatically discovers the correct `/dev/video*` path at runtime, resolving mapping errors caused by system restarts or USB replugging.
- **FastDDS Zero-Copy SHM**: Replaces the standard UDP transport with a custom FastDDS XML profile, enabling 100MB+ payloads to transfer entirely in RAM. This prevents the network saturation deadlocks (`retcode -58`) commonly seen with CycloneDDS.
- **Unified YAML Configuration**: Uses a single `config.yaml` to elegantly manage both ROS Environment Variables (e.g., `ROS_DOMAIN_ID`) and `usb_cam` node parameters.
- **Auto GUI Forwarding**: Seamlessly forwards X11/GUI streams from the Docker container to the host for real-time visualization in `rqt`.

---

## ⚠️ Known Issues & Hardware Caveats (Important!)

During development, several critical hardware and driver quirks were identified. Please read carefully before operating the camera:

### 1. USB 3.0 Bandwidth Limits (Kernel Timeouts)
Streaming uncompressed YUYV at 4208x3120 requires massive USB bandwidth (~300+ MB/s).
- **Symptoms**: If connected to a USB hub, a low-quality cable, or a front-panel port, the Linux kernel will fail to allocate isochronous bandwidth. The `usb_cam` node will crash with `Select timeout, exiting...` or hang indefinitely at `Starting camera`.
- **Solution**: You **MUST** connect the camera directly to a USB 3.0+ port on the **back panel (motherboard)** of your PC. Do not share the bus with other high-bandwidth devices. If it hangs, unplug, wait 10 seconds, and plug it into a different port. We strongly recommend running at `5.0` FPS for maximum stability at 4K.

### 2. Overexposure / White-out Bug (`brightness` override)
- **Symptoms**: The image appears completely washed out (white) with heavy color grain/noise.
- **Cause**: The `usb_cam` node natively forces a default `brightness` value of `50`. For the Arducam IMX258, a value of 50 pushes the sensor into extreme overexposure and amplifies noise.
- **Solution**: The `config.yaml` is pre-configured with `brightness: 0`. Do not remove this parameter, or the camera will wash out again.

### 3. Motorized Focus Control
- **Symptoms**: Setting `auto_focus: true` in ROS 2 throws a warning or does nothing.
- **Cause**: The Arducam IMX258 firmware does not expose the standard V4L2 `focus_auto` switch to the Linux kernel. It only exposes `focus_absolute` (motor step 0-1023).
- **Solution**: To focus the camera, you must manually drive the lens motor using `v4l2-ctl` from the host PC while the stream is running:
  ```bash
  # Example: Move motor to step 300
  v4l2-ctl -d /dev/video0 -c focus_absolute=300
  ```
  *(Adjust the value between 0 and 1023 until the image is sharp, then save it in your `config.yaml` for next time).*

### 4. ROS 2 Reliable QoS Deadlocks
- **Symptoms**: When launching `rqt` to view the 40MB frames, the entire camera node freezes.
- **Cause**: `rqt` is a slow subscriber. Drawing a 13-Megapixel frame takes considerable time. If `Reliable` QoS is used, the DDS queue fills up instantly, deadlocking the publisher.
- **Solution**: The camera is configured to use `Best Effort`. When using `rqt_image_view`, you **MUST** check the `Use sensor_data QoS policy` checkbox.

---

## Usage Guide

### 1. Configure Parameters
Open `config.yaml` to modify the camera settings.
```yaml
env_vars:
  ros__parameters:
    ROS_DOMAIN_ID: 20

/**:
  ros__parameters:
    image_width: 4208
    image_height: 3120
    framerate: 5.0
    brightness: 0
    pixel_format: "yuyv"
    # auto_focus: true  # Cannot be used for IMX258
```

### 2. Start the Camera Pipeline
Run the initialization script. This will build the container, apply X11 permissions, dynamically generate the bridge `.env` file, and launch the `usb_cam` node in the foreground.
```bash
./run_arducam.sh
```
*(Press `Ctrl+C` to cleanly stop the stream).*

### 3. Visualize the Stream
Open a new terminal while the script is running:
```bash
docker exec -it arducam_ros2_container bash
rqt
```
1. Select `Plugins` -> `Visualization` -> `Image View`.
2. Select `/image_raw` from the dropdown.
3. **CRITICAL:** Check the `☑ Use sensor_data QoS policy` box to allow the frames to render!
