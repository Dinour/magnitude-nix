# magnitude-nix

[Magnitude](https://github.com/magnitudedev/magnitude) inference engine for NixOS:
a native package (no Docker, no FHS sandbox) and a systemd service module.

Unofficial. x86_64-linux only. Repackages the upstream release binaries.

## Try it

```sh
nix run github:Dinour/magnitude-nix -- serve      # foreground, Ctrl+C to stop
nix run github:Dinour/magnitude-nix -- hardware   # in another terminal
```

## NixOS module

```nix
# flake.nix
inputs.magnitude-nix.url = "github:Dinour/magnitude-nix";

# configuration
{
  imports = [inputs.magnitude-nix.nixosModules.default];

  services.magnitude.enable = true;
}
```

Magnitude needs the user's systemd session, so this is a **user** service;
its state lives in `~/.magnitude`.

The service is on demand by default (`autoStart = false`):

```sh
systemctl --user start magnitude-server   # up
magnitude models recommend --limit 5      # what this machine runs well
magnitude models pull <model-id>
magnitude models load <model-id>
systemctl --user stop magnitude-server    # down, frees VRAM and RAM
```

API on `http://127.0.0.1:10100`: `/inference/v1` (OpenAI) and
`/inference/anthropic`.

## How it is packaged

- Two upstream archives are pinned in `sources.json`: the CLI/service and the
  inference engine. `MAGNITUDE_ICN_PATH` points the service at the engine in the
  store, as upstream's Docker image does, so nothing is downloaded at first start.
- Binaries are patched with `autoPatchelfHook`. The engine is started with an
  empty `LD_LIBRARY_PATH`, so the NVIDIA driver (`/run/opengl-driver/lib`) and the
  bundled NVRTC are added to its RUNPATH.
- Self-update is disabled (`autoDownloadUpdates = false`); update with Nix.

NVIDIA GPUs need `hardware.nvidia` configured as usual. No CUDA toolkit required.

## Updating

A GitHub Action checks upstream every day. When a new stable release exists it
pins it in `sources.json`, builds and runs it, then commits and tags a release
here. Consumers only need `nix flake update magnitude-nix`.

By hand:

```sh
./update.sh            # latest stable release
./update.sh 0.3.23     # a given version
nix build .#magnitude
```

## License

Magnitude: Apache-2.0. Bundled NVRTC: NVIDIA license
(`NVRTC-LICENSE.txt` in the package), hence `allowUnfree`.
