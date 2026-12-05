_: {
  services.xserver.videoDrivers = [ "nvidia" ];

  hardware.nvidia = {
    # Proprietary modules: the open ones broke the single-GPU VM (card stayed black, fans full),
    # lock up Ampere + Hyprland (open-gpu-kernel-modules#1411) and fail VFIO ROM reads (#955).
    open = false;

    # PAT instead of MTRR for write-combined mappings.
    moduleParams.nvidia.NVreg_UsePageAttributeTable = 1;

    modesetting.enable = true;

    powerManagement.enable = true;

    nvidiaSettings = true;
  };

}
