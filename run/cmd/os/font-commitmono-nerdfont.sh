#!/usr/bin/env bash
# @summary Install the CommitMono Nerd Font system-wide
# @usage run os/font-commitmono-nerdfont
# @tags os fonts mono nerdfont
# @needs core dl
set -euo pipefail
source "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")/../../lib/loader.sh"; use core dl
main() {
	# https://github.com/ryanoasis/nerd-fonts/releases
	local url="https://github.com/ryanoasis/nerd-fonts/releases/download/v3.5.1/CommitMono.tar.xz"
  local tmp=""; tmpdir tmp
	local font_archive="$tmp/CommitMonoNerdFont.tar.xz"
	local font_extracted="$tmp/CommitMonoNerdFontExtracted"
  log "downloading CommitMono Nerd Font"; dl_to "$font_archive" "$url"
	log "extracting font archive files"; mkdir -p "$font_extracted"; tar --overwrite -xf "$font_archive" -C "$font_extracted"
  [[ -f $font_archive ]] || die "failed to download font archive"
  for fontfile in CommitMonoNerdFontMono-Regular.otf CommitMonoNerdFontMono-Italic.otf CommitMonoNerdFontMono-Bold.otf CommitMonoNerdFontMono-BoldItalic.otf; do
    [[ -f $font_extracted/$fontfile ]] || die "failed to extract file: $fontfile"
  done
  [[ -n ${DRY_RUN:-} ]] && { log "would copy to /usr/local/share/fonts and run fc-cache"; return 0; }
	log "installing font to /usr/local/share/fonts";
	sudo mkdir -p /usr/local/share/fonts
  for fontfile in CommitMonoNerdFontMono-Regular.otf CommitMonoNerdFontMono-Italic.otf CommitMonoNerdFontMono-Bold.otf CommitMonoNerdFontMono-BoldItalic.otf; do
    sudo cp "$font_extracted/$fontfile" /usr/local/share/fonts/
  done
  log "updating font cache"; fc-cache -fv
}
run_main "$@"
