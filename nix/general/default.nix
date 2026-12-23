## SPDX-FileCopyrightText: 2026 Famedly GmbH
##
## SPDX-License-Identifier: Apache-2.0
{
  flake-parts-lib,
  lib,
  importApply,
  ...
}@args:
importingFlake: {
  imports = [
    ./action-versions.nix
    (importApply ./devshell.nix args)
    ./editorconfig.nix
    ./formatting.nix
    ./images.nix
    (importApply ./pre-commit-hooks.nix args)
    ./reuse.nix
    ./web-images.nix

    ./workflows/build-image.nix
    ./workflows/ci-steps.nix
    ./workflows/check-commit-messages.nix
    ./workflows/check-pre-commit-hooks.nix
    ./workflows/docker-gha-oidc.nix
    ./workflows/images.nix
    ./workflows/release.nix
    ./workflows/web-images.nix
  ];

  perSystem =
    { config, ... }:
    lib.mkMerge [
      { githubActions.enable = true; }

      (lib.mkIf (config.githubActions.workflows != { }) {
        filegen.settings.files = lib.mapAttrsToList (workflow: source: {
          type = "copy";
          target = "./.github/workflows/${workflow}";
          inherit source;
        }) config.githubActions.workflowFiles;
      })
    ];
}
