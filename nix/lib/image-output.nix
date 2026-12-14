## SPDX-FileCopyrightText: 2026 Famedly GmbH
##
## SPDX-License-Identifier: Apache-2.0

# An image here is a function, not a derivation: the artefact it wraps — a
# compiled binary, a built site — exists only once CI has produced it, because
# resolving our private dependencies needs credentials a build sandbox does not
# have. `packages` rejects anything that is not a derivation, so each kind of
# image gets a flake output of its own, transposed out of `perSystem` the same
# way flake-parts transposes `packages` and `devShells`.
#
# `nix flake check` calls such an output unknown, since it only knows the
# schema's own names. That warning is the price of the outputs saying what they
# hold; the alternative is `legacyPackages`, whose name is nixpkgs' history and
# describes nothing about us.
#
# Transposed by hand rather than with `mkTransposedPerSystemModule`, which
# declares the output and so places it, empty, in every flake that imports the
# standards. Here it exists only once some project has an image.
{ lib, flake-parts-lib }:
{
  name,
  file,
  description,
}:
{ config, ... }:
let
  bySystem = lib.mapAttrs (_: perSystem: perSystem.${name}) config.allSystems;
in
{
  _file = file;

  options.perSystem = flake-parts-lib.mkPerSystemOption {
    _file = file;

    options.${name} = lib.mkOption {
      inherit description;
      type = lib.types.lazyAttrsOf (lib.types.functionTo lib.types.package);
      default = { };
    };
  };

  # Asked of one fixed system rather than of `allSystems`: whether the output
  # exists has to be known before `systems` is, which a flake may well read
  # from its own outputs (this one does, from `lib`).
  # shortcut: assumes every system has the same projects; check them all if a
  # repository ever declares an image for some systems only.
  config.flake = lib.mkIf ((config.perSystem "x86_64-linux").${name} != { }) {
    ${name} = bySystem;
  };
}
