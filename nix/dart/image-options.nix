## SPDX-FileCopyrightText: 2026 Famedly GmbH
##
## SPDX-License-Identifier: Apache-2.0

# The options the Dart server image shares with every other image of ours. The
# web image takes them with the rest of its own, from `../lib/web-image.nix`.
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
          }
        )
      );
    };
  });
}
