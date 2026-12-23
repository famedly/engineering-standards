## SPDX-FileCopyrightText: 2026 Famedly GmbH
##
## SPDX-License-Identifier: Apache-2.0

# Images built from a package of the flake, for a service that belongs to no
# language the standards have a module for: a Node server, a C daemon, a Python
# application. They are the same image as a Rust project's, from the same code;
# only where the options live differs.
{
  lib,
  flake-parts-lib,
  standardsLib,
  ...
}:
{
  imports = [
    (import ../lib/image-output.nix { inherit lib flake-parts-lib; } {
      name = "images";
      file = ./images.nix;
      description = ''
        The images of `famedly.standards.images`, keyed like them. Each takes
        what CI knows about the commit, as `{ source, revision, version }`, and
        optionally a `binary` to ship in place of the package's main program;
        all of it is optional. It returns the image.
      '';
    })
  ];

  options.perSystem = flake-parts-lib.mkPerSystemOption ({
    options.famedly.standards.images = lib.mkOption {
      description = ''
        Container images built from packages of the flake, keyed by a name
        that is also the image's unless `name` says otherwise. Each gets a
        workflow, `image-<key>`, that builds it for amd64 and arm64 and
        pushes it.

        The image holds the package's closure and CA certificates, and runs
        `meta.mainProgram`. Configuration files, an interpreter or arguments
        go into the package, wrapping the main program where needed.
      '';
      default = { };

      example = lib.literalExpression ''
        {
          deployment-manager = {
            package = config.packages.default;
            healthPath = "/healthz";
          };
        }
      '';

      type = lib.types.attrsOf (
        lib.types.submodule (
          { name, ... }: {
            imports = [ (standardsLib.packageImage.module [ ]) ];

            options.lockfile = lib.mkOption {
              description = ''
                The lockfile the package was built from, relative to the
                repository root. CI describes the packages it names alongside
                the image, since a built program often no longer names them.
              '';
              type = lib.types.nullOr lib.types.str;
              default = null;
              example = "package-lock.json";
            };

            config.name = lib.mkDefault name;
          }
        )
      );
    };
  });

  config.perSystem = { config, pkgs, ... }: {
    images = lib.mapAttrs (_: standardsLib.packageImage.mkImage pkgs) config.famedly.standards.images;
  };
}
