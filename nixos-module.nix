# NixOS module for Libreseerr: services.libreseerr.
#
# Libreseerr is a Flask app that serves a seerr-like request portal for
# Readarr (and Bookshelf / LazyLibrarian). It is built natively (no Docker /
# Podman) from the fork at github:gerrydoro/libreseerr-nix.
#
# The app writes config.json, requests.json, users.json and secret_key next
# to itself (data/ relative to app.py), so the systemd unit copies the
# read-only store source to a writable data directory at start and runs
# gunicorn from there.
#
# configuration.nix example:
#   services.libreseerr = {
#     enable = true;
#     port = config.global.ports.libreseerr;
#     secretKeyFile = config.sops.secrets.libreseerr-secret-key.path;
#   };
{
  config,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.services.libreseerr;
in
{
  options.services.libreseerr = {
    enable = lib.mkEnableOption "the Libreseerr book request portal";

    package = lib.mkOption {
      type = lib.types.package;
      description = ''
        The Libreseerr package to run. Defaults to the package shipped with
        this module; set it to a flake output or overlay package to run a
        different build.
      '';
      default = lib.callPackageWith pkgs (import ./package.nix) { };
      defaultText = lib.literalExpression "the package shipped with this module";
    };

    user = lib.mkOption {
      type = lib.types.str;
      default = "libreseerr";
      description = "User account the server runs as (created as a system user).";
    };

    group = lib.mkOption {
      type = lib.types.str;
      default = "libreseerr";
      description = "Group the server runs as (created if it does not exist).";
    };

    host = lib.mkOption {
      type = lib.types.str;
      default = "127.0.0.1";
      example = "0.0.0.0";
      description = ''
        Address the server listens on. Keep it at 127.0.0.1 and put a
        reverse proxy (Caddy) in front when the instance should be reachable
        from the network.
      '';
    };

    port = lib.mkOption {
      type = lib.types.port;
      default = 5000;
      description = "Port the server listens on.";
    };

    dataDir = lib.mkOption {
      type = lib.types.str;
      default = "/var/lib/libreseerr";
      description = ''
        Where config.json, requests.json, users.json and secret_key live.
        A directory directly under /var/lib is created and owned by the
        service user; elsewhere the administrator provides it with that
        ownership.
      '';
    };

    openFirewall = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = "Open the firewall for the port.";
    };

    secretKeyFile = lib.mkOption {
      type = lib.types.nullOr lib.types.path;
      default = null;
      description = ''
        Path to a file holding the Flask SECRET_KEY (e.g. a sops-nix secret).
        Unset: Libreseerr auto-generates one on first start and persists it
        to data/secret_key.
      '';
    };

    environment = lib.mkOption {
      type = lib.types.attrsOf lib.types.str;
      default = { };
      description = ''
        Additional environment variables passed to the gunicorn process.
        Keys and values are strings; values ending up in the store are
        visible to anyone who can read /nix/store, so prefer
        environmentFiles for secrets.
      '';
    };

    environmentFiles = lib.mkOption {
      type = lib.types.listOf lib.types.path;
      default = [ ];
      description = ''
        Files with environment variables (one KEY=value per line), the place
        for secrets (SECRET_KEY, …) rather than `environment`, which ends up
        in the read-only store.
      '';
    };
  };

  config = lib.mkIf cfg.enable {
    users = {
      users.${cfg.user} = {
        description = "Libreseerr server";
        isSystemUser = true;
        group = cfg.group;
        home = cfg.dataDir;
      };
      groups.${cfg.group} = { };
    };

    networking.firewall.allowedTCPPorts = lib.mkIf cfg.openFirewall [ cfg.port ];

    systemd.services.libreseerr = {
      description = "Libreseerr book request portal";
      wantedBy = [ "multi-user.target" ];
      after = [ "network-online.target" ];
      wants = [ "network-online.target" ];
      serviceConfig = {
        Type = "exec";
        User = cfg.user;
        Group = cfg.group;
        WorkingDirectory = "${cfg.dataDir}/app";

        # The data directory is created and owned by the service user when it
        # sits directly under /var/lib.
        StateDirectory =
          if cfg.dataDir == "/var/lib/${lib.baseNameOf cfg.dataDir}" then
            lib.removePrefix "/var/lib/" cfg.dataDir
          else
            null;
        ReadWritePaths = [ cfg.dataDir ];

        # The wrapper copies the store source into this directory at runtime;
        # create it ahead of time so systemd's WorkingDirectory check passes.
        ExecStartPre = "+install -d -m 0755 -o ${cfg.user} -g ${cfg.group} ${cfg.dataDir}/app";

        Environment = lib.mapAttrsToList (name: value: "${name}=${value}") (
          {
            LIBRESEERR_HOST = cfg.host;
            LIBRESEERR_PORT = toString cfg.port;
          }
          // lib.optionalAttrs (cfg.secretKeyFile != null) {
            SECRET_KEY_FILE = cfg.secretKeyFile;
          }
          // cfg.environment
        );
        EnvironmentFiles = cfg.environmentFiles;

        # Copy the store source to the writable data dir, then launch gunicorn
        # from there. The wrapper (package/bin/libreseerr-start) handles the
        # copy and cd; this unit just points at it.
        ExecStart = "${cfg.package}/bin/libreseerr-start";

        Restart = "on-failure";
        RestartSec = 5;

        # Sandboxing: everything the app writes is below the data directory.
        ProtectSystem = lib.mkDefault "strict";
        ProtectHome = lib.mkDefault true;
        PrivateTmp = lib.mkDefault true;
        PrivateDevices = lib.mkDefault true;
        NoNewPrivileges = lib.mkDefault true;
        ProtectKernelTunables = lib.mkDefault true;
        ProtectKernelModules = lib.mkDefault true;
        ProtectControlGroups = lib.mkDefault true;
        RestrictSUIDSGID = lib.mkDefault true;
        LockPersonality = lib.mkDefault true;
      };
    };

    # Register the service in the single seam: LAN vhost + Glance tile are
    # derived from this entry by modules/service-registry.nix.
    serviceRegistry.services.libreseerr = {
      port = cfg.port;
      title = "Libreseerr (book requests)";
      icon = "di:readarr";
      group = "Arr Stack";
      expose = "private";
      listPublicly = false;
    };
  };
}
