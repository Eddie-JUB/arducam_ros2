#!/bin/bash

# Dynamically find the Arducam video device
VIDEO_DEVICE=$(v4l2-ctl --list-devices | grep -A 1 "Arducam" | tail -n 1 | awk '{print $1}')

if [ -z "$VIDEO_DEVICE" ]; then
    echo "ERROR: Arducam device not found! Please check the USB connection."
    exit 1
fi

echo "=== Detected Arducam on $VIDEO_DEVICE ==="

DOCKER_IMAGE_NAME="arducam_ros2_humble"
CONTAINER_NAME="arducam_ros2_container"
CONFIG_ENV="config.env"
CONFIG_YAML="config.yaml"
FASTDDS_XML="fastdds.xml"

# Extract ROS_DOMAIN_ID from config.yaml
DOMAIN_ID=$(grep -E "^ *ROS_DOMAIN_ID:" "$CONFIG_YAML" | awk -F ':' '{print $2}' | tr -d ' ')
if [ -z "$DOMAIN_ID" ]; then
    DOMAIN_ID=0
fi

# Create FastDDS SHM Profile (Max payload 100MB for 4208x3120 rgb8)
cat << 'EOF' > "$FASTDDS_XML"
<?xml version="1.0" encoding="UTF-8" ?>
<profiles xmlns="http://eprosima.com/XMLSchemas/fastRTPS_Profiles">
    <transport_descriptors>
        <transport_descriptor>
            <transport_id>shm_transport</transport_id>
            <type>SHM</type>
            <maxMessageSize>104857600</maxMessageSize>
            <segment_size>104857600</segment_size>
        </transport_descriptor>
    </transport_descriptors>
    <participant profile_name="shm_profile" is_default_profile="true">
        <rtps>
            <userTransports>
                <transport_id>shm_transport</transport_id>
            </userTransports>
            <useBuiltinTransports>false</useBuiltinTransports>
        </rtps>
    </participant>
</profiles>
EOF

# Create config file with FastDDS settings and dynamic Domain ID
echo "ROS_DOMAIN_ID=$DOMAIN_ID" > "$CONFIG_ENV"
echo "RMW_IMPLEMENTATION=rmw_fastrtps_cpp" >> "$CONFIG_ENV"
echo "FASTRTPS_DEFAULT_PROFILES_FILE=/fastdds.xml" >> "$CONFIG_ENV"

echo "=== Building Docker Image ==="
docker build -t $DOCKER_IMAGE_NAME .

echo "=== Removing old container if exists ==="
docker rm -f $CONTAINER_NAME 2>/dev/null

echo "=== Enabling GUI Access for Docker ==="
# Force DISPLAY to :0 since /tmp/.X11-unix/X0 exists
export DISPLAY=:0
xhost +

echo "=== Running ROS2 Humble Container ==="
# Run container in detached mode first
docker run -d -it \
    --name $CONTAINER_NAME \
    --privileged \
    --network host \
    -v /dev:/dev \
    -v /tmp/.X11-unix:/tmp/.X11-unix:rw \
    -v /run/user/1000/gdm/Xauthority:/root/.Xauthority:rw \
    -v $(pwd)/$FASTDDS_XML:/fastdds.xml:ro \
    -v $(pwd)/$CONFIG_YAML:/config.yaml:ro \
    -e DISPLAY=:0 \
    -e QT_X11_NO_MITSHM=1 \
    --env-file $CONFIG_ENV \
    --shm-size=4g \
    $DOCKER_IMAGE_NAME bash

echo "=== Waiting for container to start ==="
sleep 2

echo ""
echo "==========================================================="
echo " Arducam ROS2 node is starting in the FOREGROUND."
echo " Domain ID: $DOMAIN_ID (Loaded from $CONFIG_YAML)"
echo " Parameters loaded from: $CONFIG_YAML"
echo " You will see the logs here."
echo " Press Ctrl+C to stop the camera node."
echo "==========================================================="
echo " To view the stream using rqt, open ANOTHER terminal and run:"
echo " docker exec -it $CONTAINER_NAME bash"
echo " rqt"
echo ""
echo " *** CRITICAL INSTRUCTION FOR RQT ***"
echo " In rqt_image_view, you MUST check the box that says:"
echo " [v] Use sensor_data QoS policy"
echo " If you don't check this, rqt will not receive the frames!"
echo "==========================================================="
echo ""

# Launch usb_cam node in FOREGROUND using config.yaml
docker exec -it $CONTAINER_NAME bash -c "source /opt/ros/humble/setup.bash && \
ros2 run usb_cam usb_cam_node_exe \
--ros-args \
--params-file /config.yaml \
-p video_device:=$VIDEO_DEVICE"

echo ""
echo "Camera node stopped."
echo "You can manually stop the container by running: docker rm -f $CONTAINER_NAME"
