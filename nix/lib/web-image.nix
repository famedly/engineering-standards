## SPDX-FileCopyrightText: 2026 Famedly GmbH
##
## SPDX-License-Identifier: Apache-2.0

# An image that serves a built site, whoever built it: a Flutter web build CI
# made outside of Nix, or a package of the flake.
#
# We assemble it from nixpkgs, so that everything in the image follows from
# the repository's lockfile. Either server is all a container behind an
# ingress needs, since TLS, routing and redirects happen there.
{
  lib,
  imageOptions,
  ociLabels,
}:
let
  # What `static-web-server` caches for how long once `cacheControl` lets it,
  # so that nginx can be told the same: an hour, a year, and a day for the
  # rest.
  # shortcut: copied from static-web-server 2's `control_headers.rs`; compare
  # them again when its major version changes.
  oneHour = [
    "atom"
    "json"
    "rss"
    "xml"
  ];

  oneYear = [
    "avif"
    "bmp"
    "bz2"
    "css"
    "doc"
    "gif"
    "gz"
    "htc"
    "ico"
    "jpeg"
    "jpg"
    "js"
    "jxl"
    "map"
    "mjs"
    "mp3"
    "mp4"
    "ogg"
    "ogv"
    "pdf"
    "png"
    "rar"
    "rtf"
    "tar"
    "tgz"
    "wav"
    "weba"
    "webm"
    "webp"
    "woff"
    "woff2"
    "zip"
  ];
