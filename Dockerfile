FROM osrf/ros:humble-desktop

# Install v4l2-camera, usb-cam and cyclonedds for ROS2 Humble
RUN apt-get update && apt-get install -y \
    ros-humble-v4l2-camera \
    ros-humble-usb-cam \
    ros-humble-image-transport-plugins \
    ros-humble-rmw-cyclonedds-cpp \
    v4l-utils \
    && rm -rf /var/lib/apt/lists/*

# Source ROS2 setup in bashrc
RUN echo "source /opt/ros/humble/setup.bash" >> ~/.bashrc


WORKDIR /ros2_ws
