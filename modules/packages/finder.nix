# Finder (a patched Nautilus), Quick Look and their desktop entries.
{ pkgs, shellFiles, tahoeGtk, tahoeIcons, quickLookPython, shelfPython, ... }:
rec {
  finderNautilus = pkgs.nautilus.overrideAttrs (old: {
    buildInputs = (old.buildInputs or []) ++ [ pkgs.libexif ];
    patches = (old.patches or [ ]) ++ [ ../quickintosh/finder/local-drag-move.patch ../quickintosh/finder/recent-trash.patch ../quickintosh/finder/locale-native.patch ../quickintosh/finder/favorites.patch ];
    postPatch = (old.postPatch or "") + ''
      cp ${../quickintosh/finder/qi-lens.inc} src/qi-lens.inc
      cp ${../quickintosh/finder/qi-picture.h} src/qi-picture.h
      cp ${../quickintosh/finder/qi-gallery.inc} src/qi-gallery.inc
      cp ${../quickintosh/finder/qi-toolbar.inc} src/qi-toolbar.inc
      cp ${../quickintosh/sidebar-peek.h} src/sidebar-peek.h
      sed -i '1i#define QI_PNG "${finderImages}"' src/qi-picture.h
      sed -i "/^libnautilus = static_library/i nautilus_deps += [dependency('libexif')]" src/meson.build
      cp ${../quickintosh/finder/locale-native.c} src/locale-native.c
      cp ${../quickintosh/finder/locale-native.h} src/locale-native.h
      cp ${../quickintosh/finder/locale-window.inc} src/locale-window.inc
      cp ${../quickintosh/finder/locale-slot.inc} src/locale-slot.inc
      cp ${../quickintosh/finder/locale-view.inc} src/locale-view.inc
      cp ${../quickintosh/finder/locale-query.inc} src/locale-query.inc
      ${pkgs.python3}/bin/python3 ${../quickintosh/file-menu}/finder.py
      ${pkgs.python3}/bin/python3 ${../quickintosh/finder/tahoe.py} ${finderImages}
    '';
  });
  finderImages = pkgs.runCommand "quickintosh-finder-png" {} ''
    mkdir -p $out
    cp ${../../shell/src/assets/organizer}/{visibility,arrow_upward,chevron_right}.png $out/
    cp ${../../shell/src/assets/control-gallery}/{drive,grid,image}.png $out/
    # Ship only the images used by the Finder and its aliases.
    cp ${../quickintosh/finder/png}/{arrow-back-up,dots,filter,filter-2,focus,folder,folder-plus,heart,info-circle,layout-sidebar,list,minus,pencil,plus,rotate-2,search,upload}.png $out/
    cp ${../../shell/src/assets/icons/settings-png/history-chevron.png} $out/history-chevron.png
    cp $out/layout-sidebar.png $out/view_sidebar.png
    cp $out/info-circle.png $out/info.png
    cp $out/upload.png $out/share.png
    cp ${../../shell/src/ui/topbar/statusarea/spotlight/icons/star.png} $out/star.png
  '';
  # Use the same sandbox and freedesktop thumbnail cache as the image grid.
  # Only local input is passed to ffmpeg, with no network protocols enabled.
  finderVideo = pkgs.writeTextDir "share/thumbnailers/quickintosh-video.thumbnailer" ''
    [Thumbnailer Entry]
    TryExec=${pkgs.ffmpeg}/bin/ffmpeg
    Exec=${pkgs.ffmpeg}/bin/ffmpeg -nostdin -loglevel error -protocol_whitelist file -threads 1 -i %i -an -frames:v 1 -vf scale=%s:%s:force_original_aspect_ratio=decrease -threads 1 -c:v png -f image2 -y %o
    MimeType=video/mp4;video/webm;video/quicktime;video/x-matroska;video/x-msvideo;video/mpeg;video/ogg;
  '';
  finderUi = pkgs.runCommand "quickintosh-finder-ui" { nativeBuildInputs = [ pkgs.glib.dev pkgs.python3 ]; } ''
    mkdir -p $out
    gresource extract ${finderNautilus}/bin/.nautilus-wrapped /org/gnome/nautilus/ui/nautilus-window.ui > window-original.ui
    gresource extract ${finderNautilus}/bin/.nautilus-wrapped /org/gnome/nautilus/ui/nautilus-history-controls.ui > history-original.ui
    gresource extract ${finderNautilus}/bin/.nautilus-wrapped /org/gnome/nautilus/ui/nautilus-toolbar.ui > toolbar-original.ui
    python3 ${../quickintosh/finder/overlay.py} window-original.ui $out/nautilus-window.ui history-original.ui $out/nautilus-history-controls.ui toolbar-original.ui $out/nautilus-toolbar.ui ${finderImages}
  '';
  finderThemeLive = pkgs.stdenv.mkDerivation {
    pname = "quickintosh-finder-theme-live"; version = "1";
    src = ../quickintosh/finder;
    nativeBuildInputs = [ pkgs.pkg-config ]; buildInputs = [ pkgs.gtk4 ];
    buildPhase = ''$CC -shared -fPIC -O2 -Wall -Wextra theme-live.c focus-input.c -o theme-live.so $(pkg-config --cflags --libs gtk4) -ldl'';
    installPhase = ''install -Dm755 theme-live.so $out/lib/theme-live.so'';
  };
  fileActions = pkgs.writeShellScript "quickintosh-file-actions" ''
    export GI_TYPELIB_PATH="${pkgs.glib.out}/lib/girepository-1.0:''${GI_TYPELIB_PATH:-}"
    exec ${quickLookPython}/bin/python3 ${../quickintosh/file-menu/actions.py} "$@"
  '';
  finderWindowControl = pkgs.writeShellScriptBin "quickintosh-finder-control" ''
    export QUICKINTOSH_HYPRCTL="${pkgs.hyprland}/bin/hyprctl"
    export QUICKINTOSH_CLI="''${QUICKINTOSH_CLI:-quickintosh}"
    exec ${pkgs.python3}/bin/python3 ${../../shell/src/tahoedock/finder_windows.py} "$@"
  '';
  finder = pkgs.writeShellApplication {
    name = "quickintosh-finder";
    runtimeInputs = [ finderNautilus pkgs.gsettings-desktop-schemas pkgs.glib ];
    text = ''
      if [[ $# == 0 || ( $# == 1 && "$1" == --new-window ) ]]; then
        if ${pkgs.glib}/bin/gdbus call --session --dest org.freedesktop.DBus --object-path /org/freedesktop/DBus --method org.freedesktop.DBus.NameHasOwner org.gnome.Nautilus | grep -q true; then
          if ${pkgs.glib}/bin/gdbus call --session --dest org.gnome.Nautilus --object-path /org/gnome/Nautilus --method org.gtk.Actions.Activate new-window '[]' '{}' >/dev/null; then
            exit 0
          fi
        fi
      fi
      ${shelfPython}/bin/python3 ${../../shell/src/island-shelf/install_finder_services.py} ${shelfPython}/bin/python3 ${../../shell/src/island-shelf/finder_service.py}
      export XDG_DATA_DIRS="${finderVideo}/share:${tahoeGtk}/share:${tahoeIcons}/share:''${XDG_DATA_DIRS:-/run/current-system/sw/share}"
      export GI_TYPELIB_PATH="${pkgs.glib.out}/lib/girepository-1.0:''${GI_TYPELIB_PATH:-}"
      export GIO_EXTRA_MODULES="${pkgs.gvfs}/lib/gio/modules:''${GIO_EXTRA_MODULES:-}"
      export LD_PRELOAD="${finderThemeLive}/lib/theme-live.so''${LD_PRELOAD:+:$LD_PRELOAD}"
      export QUICKINTOSH_FILE_ACTIONS="${fileActions}"
      export QUICKINTOSH_FINDER_CONTROL="${finderWindowControl}/bin/quickintosh-finder-control"
      export QUICKINTOSH_FINDER_PYTHON="${pkgs.python3}/bin/python3"
      export QUICKINTOSH_FINDER_LOCALE_HELPER="${../quickintosh/finder/locale.py}"
      export QUICKINTOSH_FINDER_RESTART_COMMAND="$0"
      export QUICKINTOSH_FINDER_LOCALE_ARCHIVE="${pkgs.glibcLocales}/lib/locale/locale-archive"
      # GTK 4.22 partial surface damage can briefly retain path-bar glyphs
      # after navigation under the compositor's glass renderer. Repaint the
      # scheduled frame in full; this does not schedule additional frames.
      # theme-live restores the inherited environment after renderer creation,
      # so documents/applications opened from Finder do not inherit this flag.
      export QUICKINTOSH_FINDER_PARENT_GSK_DEBUG="''${GSK_DEBUG-}"
      export GSK_DEBUG="''${GSK_DEBUG:+$GSK_DEBUG,}full-redraw"
      export G_RESOURCE_OVERLAYS="/org/gnome/nautilus/ui=${finderUi}''${G_RESOURCE_OVERLAYS:+:$G_RESOURCE_OVERLAYS}"
      if [[ "''${1:-}" == --gapplication-service ]]; then
        export QUICKINTOSH_FINDER_WARM=1
        if [[ -z "''${GSK_RENDERER:-}" ]]; then
          export QUICKINTOSH_FINDER_TEMP_RENDERER=1 GSK_RENDERER=cairo
        fi
        exec ${pkgs.python3}/bin/python3 ${../quickintosh/finder/locale.py} -- nautilus "$@"
      fi
      exec ${pkgs.python3}/bin/python3 ${../quickintosh/finder/locale.py} -- nautilus --new-window "$@"
    '';
  };
  finderDesktop = pkgs.makeDesktopItem {
    name = "quickintosh-finder";
    desktopName = "Finder";
    genericName = "Quickintosh File Manager";
    exec = "${finder}/bin/quickintosh-finder %U";
    icon = "system-file-manager";
    mimeTypes = [ "inode/directory" ];
    categories = [ "System" "FileManager" ];
    extraConfig.NoDisplay = "true";
  };
  riceFileManager = pkgs.writeShellApplication {
    name = "rice-file-manager";
    text = ''
      state_dir="''${RICE_SHELL_STATE_DIR:-$HOME/.local/state/nixos-rice}"
      if [[ "$(cat "$state_dir/active-shell" 2>/dev/null || true)" == quickintosh ]]; then
        exec ${finder}/bin/quickintosh-finder "$@"
      fi
      exec ${pkgs.kdePackages.dolphin}/bin/dolphin "$@"
    '';
  };
  quickLookOpener = pkgs.writeShellApplication {
    name = "quickintosh-quicklook";
    runtimeInputs = [ quickLookPython pkgs.libnotify ];
    text = ''
      export GI_TYPELIB_PATH="${pkgs.glib.out}/lib/girepository-1.0:''${GI_TYPELIB_PATH:-}"
      export GIO_EXTRA_MODULES="${pkgs.gvfs}/lib/gio/modules:''${GIO_EXTRA_MODULES:-}"
      export QUICKINTOSH_CLI="''${QUICKINTOSH_CLI:-quickintosh}"
      exec python3 ${shellFiles ../../shell/src/quicklook [ "open.py" "mime_types.py" ]}/open.py "$@"
    '';
  };
  quickLookDesktop = pkgs.makeDesktopItem {
    name = "quickintosh-quicklook";
    desktopName = "Quick Look";
    genericName = "Quickintosh File Preview";
    exec = "${quickLookOpener}/bin/quickintosh-quicklook %U";
    icon = "document-preview";
    categories = [ "Utility" "Viewer" ];
    # Associations are installed/restored by the rice profile, never globally.
    extraConfig.NoDisplay = "true";
  };
}