in
{
  # The options, as a module for the submodule that holds them under `prefix`:
  # `[ "web" "image" ]` for a Dart project's, `[ ]` for an image of its own.
  module =
    prefix:
    { config, ... }:
    let
      cfg = lib.getAttrFromPath prefix config;
      path = lib.concatStringsSep "." ([ "config" ] ++ prefix);
    in
    {
      # Imported rather than merged into the options below, since both
      # declare `runners`.
      imports = [
        {
          options = lib.setAttrByPath prefix (imageOptions {
            uid = cfg.user.uid;
            uidPath = "${path}.user.uid";
          });
        }
      ];

      # This covers both what goes into the image and what CI does with it,
      # since the workflow reads half of these options too.
      options = lib.setAttrByPath prefix {
        server = lib.mkOption {
          description = ''
            The server in the image.

            `static-web-server` is one static binary and no configuration
            language. It compresses responses as it sends them, types `.mjs`
            and `.wasm` correctly on its own, answers a `GET` for a path that
            names no file with `index.html`, and writes nothing.

            `nginx` serves `.br` and `.gz` files next to the originals
            instead of compressing those, and compresses the rest as it
            sends them. The image is given them for every script, source
            map, wasm module and font in the site, compressed as far as
            each format goes, which is further than is worth doing per
            response. It answers a path that names no file with
            `index.html`, for a single page application's deep links, and
            takes further directives in `extraConfig`. It writes its pid
            file and the temporary files it may need to `/tmp`, so a
            read-only root filesystem needs a volume there; it runs as any
            user.
          '';
          type = lib.types.enum [
            "static-web-server"
            "nginx"
          ];
          default = "static-web-server";
        };

        extraConfig = lib.mkOption {
          description = ''
            Directives for nginx's `server` block, such as further
            `location` blocks. Only `nginx` reads these.

            A location of its own has the server's headers too. To change
            one of them there, it uses `more_set_headers`, which replaces
            the value; `add_header` would send both.
          '';
          type = lib.types.lines;
          default = "";
          example = ''
            location /assets/ {
              try_files $uri =404;
              more_set_headers -s 200 "Cache-Control: public, max-age=31536000, immutable";
            }
          '';
        };

        documentRoot = lib.mkOption {
          description = "Absolute path the site is served from.";
          type = lib.types.strMatching "/.+";
          default = "/srv/www";
        };

        cacheControl = lib.mkOption {
          description = ''
            Whether to let the server send `Cache-Control` headers.

            This is off by default, since the server's heuristic caches
            every file for a day, including the entry document, and a
            browser would then sit on yesterday's build for a day after
            a deployment. Validators are sent either way.

            Turn it on for a site whose file names are content-hashed
            throughout.
          '';
          type = lib.types.bool;
          default = false;
        };

        headers = lib.mkOption {
          description = ''
            Headers the server sends with every response.

            We don't set a `Content-Security-Policy` here, since a
            policy that fits one application forbids another one's
            inline bootstrap. That one belongs to the project.
          '';

          type = lib.types.attrsOf lib.types.str;

          default = {
            X-Content-Type-Options = "nosniff";
            Referrer-Policy = "strict-origin-when-cross-origin";
            Permissions-Policy = "camera=(), microphone=(), geolocation=(), payment=(), usb=()";
            X-Frame-Options = "DENY";

            # The ingress sends this too, but a mistake there shouldn't
            # leave the door open.
            Strict-Transport-Security = "max-age=63072000; includeSubDomains";
          };
        };

        sentHeaders = lib.mkOption {
          description = ''
            What the server is actually configured with, which is
            `headers` plus the isolation pair when
            `crossOriginIsolation` asks for it. We derive it so that the
            image and the test which fetches from it can't disagree.
          '';

          type = lib.types.attrsOf lib.types.str;
          readOnly = true;

          default =
            cfg.headers
            // lib.optionalAttrs cfg.crossOriginIsolation {
              Cross-Origin-Opener-Policy = "same-origin";
              Cross-Origin-Embedder-Policy = "require-corp";
            };

          defaultText = "the headers above, plus the isolation pair when it is enabled";
        };

        crossOriginIsolation = lib.mkOption {
          description = ''
            Whether to ask the browser for cross-origin isolation.

            This is off by default, since
            `Cross-Origin-Embedder-Policy` blocks every cross-origin
            resource that doesn't opt in, such as fonts, images and
            frames.

            Turn it on for a Flutter web build with the threaded
            renderer, which needs a `SharedArrayBuffer`.
          '';

          type = lib.types.bool;
          default = false;
        };

        contentTypes = lib.mkOption {
          description = ''
            Content types the image is expected to serve, keyed by file
            extension, and checked against the site's own files.

            A browser won't execute a module script that isn't typed as
            JavaScript, and won't instantiate a WebAssembly module that
            isn't typed as such, so serving these wrong takes the whole
            application down where no build step is watching.

            We skip extensions the site has no file for.
          '';
          type = lib.types.attrsOf lib.types.str;
          default = {
            mjs = "application/javascript";
            wasm = "application/wasm";
          };
        };

        runners = {
          arm64 = lib.mkOption {
            description = ''
              Runner that assembles the arm64 image. The standard one is
              enough, since only the server in this image is
              architecture-specific.
            '';
            type = lib.types.str;
            default = "ubuntu-24.04-arm";
          };
        };
      };
    };

  mkImage =
    pkgs: cfg:
    # A function for what CI knows and a build by hand does not: there is no
    # commit to name outside of a run.
    {
      site,
      # When the commit the site was built from was made, as seconds since
      # the epoch, which the modules take from the flake.
      lastModified ? null,
      source ? null,
      revision ? null,
      version ? null,
    }:
    let
      # Relative, since the commands below run at the image root.
      root = lib.escapeShellArg (lib.removePrefix "/" cfg.documentRoot);

      servers = {
        static-web-server =
          let
            # Only what this deployment uses. The rest is not merely unused:
            # `http2` compiles in a TLS stack and `directory-listing-download`
            # a tar reader, and between them they carried every advisory the
            # scanner had to report — about code that cannot run in a
            # container which terminates no TLS and lists no directories.
            # Reducing the features leaves 44 crates out, and the report
            # empty.
            #
            # `compression` earns its place: the server only compresses what
            # it was built to, and the bundle is megabytes of JavaScript and
            # wasm. `fallback-page` pulls in no dependency at all and is what
            # a single page application's deep links need.
            server =
              let
                features = [
                  "compression"
                  "fallback-page"
                ];
              in
              pkgs.static-web-server.overrideAttrs {
                cargoBuildNoDefaultFeatures = true;
                cargoCheckNoDefaultFeatures = true;

                cargoBuildFeatures = features;
                cargoCheckFeatures = features;
              };

            settingsPath = "/etc/static-web-server.toml";

            # Headers are the one thing the server takes only from a file.
            settings = (pkgs.formats.toml { }).generate "static-web-server.toml" {
              advanced.headers = [
                {
                  source = "/**";
                  headers = cfg.sentHeaders;
                }
              ];
            };
          in
          {
            extraCommands = ''
              cp ${settings} .${settingsPath}
            '';

            Cmd = [
              "${server}/bin/static-web-server"
              "--root"
              cfg.documentRoot

              # Not the server's own `::`, since a container without an IPv6
              # stack fails to bind it and our pods are addressed over IPv4.
              "--host"
              "0.0.0.0"

              "--port"
              (toString cfg.port)

              "--cache-control-headers"
              (lib.boolToString cfg.cacheControl)

              "--config-file"
              settingsPath

              # The endpoint Kubernetes probes, which stays out of the log.
              "--health"

              # A path that names no file is answered with the entry
              # document, for a single page application's deep links, as
              # nginx does below. Read once at startup, so a site without
              # one just answers 404.
              "--page-fallback"
              "${cfg.documentRoot}/index.html"
            ];
          };

        nginx =
          let
            # Built here rather than taken from the cache, since the brotli
            # module has to be built against the very nginx that loads it.
            # The stream proxy goes, since nothing here uses it.
            #
            # The headers module nixpkgs adds stays: `more_set_headers` sets
            # a header where `add_header` adds one, and a location's own
            # extends the server's rather than replacing them all. That is
            # what lets `extraConfig` change one header for one location
            # without dropping the rest.
            server = pkgs.nginx.override {
              modules = [
                pkgs.nginxModules.moreheaders
                pkgs.nginxModules.brotli
              ];
              withStream = false;
            };

            # nginx reads a `$` in a header value as a variable, and has no
            # escape for it. The smoke test compares what is sent with what
            # was configured, so a value holding one fails there.
            header = name: value: ''"${lib.escape [ "\\" "\"" ] "${name}: ${value}"}"'';

            # What the content is, not how it is sent: an asset that
            # arrives compressed is typed after the file it decompresses to.
            compressible = lib.concatStringsSep " " [
              "application/javascript"
              "application/json"
              "application/wasm"
              "application/xml"
              "image/svg+xml"
              "text/css"
              "text/plain"
            ];

            extensions = list: "~\\.(${lib.concatStringsSep "|" list})$";

            # What is large and compresses well. `woff2` is compressed already.
            precompressed = [
              "js"
              "map"
              "mjs"
              "otf"
              "ttf"
              "wasm"
              "woff"
            ];

            # The paths nginx writes to by default are under `/tmp` already,
            # as nixpkgs builds it; only the pid file is not. The error log
            # is the container's from the first line: `-e` below covers what
            # is logged before this file is read.
            settings = pkgs.writeText "nginx.conf" ''
              load_module ${server}/modules/ngx_http_brotli_filter_module.so;
              load_module ${server}/modules/ngx_http_brotli_static_module.so;

              daemon off;
              worker_processes auto;
              error_log stderr;
              pid /tmp/nginx.pid;

              events {}

              http {
                include ${server}/conf/mime.types;

                # nginx types `.js` but not `.mjs`, which static-web-server
                # types the same way.
                types {
                  application/javascript mjs;
                }

                default_type application/octet-stream;

                access_log off;
                server_tokens off;
                sendfile on;

                brotli_static on;
                gzip_static on;

                brotli on;
                brotli_types ${compressible};
                gzip on;
                gzip_types ${compressible};
                gzip_vary on;

                ${lib.optionalString cfg.cacheControl ''
                  map $uri $cache_control {
                    default "max-age=86400";
                    ${extensions oneHour} "max-age=3600";
                    ${extensions oneYear} "max-age=31536000";
                  }
                ''}

                server {
                  listen ${toString cfg.port};
                  root ${cfg.documentRoot};

                  ${lib.optionalString (cfg.sentHeaders != { }) ''
                    more_set_headers ${lib.concatStringsSep " " (lib.mapAttrsToList header cfg.sentHeaders)};
                  ''}

                  # Only on what was found, as static-web-server does.
                  ${lib.optionalString cfg.cacheControl ''more_set_headers -s "200 206 304" "Cache-Control: $cache_control";''}

                  # The endpoint Kubernetes probes, as static-web-server
                  # answers it.
                  location = /health {
                    return 200;
                  }

                  # A location of `extraConfig` that matches more of the
                  # path takes precedence, such as one that answers 404 for
                  # a missing asset.
                  location / {
                    try_files $uri $uri/ /index.html;
                  }

                  ${cfg.extraConfig}
                }
              }
            '';
          in
          {
            # Writable first, since the site was copied out of the store.
            # `-n`, so that the archives carry no timestamp and the image is
            # the same from one build to the next.
            extraCommands = ''
              mkdir tmp
              chmod 1777 tmp

              chmod -R u+w ${root}
              find ${root} -type f \( ${
                lib.concatMapStringsSep " -o " (extension: "-name '*.${extension}'") precompressed
              } \) -exec ${lib.getExe pkgs.gzip} -9 -k -n -f {} + \
              	-exec ${lib.getExe pkgs.brotli} -q 11 -k -f {} +
            '';

            Cmd = [
              "${server}/bin/nginx"
              "-e"
              "stderr"
              "-c"
              "${settings}"
            ];
          };
      };

      server = lib.throwIf (
        cfg.server != "nginx" && cfg.extraConfig != ""
      ) "extraConfig is configuration for nginx, and ${cfg.server} would ignore it" servers.${cfg.server};
    in
    pkgs.dockerTools.streamLayeredImage {
      inherit (cfg) name;
      tag = "latest";

      # We copy the site in rather than handing it to `contents`, which would
      # symlink the store at the document root. static-web-server refuses a
      # path that resolves outside `--root`, so it would serve nothing but
      # 404s.
      #
      # Nothing else goes into the image: no `/etc/passwd`, no CA bundle, no
      # shell. The server looks up no user and opens no connection.
      extraCommands = ''
        mkdir -p ${root} etc
        cp -r ${site}/. ${root}/
      ''
      + server.extraCommands;

      # The build user means nothing inside the image.
      #
      # Both servers derive their validators from a file's mtime and size,
      # and dockerTools gives every file of this layer the same fixed mtime:
      # a file that changed but kept its size would be answered with 304,
      # and the browser would keep the old one. So the files carry the time
      # of the commit instead. It has to rise with every change, not merely
      # differ, since static-web-server answers 304 to any `If-Modified-Since`
      # that is not older than the file. dockerTools archives the layer in
      # the shell these commands run in, with `SOURCE_DATE_EPOCH` as the mtime
      # of every file, which is why this sets that rather than touching them.
      fakeRootCommands = ''
        chown -R 0:0 .
      ''
      + lib.optionalString (lastModified != null) ''
        export SOURCE_DATE_EPOCH=${toString lastModified}
      '';

      config = {
        inherit (server) Cmd;

        Labels = ociLabels {
          inherit source revision version;
          title = cfg.name;
        };

        User = "${toString cfg.user.uid}:${toString cfg.user.gid}";

        ExposedPorts."${toString cfg.port}/tcp" = { };
      };
    };
}
