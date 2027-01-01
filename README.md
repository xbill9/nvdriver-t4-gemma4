# nvdriver on a Tesla T4 (Google Cloud), serving Gemma 4 E2B with llama.cpp

> **Moved.** This rig now lives in [`nvdriver-dev/gpu-llamacpp-t4-2b-q4_0`](https://github.com/xbill9/nvdriver-dev/tree/main/gpu-llamacpp-t4-2b-q4_0), with its history. This repository stays online for the pages that link to it.

[nvdriver](https://github.com/nvdriver/nvdriver) (`nvidia_rs.ko`) is a clean-room Rust kernel driver for NVIDIA GPUs. This rig
loads it on a Tesla T4 in a Compute Engine VM, serves Gemma 4 E2B on it, and compares it with NVIDIA's own driver in the
same boot. Siblings: [RTX 3050](https://github.com/xbill9/nvdriver-rtx3050-gemma4) and
[GTX 1650 Ti](https://github.com/xbill9/nvdriver-gtx1650-gemma4).

## Results, 2027-01-01

NVIDIA 615.71.09 against nvdriver v0.5.0, same boot, order NVIDIA, nvdriver, NVIDIA, nvdriver. Tokens per second:

| tok/s | stock | nvdriver | nvdriver / stock |
| --- | ---: | ---: | ---: |
| prompt 512 | 3616.7 / 3593.1 | 3514.6 / 3539.5 | 0.978 |
| generate 128 | 116.3 / 115.0 | 115.1 / 114.8 | 0.994 |
| server | 106.9 / 106.1 | 106.6 / 106.0 | 0.998 |
| server, drafter | 126.6 / 125.5 | 125.6 / 125.6 | 0.996 |

All replies are identical between the drivers, and the kernel log shows no GPU errors. `stock` is NVIDIA's driver.

| run | what |
| --- | --- |
| [`runs/2026-12-31-first-light`](runs/2026-12-31-first-light) | first load, `nvidia-smi`, CUDA check on both drivers |
| [`runs/2027-01-01-ab`](runs/2027-01-01-ab) | the comparison above, with server logs and clocks |
| [`runs/2027-01-01-serve`](runs/2027-01-01-serve) | sample replies and memory use on nvdriver |

Write-up: [ARTICLE-T4.md](ARTICLE-T4.md). Its derived figures come from [`scripts/derived.py`](scripts/derived.py).
`make create` has not been run.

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

`setup.sh` installs the CUDA 13.4 compiler from NVIDIA's apt repository, and `switch.sh stock` needs NVIDIA's driver
installed. A VM from `make create` has neither the repository nor the driver.

E2 machines accept neither a GPU nor `onHostMaintenance=TERMINATE`, so `make attach` changes the machine type first.

## Safety

- nvdriver is loaded with `insmod` and never installed. A reboot returns to the VM's own driver.
- `switch.sh` pauses `nvidia-persistenced` and the Ops Agent collector, and stops with a list if another program holds the GPU.
- `llama-server` listens on 127.0.0.1 only.
- The VM bills while it runs: `make guard`, and `make stop` when done.
