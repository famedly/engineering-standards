## SPDX-FileCopyrightText: 2026 Famedly GmbH
##
## SPDX-License-Identifier: Apache-2.0

# These are read-only on purpose: bumping them is a `nix flake update` of the
# standards, so that every repository moves at the same time.
#
# `uv` here is the one on the devshell's `PATH`. Hatch runs the `uv` nixpkgs
# built it against instead, which this cannot change (see `devshell.nix`), but
# that one is pinned by the same nixpkgs revision.
#
# Nothing here is exposed as a flake package. A package output would be built by
# anything that walks the flake's outputs, which would pull the toolchain into
# repositories that don't use Python.
{ lib, flake-parts-lib, ... }: {
  options.perSystem = flake-parts-lib.mkPerSystemOption {
    options.famedly.standards.python.toolchain =
      let
        tool =
          description:
          lib.mkOption {
            description = ''
              ${description}

              Read this instead of naming a package, so that everything in the
              repository agrees on the version.
            '';
            type = lib.types.package;
            readOnly = true;
          };
      in
      {
        hatch = tool "The build backend and environment manager for Python projects.";
        uv = tool "The installer and resolver for Python dependencies.";
        ruff = tool "The formatter and linter for Python code.";
      };
  };

  config.perSystem = { pkgs, ... }: {
    famedly.standards.python.toolchain = { inherit (pkgs) hatch uv ruff; };
  };
}
