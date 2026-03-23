# Use the Ubuntu 22.04 base image
FROM ubuntu:jammy
COPY --from=ghcr.io/astral-sh/uv:latest /uv /uvx /bin/

# Avoid interactive prompts during installation
ENV DEBIAN_FRONTEND=noninteractive

# --- 1. Install Official Prophesee SDK (Keep Proprietary Libs) ---
RUN apt-get update && \
    apt-get install -y --no-install-recommends \
    curl \
    wget \
    ca-certificates \
    libcanberra-gtk-module \
    mesa-utils \
    ffmpeg \
    python3.10 \
    python3-pip \
    python3-dev \
    git \
    build-essential \
    software-properties-common \
    unzip \
    cmake && \
    echo "deb [arch=amd64 trusted=yes] https://apt.prophesee.ai/dists/public/baiTh5si/ubuntu jammy sdk" > /etc/apt/sources.list.d/prophesee.list && \
    apt-get update && \
    apt-get install -y metavision-sdk

# --- 2. Install OpenEB Build Dependencies (From README) ---
# We need these to compile the source code
RUN apt-get install -y --no-install-recommends \
    libopencv-dev \
    libboost-all-dev \
    libusb-1.0-0-dev \
    libprotobuf-dev \
    protobuf-compiler \
    libhdf5-dev \
    hdf5-tools \
    libglew-dev \
    libglfw3-dev \
    libgtest-dev \
    libgmock-dev

# Install Python dependencies required for building bindings
# Using pip as requested by README versions
RUN python3 -m pip install pip --upgrade && \
    python3 -m pip install "opencv-python==4.5.5.64" "sk-video==1.1.10" "fire==0.4.0" "numpy==1.23.4" "h5py==3.7.0" pandas scipy pytest command_runner

# --- 3. Install Pybind11 Manual Build (From README) ---
# The README explicitly states pybind11 v2.6.0 must be installed manually for Python bindings
WORKDIR /tmp
RUN wget https://github.com/pybind/pybind11/archive/v2.6.0.zip && \
    unzip v2.6.0.zip && \
    cd pybind11-2.6.0/ && \
    mkdir build && cd build && \
    cmake .. -DPYBIND11_TEST=OFF && \
    cmake --build . && \
    make install

# --- 4. Build and Install Custom OpenEB (The Patch) ---
WORKDIR /tmp/openeb_build
# Clone the specific branch with the fix
RUN git clone --branch fix_hal_config https://github.com/menonlab-rich/openeb.git .

# Configure CMake
# Critical: We set CMAKE_INSTALL_PREFIX=/usr to overwrite the libraries installed by 'apt-get install metavision-sdk'
# This ensures the system uses your compiled libraries (with the fix) instead of the default ones.
RUN mkdir build && cd build && \
    cmake .. \
    -DBUILD_TESTING=OFF \
    -DCOMPILE_PYTHON3_BINDINGS=ON \
    -DCMAKE_INSTALL_PREFIX=/usr \
    -DPYTHON3_SITE_PACKAGES=/usr/lib/python3/dist-packages

# Compile and Install (Overwrite)
RUN cd build && \
    cmake --build . --config Release -- -j $(nproc) && \
    cmake --build . --target install

# --- 5. Cleanup and User Setup ---
# Clean up build artifacts to keep image smaller
WORKDIR /data
RUN rm -rf /tmp/openeb_build /tmp/pybind11*

RUN apt-get update && \
    apt-get install -y --no-install-recommends \
    g++ \
    make \
    libc6 \
    libibverbs1 \
    librdmacm1 \
    libx264-dev \
    libx265-dev \
    # Additional utilities useful for GigE debugging in container
    iproute2 \
    iputils-ping \
    net-tools

# --- 7. Copy and Configure Arena SDK ---
# Copy the extracted SDK directory into the container
COPY ArenaSDK_Linux_x64 /opt/ArenaSDK_Linux_x64

WORKDIR /opt/ArenaSDK_Linux_x64
# Run the configuration script. This runs ldconfig internally.
RUN sh Arena_SDK_Linux_x64_AVMP.conf -cti

# Explicitly set the GenTL path so tools and Python bindings can locate the .cti providers
ENV GENICAM_GENTL64_PATH=/opt/ArenaSDK_Linux_x64/lib64

# Reset workdir to the user workspace
WORKDIR /data

RUN adduser user
USER user

# Update environment variables (Just in case, though installing to /usr usually solves this)
ENV LD_LIBRARY_PATH=$LD_LIBRARY_PATH:/usr/lib
ENV HDF5_PLUGIN_PATH=$HDF5_PLUGIN_PATH:/usr/lib/x86_64-linux-gnu/hdf5/plugins
ENV PYTHONPATH=/usr/lib/python3/dist-packages

# Default command
CMD [ "/bin/bash" ]
