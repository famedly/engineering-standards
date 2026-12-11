## SPDX-FileCopyrightText: 2026 Famedly GmbH
##
## SPDX-License-Identifier: Apache-2.0

# A Rust service is a package of the flake, so its image is the closure of that
# package and nothing else: the libraries it links come with it, and one that
# is linked statically comes alone.
#
# The project builds the package itself. What a Rust build needs beyond cargo
# (a C library, a protobuf compiler, a static target) differs from one project
# to the next, and `rustPlatform.buildRustPackage` already is the interface for
# saying so.
{
  lib,
  flake-parts-lib,
  standardsLib,
  ...
}:
{
  imports = [
    (import ../lib/image-output.nix { inherit lib flake-parts-lib; } {
      name = "rustImages";
      file = ./image.nix;
      description = ''
        Images for the projects' services, keyed by project. Each takes what CI
        knows about the commit, as `{ source, revision, version }`, and
        optionally a `binary` to ship in place of the package's; all of it is
        optional. It returns the image.
      '';
    })
  ];

  options.perSystem = flake-parts-lib.mkPerSystemOption ({
    options.famedly.standards.rust.projects = lib.mkOption {
      type = lib.types.attrsOf (
        lib.types.submodule (
          { config, ... }: {
            # What every image of ours takes. Imported rather than merged into
            # the options below, since both declare `runners`.
            imports = [
              {
                options.image = standardsLib.imageOptions {
                  uid = config.image.user.uid;
                  uidPath = "config.image.user.uid";
                };
              }
            ];

            # This covers both what goes into the image and what CI does with
            # it, since the workflow reads half of these options too.
            options.image = {
              enable = lib.mkEnableOption "building and pushing a container image for this project";

              package = lib.mkOption {
                description = ''
                  The package to ship. Its `meta.mainProgram` is what the
                  image runs.
                '';
                type = lib.types.package;
                example = lib.literalExpression "config.packages.default";
              };

              healthPath = lib.mkOption {
                description = ''
                  Path of the health endpoint, or `null` for none. CI then
                  starts the image and asks it before the image is pushed.

                  The image itself carries no healthcheck: Kubernetes asks the
                  endpoint itself, and a `curl` in the image would bring a libc
                  and a TLS library into one that may hold nothing but a static
                  binary.
                '';
                type = lib.types.nullOr lib.types.str;
                default = null;
                example = "/healthz";
              };

              runners = {
                arm64 = lib.mkOption {
                  description = ''
                    Runner that builds the arm64 image.

                    Building the image compiles the package, so a project
                    that waits on this can name a larger runner here.
                  '';
                  type = lib.types.str;
                  default = "ubuntu-24.04-arm";
                };

                arm64Release = lib.mkOption {
                  description = ''
                    Runner that builds the arm64 release image, for projects
                    that want to spend more on it than on nightlies.
                  '';
                  type = lib.types.str;
                  default = config.image.runners.arm64;
                  defaultText = "config.image.runners.arm64";
                };
              };
            };
          }
        )
      );
    };
  });

  config.perSystem =
    { config, pkgs, ... }:
    let
      projects = lib.filterAttrs (
        _: project: project.image.enable
      ) config.famedly.standards.rust.projects;

      mkImage =
        projectConfig:
        # A function for what CI knows and a build by hand does not: there is
        # no commit to name outside of a run.
        {
          # The main program as built outside of Nix, for a loop that cannot
          # wait for the package: cargo on a developer's machine recompiles
          # what changed, and a static binary it cross-compiles goes into this
          # same image there, whatever that machine is. The package is not
          # evaluated then, since it may not be buildable on that machine.
          binary ? null,
          source ? null,
          revision ? null,
          version ? null,
        }:
        let
          cfg = projectConfig.image;

          program =
            if binary == null then
              lib.getExe cfg.package
            else
              "${
                pkgs.runCommand "${cfg.name}-binary" { } ''
                  install -Dm555 ${binary} $out/bin/${cfg.name}
                ''
              }/bin/${cfg.name}";
        in
        pkgs.dockerTools.streamLayeredImage {
          inherit (cfg) name;
          tag = "latest";

          contents = [ pkgs.dockerTools.caCertificates ];

          config = {
            # Not `Cmd`: Kubernetes replaces that with a container's `args`,
            # and appends them to this.
            Entrypoint = [ program ];
            User = "${toString cfg.user.uid}:${toString cfg.user.gid}";

            Labels = standardsLib.ociLabels {
              inherit source revision version;
              title = cfg.name;
            };

            ExposedPorts."${toString cfg.port}/tcp" = { };
          };
        };
    in
    {
      rustImages = lib.mapAttrs (_: mkImage) projects;
    };
}
