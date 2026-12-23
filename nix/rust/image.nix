## SPDX-FileCopyrightText: 2026 Famedly GmbH
##
## SPDX-License-Identifier: Apache-2.0

# A Rust service is a package of the flake, so its image is what
# `../lib/package-image.nix` makes of any package: its closure and nothing else.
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
        lib.types.submodule {
          imports = [ (standardsLib.packageImage.module [ "image" ]) ];

          options.image.enable = lib.mkEnableOption "building and pushing a container image for this project";
        }
      );
    };
  });

  config.perSystem =
    { config, pkgs, ... }:
    let
      projects = lib.filterAttrs (
        _: project: project.image.enable
      ) config.famedly.standards.rust.projects;
    in
    {
      rustImages = lib.mapAttrs (
        _: project: standardsLib.packageImage.mkImage pkgs project.image
      ) projects;
    };
}
