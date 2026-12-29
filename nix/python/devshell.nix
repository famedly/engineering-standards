## SPDX-FileCopyrightText: 2026 Famedly GmbH
##
## SPDX-License-Identifier: Apache-2.0
{ lib, ... }: {
  config.perSystem =
    { config, ... }:
    let
      inherit (config.famedly.standards.python) projects toolchain;
    in
    # Only repositories that actually contain Python code pull the toolchain in;
    # elsewhere nothing here is ever built or downloaded.
    lib.mkIf (projects != { }) {
      devshells.standards = {
        packages = [
          toolchain.hatch
          toolchain.uv
          toolchain.ruff
        ];

        env = [
          # Hatch installs with pip unless `installer = "uv"` is set per
          # environment in `pyproject.toml`, which is the only place it reads
          # that setting from. A uv path set anywhere also switches it over, so
          # this turns uv on for every environment in every repository without
          # each `pyproject.toml` having to opt in.
          #
          # Which uv then runs is not ours to pick: nixpkgs patches hatch to
          # call the uv it was built against and to ignore this value. That uv
          # comes from the same nixpkgs revision as the rest of the toolchain,
          # so it is pinned either way; we name ours so the setting is already
          # correct if the patch ever goes away.
          {
            name = "HATCH_ENV_TYPE_VIRTUAL_UV_PATH";
            value = lib.getExe toolchain.uv;
          }
        ];

        commands = [
          {
            name = "hatch shell";
            help = "Enter the project's hatch environment, creating it if needed";
            category = "[[python]]";
            package = toolchain.hatch;
          }

          {
            name = "hatch test";
            help = "Run the test suite in the hatch test environment";
            category = "[[python]]";
            package = toolchain.hatch;
          }
        ];
      };
    };
}
