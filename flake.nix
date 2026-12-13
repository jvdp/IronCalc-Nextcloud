{
  description = "IronCalc for Nextcloud: an AppAPI ExApp (Rocket server plus frontend assets)";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.11";

  outputs =
    { self, nixpkgs }:
    let
      forAllSystems = nixpkgs.lib.genAttrs [
        "aarch64-linux"
        "x86_64-linux"
      ];
    in
    {
      packages = forAllSystems (
        system:
        let
          pkgs = nixpkgs.legacyPackages.${system};

          frontend = pkgs.buildNpmPackage {
            pname = "ironcalc-nextcloud-frontend";
            version = "0.1.0";
            src = ./frontend;
            npmDepsHash = "sha256-OO+tR6V4k3LnjpLSfLoeyAcJS4Hk+t2hf1Xt1I7W8TU=";
            installPhase = ''
              runHook preInstall
              cp -r dist/assets $out
              runHook postInstall
            '';
          };
        in
        {
          inherit frontend;

          # The server serves ./assets and reads ./Rocket.toml from its working
          # directory, as in the Dockerfile: share/ironcalc-nextcloud is that directory.
          default = pkgs.rustPlatform.buildRustPackage {
            pname = "ironcalc-nextcloud";
            version = "0.1.0";
            src = ./server;
            cargoLock.lockFile = ./server/Cargo.lock;
            nativeBuildInputs = [ pkgs.pkg-config ];
            buildInputs = [ pkgs.openssl ];
            postInstall = ''
              share=$out/share/ironcalc-nextcloud
              mkdir -p $share/assets
              cp -r ${frontend}/. $share/assets/
              cp assets/ironcalc-white.svg assets/ironcalc-black.svg $share/assets/
              cp Rocket.toml $share/
            '';
            meta.mainProgram = "ironcalc_nextcloud_server";
          };
        }
      );

      checks = forAllSystems (system: {
        package = self.packages.${system}.default;

        module = nixpkgs.legacyPackages.${system}.testers.runNixOSTest {
          name = "ironcalc-nextcloud";
          nodes.machine =
            { pkgs, ... }:
            {
              imports = [ self.nixosModules.default ];
              services.ironcalc-nextcloud = {
                enable = true;
                nextcloudUrl = "http://localhost";
              };
              environment.systemPackages = [ pkgs.curl ];
            };
          testScript = ''
            machine.wait_for_unit("ironcalc-nextcloud.service")
            machine.wait_for_open_port(2620)
            machine.succeed("curl -sf http://127.0.0.1:2620/heartbeat | grep -q ok")
            machine.succeed("curl -sf -o /dev/null http://127.0.0.1:2620/assets/main.js")
            machine.succeed("curl -sf -o /dev/null http://127.0.0.1:2620/assets/wasm_bg.wasm")
            status = machine.succeed("curl -s -o /dev/null -w '%{http_code}' 'http://127.0.0.1:2620/api/workbook?path=x'")
            assert status == "400", f"request without AppAPI headers got {status}"
          '';
        };
      });

      nixosModules.default =
        {
          config,
          lib,
          pkgs,
          ...
        }:
        let
          cfg = config.services.ironcalc-nextcloud;
        in
        {
          options.services.ironcalc-nextcloud = {
            enable = lib.mkEnableOption "IronCalc for Nextcloud (AppAPI ExApp)";

            package = lib.mkOption {
              type = lib.types.package;
              default = self.packages.${pkgs.stdenv.hostPlatform.system}.default;
              description = "The ironcalc-nextcloud package.";
            };

            address = lib.mkOption {
              type = lib.types.str;
              default = "127.0.0.1";
              description = "Address to listen on (ROCKET_ADDRESS).";
            };

            port = lib.mkOption {
              type = lib.types.port;
              default = 2620;
              description = "Port to listen on (ROCKET_PORT); must match the port registered with AppAPI.";
            };

            nextcloudUrl = lib.mkOption {
              type = lib.types.str;
              example = "https://nextcloud.example.com";
              description = "Base URL the server uses to call Nextcloud's WebDAV and OCS APIs (ROCKET_NEXTCLOUD_URL).";
            };

            environment = lib.mkOption {
              type = lib.types.attrsOf lib.types.str;
              default = { };
              example = {
                ROCKET_MAX_FILE_SIZE_MIB = "100";
                ROCKET_LOG_LEVEL = "debug";
              };
              description = "Extra environment variables (Rocket reads its config from ROCKET_*).";
            };

            environmentFile = lib.mkOption {
              type = lib.types.nullOr lib.types.path;
              default = null;
              description = "Optional systemd EnvironmentFile for secrets, kept out of the Nix store. The app needs none today.";
            };
          };

          config = lib.mkIf cfg.enable {
            users.users.ironcalc-nextcloud = {
              isSystemUser = true;
              group = "ironcalc-nextcloud";
            };
            users.groups.ironcalc-nextcloud = { };

            systemd.services.ironcalc-nextcloud = {
              description = "IronCalc for Nextcloud";
              wantedBy = [ "multi-user.target" ];
              after = [ "network-online.target" ];
              wants = [ "network-online.target" ];
              environment = {
                ROCKET_ADDRESS = cfg.address;
                ROCKET_PORT = toString cfg.port;
                ROCKET_NEXTCLOUD_URL = cfg.nextcloudUrl;
                ROCKET_SCRIPT_PATH = "assets/main";
              }
              // cfg.environment;
              serviceConfig = {
                ExecStart = lib.getExe cfg.package;
                WorkingDirectory = "${cfg.package}/share/ironcalc-nextcloud";
                EnvironmentFile = lib.mkIf (cfg.environmentFile != null) cfg.environmentFile;
                User = "ironcalc-nextcloud";
                Group = "ironcalc-nextcloud";
                Restart = "always";
                RestartSec = 5;

                CapabilityBoundingSet = "";
                LockPersonality = true;
                MemoryDenyWriteExecute = true;
                NoNewPrivileges = true;
                PrivateDevices = true;
                PrivateTmp = true;
                PrivateUsers = true;
                ProcSubset = "pid";
                ProtectClock = true;
                ProtectControlGroups = true;
                ProtectHome = true;
                ProtectHostname = true;
                ProtectKernelLogs = true;
                ProtectKernelModules = true;
                ProtectKernelTunables = true;
                ProtectProc = "invisible";
                ProtectSystem = "strict";
                RemoveIPC = true;
                RestrictAddressFamilies = [
                  "AF_INET"
                  "AF_INET6"
                  "AF_UNIX"
                ];
                RestrictNamespaces = true;
                RestrictRealtime = true;
                RestrictSUIDSGID = true;
                SystemCallArchitectures = "native";
                SystemCallFilter = [
                  "@system-service"
                  "~@privileged"
                  "~@resources"
                ];
                UMask = "0077";
              };
            };
          };
        };
    };
}
