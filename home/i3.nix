{
  config,
  osConfig,
  pkgs,
  lib,
  ...
}:

let
  modifier = config.xsession.windowManager.i3.config.modifier;
  isLaptop = osConfig.networking.hostName == "laptop";
  # Zathura scratchpad size: ~A4 portrait filling the screen height minus
  # polybar and gaps (desktop 1440p; laptop 1080p, ~1028px usable).
  zathuraSize = if isLaptop then "720 1010" else "920 1300";
in
{
  xsession.windowManager.i3 = {
    enable = true;
    package = pkgs.i3;
    config = {
      modifier = "Mod4";
      terminal = "alacritty";
      menu = "rofi -show drun";
      fonts = {
        names = [ "Fira Code" ];
        size = 10.0;
      };

      gaps = {
        inner = 10;
        outer = 5;
      };

      # Window decoration settings
      window = {
        titlebar = false;
        border = 3;
        hideEdgeBorders = "none";
        commands = [
          # Zathura lives in the scratchpad: any zathura window is captured,
          # floated, sized, and shown; toggle it with $mod+Shift+z.
          # Sized per host (zathuraSize above); "move position center" is explicit because i3's
          # automatic scratchpad placement drifts off-center here (the primary
          # output is a disconnected port).
          {
            criteria = {
              class = "(?i)zathura";
            };
            command = "floating enable, resize set ${zathuraSize}, move scratchpad, scratchpad show, move position center";
          }
        ];
      };

      # Disable i3bar since we're using Polybar
      bars = [ ];

      # Keybindings
      keybindings = lib.mkOptionDefault {
        "${modifier}+Return" = "exec alacritty";
        "${modifier}+q" = "kill";
        "${modifier}+Shift+p" = "exec rofi -show drun";
        "${modifier}+Shift+d" = "exec discord";
        "${modifier}+Shift+f" = "exec librewolf";
        "${modifier}+Shift+n" = "exec $HOME/git/nixos-config/scripts/set-random-wallpaper.sh";
        "${modifier}+Shift+g" = "exec $HOME/git/nixos-config/scripts/picom-grayscale-toggle.sh";
        "${modifier}+Shift+z" = "[class=\"(?i)zathura\"] scratchpad show, move position center";
        "${modifier}+Shift+m" = "exec alacritty -e ncmpcpp";
        # Region screenshot (flameshot's capture UI; the daemon is autostarted).
        "${modifier}+Shift+s" = "exec --no-startup-id flameshot gui";
        # Lock now. loginctl signals logind, which xss-lock catches and runs
        # betterlockscreen (laptop only; a no-op where no locker is registered).
        "${modifier}+Shift+x" = "exec loginctl lock-session";

        # Media keys drive MPD via playerctl (MPD's MPRIS bridge, mpd-mpris).
        "XF86AudioPlay" = "exec playerctl play-pause";
        "XF86AudioNext" = "exec playerctl next";
        "XF86AudioPrev" = "exec playerctl previous";
        "XF86AudioStop" = "exec playerctl stop";
      };

      # Startup applications
      # picom is started by the services.picom systemd user service below,
      # so it must NOT be launched here as well.
      startup = [
        { command = "nm-applet"; }
        { command = "flameshot"; }
      ]
      # blueman only exists where Bluetooth is enabled (the laptop).
      ++ lib.optional osConfig.hardware.bluetooth.enable { command = "sleep 2 && blueman-applet"; };

      colors = {
        focused = {
          border = "#458588";
          background = "#458588";
          text = "#ffffff";
          indicator = "#ffffff";
          childBorder = "#458588";
        };
        focusedInactive = {
          border = "#3c3836";
          background = "#3c3836";
          text = "#ffffff";
          indicator = "#4c4c4c";
          childBorder = "#3c3836";
        };
        unfocused = {
          border = "#282828";
          background = "#282828";
          text = "#888888";
          indicator = "#292d2e";
          childBorder = "#282828";
        };
        urgent = {
          border = "#fb4934";
          background = "#fb4934";
          text = "#ffffff";
          indicator = "#fb4934";
          childBorder = "#fb4934";
        };
        placeholder = {
          border = "#000000";
          background = "#0c0c0c";
          text = "#ffffff";
          indicator = "#000000";
          childBorder = "#0c0c0c";
        };
        background = "#282828";
      };
    };
  };

  # Picom compositor configuration
  services.picom = {
    enable = true;
    backend = "glx";
    vSync = true;
    package = pkgs.picom;
    fade = true;
    fadeDelta = 5;
    fadeSteps = [
      0.03
      0.03
    ];
    shadow = true;
    shadowOffsets = [
      (-10)
      (-10)
    ];
    shadowOpacity = 0.3;
    settings = {
      # Blur settings
      blur = {
        method = "dual_kawase";
        background = true;
        background-frame = true;
        background-fixed = true;
      };
      # Focus settings
      focus-exclude = [
        "class_g = 'Rofi'"
        "class_g = 'Polybar'"
      ];
      # Window type settings
      wintypes = {
        tooltip = {
          fade = true;
          shadow = true;
          opacity = 0.1;
          focus = true;
        };
        dock = {
          shadow = true;
        };
        dnd = {
          shadow = true;
        };
        popup_menu = {
          opacity = 0.95;
        };
        dropdown_menu = {
          opacity = 0.95;
        };
      };
      # Inactive window settings
      inactive-opacity = 0.95;
      inactive-dim = 0.4;
      # Active window settings
      active-opacity = 1.0;
      # Blur settings for unfocused windows
      blur-background-exclude = [
        "window_type = 'dock'"
        "window_type = 'desktop'"
        "class_g = 'Rofi'"
        "class_g = 'Polybar'"
      ];
    };
  };
}
