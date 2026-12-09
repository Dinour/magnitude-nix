# Magnitude inference engine, repackaged from the upstream release tarballs.
#
# Upstream ships two archives per release:
#   cli-only  : `magnitude` (CLI), `magnitude-service` (HTTP/API service)
#   icn-base  : `magnitude-inference` (the engine) + bundled NVRTC runtime
# The official installer fetches the engine at first start into ~/.magnitude;
# here both live in the store and MAGNITUDE_ICN_PATH points the service at the
# engine, exactly like upstream's own Docker image does.
{
  lib,
  stdenv,
  fetchurl,
  autoPatchelfHook,
  addDriverRunpath,
  makeWrapper,
}: let
  sources = lib.importJSON ./sources.json;
  platform =
    sources.${stdenv.hostPlatform.system}
    or (throw "magnitude: unsupported system ${stdenv.hostPlatform.system}");
  fetch = artifact:
    fetchurl {
      url = "https://github.com/magnitudedev/magnitude/releases/download/${sources.tag}/${artifact.file}";
      inherit (artifact) sha256;
    };
  cli = fetch platform.cli;
  engine = fetch platform.engine;
in
  stdenv.mkDerivation {
    pname = "magnitude";
    inherit (sources) version;

    dontUnpack = true;
    dontConfigure = true;
    dontBuild = true;
    # The CLI and service are Bun single-file executables: their JavaScript
    # payload is appended to the ELF, and stripping would discard it.
    dontStrip = true;

    nativeBuildInputs = [autoPatchelfHook makeWrapper];
    buildInputs = [stdenv.cc.cc.lib];

    installPhase = ''
      runHook preInstall

      # Upstream's standalone layout, which the CLI verifies before serving:
      # <root>/cli/<version>/{magnitude,magnitude-service,…}
      root=$out/lib/magnitude
      cliDir=$root/cli/${sources.version}
      mkdir -p $cliDir $root/inference $out/bin
      tar -xzf ${cli} -C $cliDir --no-same-owner
      tar -xzf ${engine} -C $root/inference --no-same-owner

      # Binds the engine layout to its build, as upstream's installer does.
      cat > $root/inference/installation.json <<JSON
      {"schemaVersion":1,"nativeBuild":"${sources.nativeBuild}"}
      JSON

      makeWrapper $cliDir/magnitude $out/bin/magnitude \
        --set-default MAGNITUDE_ICN_PATH $root/inference/installation.json

      runHook postInstall
    '';

    # The service spawns the engine with LD_LIBRARY_PATH emptied, so everything
    # it loads at run time must be reachable through RUNPATH: the bundled NVRTC
    # and the host's NVIDIA driver (libcuda.so.1, under /run/opengl-driver/lib
    # on NixOS). autoPatchelfHook appends these to every ELF it patches.
    appendRunpaths = [
      "${placeholder "out"}/lib/magnitude/inference/runtime"
      "${addDriverRunpath.driverLink}/lib"
    ];

    meta = {
      description = "Inference engine that spreads open models across GPU, RAM and SSD";
      homepage = "https://magnitude.dev";
      # Magnitude itself is Apache-2.0; the bundled NVRTC is NVIDIA-licensed.
      license = with lib.licenses; [asl20 unfreeRedistributable];
      sourceProvenance = [lib.sourceTypes.binaryNativeCode];
      platforms = ["x86_64-linux"];
      mainProgram = "magnitude";
    };
  }
