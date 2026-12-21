## SPDX-FileCopyrightText: 2026 Famedly GmbH
##
## SPDX-License-Identifier: Apache-2.0

# The image serving a Flutter project's web build, which is
# `../../lib/web-image.nix` handed the site CI built.
{
  lib,
  flake-parts-lib,
  self,
  standardsLib,
  ...
}:
{
  imports = [
    (import ../../lib/image-output.nix { inherit lib flake-parts-lib; } {
      name = "dartWebImages";
      file = ./image.nix;
      description = ''
        Images serving the projects' web builds, keyed by project. Each takes
        the built site as `{ site = ...; }` and returns the image.
      '';
    })
  ];

  options.perSystem = flake-parts-lib.mkPerSystemOption ({
    options.famedly.standards.dart.projects = lib.mkOption {
      type = lib.types.attrsOf (
        lib.types.submodule {
          imports = [
            (standardsLib.webImage.module [
              "web"
              "image"
            ])
          ];

          options.web.image.enable = lib.mkEnableOption "building and pushing a container image that serves this web target";
        }
      );
    };
  });

  config.perSystem =
    { config, pkgs, ... }:
    let
      projects = lib.filterAttrs (
        _: project: project.web.enable && project.web.image.enable
      ) config.famedly.standards.dart.projects;
    in
    {
      # This is a function because building the site needs network access
      # and credentials for our private repositories, neither of which a
      # build sandbox has.
      dartWebImages = lib.mapAttrs (
        _: project: args:
        standardsLib.webImage.mkImage pkgs project.web.image (
          { lastModified = self.lastModified or null; } // args
        )
      ) projects;
    };
}
