## SPDX-FileCopyrightText: 2026 Famedly GmbH
##
## SPDX-License-Identifier: Apache-2.0
{ lib, ... }: {
  config.perSystem =
    { config, ... }:
    let
      inherit (config.famedly.standards.python) projects toolchain;
    in
    # `ruff` is only wired into the formatter for repositories that actually
    # contain Python code.
    lib.mkIf (projects != { }) {
      treefmt = {
        # The pinned `ruff`, so that `nix fmt` and the `ruff` on the devshell's
        # `PATH` cannot disagree about how a file should be formatted.
        programs.ruff-format = {
          enable = true;
          package = toolchain.ruff;
        };
        programs.ruff-check = {
          enable = true;
          package = toolchain.ruff;
        };

        # ruff-format runs `ruff format`, ruff-check runs `ruff check --fix`;
        # treefmt-nix supplies those subcommands as `options`.
        settings.formatter.ruff-format.command = "ruff";
        settings.formatter.ruff-check.command = "ruff";
      };
    };
}
