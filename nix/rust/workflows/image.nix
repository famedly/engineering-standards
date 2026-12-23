## SPDX-FileCopyrightText: 2026 Famedly GmbH
##
## SPDX-License-Identifier: Apache-2.0

{
  config,
  lib,
  self,
  standardsLib,
  ...
}:
let
  inherit (standardsLib) directory suffix;

  imageWorkflow = standardsLib.imageWorkflow { inherit config; };

  # We can't use `github.workflow` for this, it holds the display name.
  workflowId = project: "rust-image${suffix project}";

  # The member of a Cargo workspace has no lockfile of its own, cargo keeps the
  # one of the workspace at its root.
  lockfile =
    project:
    let
      own = "${directory project}Cargo.lock";
    in
    if builtins.pathExists "${self}/${own}" then own else "Cargo.lock";
in
{
  perSystem =
    { config, ... }:
    let
      projects = lib.filterAttrs (
        _: project: project.image.enable
      ) config.famedly.standards.rust.projects;

      mkWorkflow =
        project: projectConfig:
        imageWorkflow.workflow {
          id = workflowId project;
          label = if project == "." then null else lib.removePrefix "./" project;
          cfg = projectConfig.image;

          jobs = imageWorkflow.packageJobs {
            inherit project;
            output = "rustImages";
            container = "smoke${suffix project}";
            cfg = projectConfig.image;
            lockfile = lockfile project;
            release = config.famedly.standards.release.enable;
          };
        };
    in
    {
      famedly.standards.buildsImages = lib.mkIf (projects != { }) true;

      githubActions.workflows = lib.mapAttrs' (
        project: projectConfig: lib.nameValuePair (workflowId project) (mkWorkflow project projectConfig)
      ) projects;

      # The registry a tag is pushed to, which is the one a release refers to.
      famedly.standards.release.signedImages = lib.mapAttrsToList (project: projectConfig: {
        reference = "${projectConfig.image.releaseRegistry}/${projectConfig.image.name}";
        workflow = "${workflowId project}.yml";
      }) projects;
    };
}
