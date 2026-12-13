# Use the official Vulkan image (compatible with modern AMD/Intel/NVIDIA GPUs)
FROM ghcr.io/ggml-org/llama.cpp:server-vulkan

# Expose server HTTP port
EXPOSE 8080

# Command to launch llama-server
ENTRYPOINT ["/app/llama-server"]
