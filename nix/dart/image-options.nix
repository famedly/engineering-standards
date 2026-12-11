## SPDX-FileCopyrightText: 2026 Famedly GmbH
##
## SPDX-License-Identifier: Apache-2.0

# The options both kinds of Dart image share with every other image of ours,
# declared once for each of them.
{
  lib,
  flake-parts-lib,
  standardsLib,
  ...
}:
let
  shared = standardsLib.imageOptions;
in
{
  options.perSystem = flake-parts-lib.mkPerSystemOption ({
    options.famedly.standards.dart.projects = lib.mkOption {
      type = lib.types.attrsOf (
        lib.types.submodule (
          { config, ... }: {
            options.image = shared {
              uid = config.image.user.uid;
              uidPath = "config.image.user.uid";
            };

            options.web.image = shared {
              uid = config.web.image.user.uid;
              uidPath = "config.web.image.user.uid";
            };
          }
        )
      );
    };
  });
}
