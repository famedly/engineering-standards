## SPDX-FileCopyrightText: 2026 Famedly GmbH
##
## SPDX-License-Identifier: Apache-2.0

# Places the expression the image workflows evaluate. It is one file for the
# whole repository: which project and which artefact it is called for arrives
# in the environment, so a repository shipping four images still has one copy
# of how an image gets built.
{
  config,
  lib,
  flake-parts-lib,
  standardsLib,
  ...
}:
let
  inherit (standardsLib.imageWorkflow { inherit config; }) buildImage;
in
{
  options.perSystem = flake-parts-lib.mkPerSystemOption ({
    options.famedly.standards.buildsImages = lib.mkOption {
      description = ''
        Whether a workflow of this repository builds an image.

        Set by the modules that generate such a workflow, which is what the
        expression they evaluate is placed for.
      '';
      type = lib.types.bool;
      default = false;
      internal = true;
    };
  });

  config.perSystem =
    { config, pkgs, ... }:
    lib.mkIf config.famedly.standards.buildsImages {
      filegen.settings.files = [
        {
          type = "copy";
          target = buildImage.target;

          source = standardsLib.managedFile {
            inherit pkgs;

            name = "build-image.nix";
            file = buildImage.source;

            note = ''
              The workflows that call this pass what it reads in the
              environment, so it takes no arguments and is not useful to
              evaluate by hand.
            '';
          };
        }
      ];
    };
}
