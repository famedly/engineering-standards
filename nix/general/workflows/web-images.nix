## SPDX-FileCopyrightText: 2026 Famedly GmbH
##
## SPDX-License-Identifier: Apache-2.0
{
  config,
  lib,
  standardsLib,
  ...
}:
let
  imageWorkflow = standardsLib.imageWorkflow { inherit config; };

  # We can't use `github.workflow` for this, it holds the display name.
  workflowId = key: "web-image-${key}";
in
{
  perSystem =
    { config, ... }:
    let
      inherit (config.famedly.standards) webImages;
    in
    {
      famedly.standards.buildsImages = lib.mkIf (webImages != { }) true;

      githubActions.workflows = lib.mapAttrs' (
        key: cfg:
        lib.nameValuePair (workflowId key) (
          imageWorkflow.workflow {
            id = workflowId key;
            label = key;
            inherit cfg;

            jobs = imageWorkflow.webJobs {
              inherit cfg;
              inherit (cfg) lockfile;

              project = key;
              output = "webImages";
              container = "smoke-web-${key}";
              release = config.famedly.standards.release.enable;
            };
          }
        )
      ) webImages;

      # The registry a tag is pushed to, which is the one a release refers to.
      famedly.standards.release.signedImages = lib.mapAttrsToList (key: cfg: {
        reference = "${cfg.releaseRegistry}/${cfg.name}";
        workflow = "${workflowId key}.yml";
      }) webImages;
    };
}
