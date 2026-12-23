#!/usr/bin/env bash
# @summary RPM Fusion extras, each asked separately: nvidia driver, vulkan, full ffmpeg, nvidia/intel hardware codecs
# @usage run fedora/rpmfusion-packages
# @tags fedora dnf rpmfusion nvidia vulkan ffmpeg codecs
# @needs core os pkg
set -euo pipefail
source "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")/../../lib/loader.sh"; use core os pkg
main() {
  os_require_family dnf
  log "updating system packages"; RUN_YES=1 pkg_update
  confirm_do "if a new kernel was installed the system must reboot — reboot now?" sudo shutdown -r now
  if confirm "install nvidia drivers (akmod-nvidia)?"; then
    pkg_install akmod-nvidia; dry sudo dnf mark user akmod-nvidia; [[ -n ${DRY_RUN:-} ]] || sudo modinfo -F version nvidia || true
    if confirm "install nvidia cuda/nvdec/nvenc drivers (akmod-nvidia)?"; then
      pkg_install xorg-x11-drv-nvidia-cuda #optional for cuda/nvdec/nvenc support
    fi
    log "After the RPM transaction ends, please remember to wait until the kmod has been built. This can take up to 5 minutes on some systems."
  fi
  if confirm "install nvidia drivers for gtx 10 series (pascal): akmod-nvidia-580xx?"; then
    pkg_install xorg-x11-drv-nvidia-580xx akmod-nvidia-580xx; [[ -n ${DRY_RUN:-} ]] || sudo modinfo -F version nvidia || true
    if confirm "install nvidia cuda/nvdec/nvenc drivers 12.x (pascal)?"; then
      pkg_install xorg-x11-drv-nvidia-580xx-cuda #optional for cuda up to 12.x support
    fi
    log "After the RPM transaction ends, please remember to wait until the kmod has been built. This can take up to 5 minutes on some systems."
  fi
  confirm_do "install vulkan libraries?" pkg_install vulkan
  if confirm "install full ffmpeg (swap ffmpeg-free)?"; then
    dry sudo dnf swap ${RUN_YES:+-y} ffmpeg-free ffmpeg --allowerasing
    dry sudo dnf update ${RUN_YES:+-y} @multimedia --setopt=install_weak_deps=False --exclude=PackageKit-gstreamer-plugin
  fi
  confirm_do "install nvidia hardware codec (libva-nvidia-driver)?" pkg_install libva-nvidia-driver
  confirm_do "install intel hardware codec (intel-media-driver)?" pkg_install intel-media-driver
}
run_main "$@"
