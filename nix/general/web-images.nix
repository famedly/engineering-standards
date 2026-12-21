## SPDX-FileCopyrightText: 2026 Famedly GmbH
##
## SPDX-License-Identifier: Apache-2.0

# Images serving a site that is a package of the flake, such as a Vite build
# made with `buildNpmPackage`. They are the same image as a Flutter project's
# web image, from the same code; only who builds the site differs.
{
  lib,
  flake-parts-lib,
  self,
  standardsLib,
  ...
}:
{
  imports = [
    (import ../lib/image-output.nix { inherit lib flake-parts-lib; } {
      name = "webImages";
      file = ./web-images.nix;
      description = ''
        The images of `famedly.standards.webImages`, keyed like them. Each
        takes what CI knows about the commit, as `{ source, revision,
        version }`, all of it optional, and returns the image.
      '';
    })
  ];

  options.perSystem = flake-parts-lib.mkPerSystemOption ({
    options.famedly.standards.webImages = lib.mkOption {
      description = ''
        Container images serving sites that are packages of the flake, keyed
        by a name that is also the image's unless `name` says otherwise. Each
        gets a workflow, `web-image-<key>`, that builds it for amd64 and
        arm64, checks what it serves and pushes it.
      '';
      default = { };

      example = lib.literalExpression ''
        {
          console = {
            site = config.packages.console;
            server = "nginx";
          };
        }
      '';

      type = lib.types.attrsOf (
        lib.types.submodule (
          { name, ... }: {
            imports = [ (standardsLib.webImage.module [ ]) ];

            options = {
              site = lib.mkOption {
                description = ''
                  The package holding the site, with `index.html` at its
                  root.
                '';
                type = lib.types.package;
                example = lib.literalExpression "config.packages.console";
              };

              lockfile = lib.mkOption {
                description = ''
                  The lockfile the site was built from, relative to the
                  repository root. CI describes the packages it names
                  alongside the image, since a bundle no longer names them.
                '';
                type = lib.types.nullOr lib.types.str;
                default = null;
                example = "package-lock.json";
              };
            };

            config.name = lib.mkDefault name;
          }
        )
      );
    };
  });

  config.perSystem = { config, pkgs, ... }: {
    webImages = lib.mapAttrs (
      _: cfg: args:
      standardsLib.webImage.mkImage pkgs cfg (
        {
          inherit (cfg) site;
          lastModified = self.lastModified or null;
        }
        // args
      )
    ) config.famedly.standards.webImages;
  };
}
