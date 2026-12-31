# nvdriver on a Tesla T4 (Google Cloud), serving Gemma 4 E2B with llama.cpp

[nvdriver](https://github.com/nvdriver/nvdriver) (`nvidia_rs.ko`) is a clean-room Rust kernel driver for NVIDIA GPUs. This rig
loads it on a Tesla T4 in a Compute Engine VM, serves Gemma 4 E2B on it, and compares it with NVIDIA's own driver in the
same boot. Siblings: [RTX 3050](https://github.com/xbill9/nvdriver-rtx3050-gemma4) and
[GTX 1650 Ti](https://github.com/xbill9/nvdriver-gtx1650-gemma4).

## Status, 2026-12-31

| | |
| --- | --- |
| VM with a T4 attached | running; NVIDIA 615.71.09 detects the Tesla T4 in the boot log |
| Offline tests and shellcheck | pass |
| nvdriver on this T4 | **not run yet** |
| Gemma 4 serving and the driver comparison | **not run yet, no numbers here** |

The scripts that run on the VM (`setup.sh`, `switch.sh`, `check.sh`, `serve.sh`, `ab.sh`) are untested on it.
nvdriver's [Turing guide](https://github.com/nvdriver/nvdriver/blob/v0.5.0/docs/TURING_GUIDE.md) lists the Tesla T4 as bring-up only.

## Configuration

[`rig.env`](rig.env) decides; an environment variable overrides it.

| | |
| --- | --- |
| VM | `n1-standard-2`, one `nvidia-tesla-t4`, Debian 13, Secure Boot off |
| nvdriver | v0.5.0, `9d0dd32c1` |
| NVIDIA libraries and firmware for nvdriver | 580.178.04, unpacked beside the installed driver (`gsp_tu10x.bin`) |
| Comparison driver | the one installed on the VM |
| llama.cpp | `7182ef71e`, CUDA, `sm_75`: the commit used on the RTX 3050 |
| Model and drafter | exact Q4_0 [Gemma 4 E2B](https://huggingface.co/xbill9/gemma-4-E2B-it-qat-q4_0-exact-gguf) and [drafter](https://huggingface.co/xbill9/gemma-4-E2B-it-qat-assistant-q4_0-exact-gguf), checked by SHA-256 |

## Run it

On your own machine, with `gcloud` signed in:

```bash
make create        # new VM; or `make attach` for an existing, stopped one, then `make start`
make login         # one SSH connection, shared for 4 hours; answers OS Login two-factor once
make guard         # power the VM off after 4 hours
make remote-setup  # build nvdriver and llama.cpp, download libraries and models
make remote-check  # load nvdriver, run nvidia-smi and a verified CUDA kernel
make remote-ab     # stock, nvdriver, stock, nvdriver; then `make pull` for the results
make stop
```

`setup.sh` needs a CUDA toolkit at `CUDA_HOME` to build llama.cpp, and `switch.sh stock` needs NVIDIA's driver installed.
A VM from `make create` has neither.

E2 machines accept neither a GPU nor `onHostMaintenance=TERMINATE`, so `make attach` changes the machine type first.

## Safety

- nvdriver is loaded with `insmod` and never installed. A reboot returns to the VM's own driver.
- `switch.sh` pauses `nvidia-persistenced` and the Ops Agent collector, and stops with a list if another program holds the GPU.
- `llama-server` listens on 127.0.0.1 only.
- The VM bills while it runs: `make guard`, and `make stop` when done.
