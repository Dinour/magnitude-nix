# NixOS module: Magnitude as an on-demand systemd *user* service.
#
# Magnitude places its child processes in scopes of the user's systemd
# manager, so it must run inside a user session, not as a system service.
#
#   services.magnitude.enable = true;
#   systemctl --user start magnitude-server    # up
#   systemctl --user stop magnitude-server     # down (frees VRAM and RAM)
#
# API on http://127.0.0.1:10100 : /inference/v1 (OpenAI), /inference/anthropic.
# State lives in ~/.magnitude of the user who starts it.
self: {
  config,
  lib,
  pkgs,
  ...
}: let
  cfg = config.services.magnitude;
  json = pkgs.formats.json {};

  # config.json is also written by Magnitude itself (model list, keys), so the
  # declared settings are merged over the existing file instead of replacing it.
  declaredSettings = json.generate "magnitude-settings.json" cfg.settings;
  applySettings = pkgs.writeShellScript "magnitude-apply-settings" ''
    set -eu
    dir="$HOME/.magnitude"
    mkdir -p "$dir"
    [ -s "$dir/config.json" ] || echo '{}' > "$dir/config.json"
    ${lib.getExe pkgs.jq} -s '.[0] * .[1]' "$dir/config.json" ${declaredSettings} > "$dir/config.json.new"
    mv "$dir/config.json.new" "$dir/config.json"
  '';
in {
  options.services.magnitude = {
    enable = lib.mkEnableOption "the Magnitude inference server";

    package = lib.mkOption {
      type = lib.types.package;
      default = self.packages.${pkgs.stdenv.hostPlatform.system}.magnitude;
      defaultText = lib.literalExpression "magnitude-nix.packages.\${system}.magnitude";
      description = "Magnitude package to run.";
    };

    modelsDirectory = lib.mkOption {
      type = lib.types.nullOr lib.types.path;
      default = null;
      example = "/mnt/fast-nvme/magnitude-models";
      description = ''
        Where model weights are stored (tens of GB each). Put it on your
        fastest NVMe: weights that do not fit in VRAM and RAM are streamed
        from there. It must be writable by the user. `null` keeps upstream's
        `~/.magnitude/models`.
      '';
    };

    autoStart = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = "Start the server when the user logs in instead of on demand.";
    };

    settings = lib.mkOption {
      inherit (json) type;
      default = {};
      example = {network.enabled = true;};
      description = ''
        Keys merged into `config.json` at every start (see
        https://docs.magnitude.dev/reference/configuration-file). Self-update
        is always disabled: the binaries live in the read-only Nix store.
      '';
    };
  };

  config = lib.mkIf cfg.enable {
    services.magnitude.settings = lib.mkMerge [
      {autoDownloadUpdates = false;}
      (lib.mkIf (cfg.modelsDirectory != null) {inherit (cfg) modelsDirectory;})
    ];

    environment.systemPackages = [cfg.package];

    # Not `magnitude.service`: Magnitude reserves that user unit name for the
    # one its old installers generated in ~/.config/systemd/user, and refuses
    # to start when a unit of that name is loaded from anywhere else.
    systemd.user.services.magnitude-server = {
      description = "Magnitude inference server";
      wantedBy = lib.mkIf cfg.autoStart ["default.target"];

      serviceConfig = {
        ExecStartPre = applySettings;
        ExecStart = "${lib.getExe cfg.package} serve";
        Restart = "on-failure";
        RestartSec = 10;
        # Unloading a large model and releasing its mappings can take a while.
        TimeoutStopSec = 60;
      };
    };
  };
}
