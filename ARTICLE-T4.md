---
title: "A Rust GPU Driver on a Google Cloud T4: Gemma 4 at the Speed of NVIDIA's Own"
published: false
description: "nvdriver, a clean-room Rust kernel driver, runs on a Tesla T4 in a Compute Engine VM and serves Gemma 4 E2B within 0.4% of NVIDIA's driver, with identical replies."
tags: gemma, googlecloud, rust, nvidia
cover_image: https://raw.githubusercontent.com/xbill9/nvdriver-t4-gemma4/main/devto-cover.29331edc.jpg
series: "Gemma 4 on a Rust GPU Driver"
---

nvdriver (`nvidia_rs.ko`) is a clean-room, open-source Linux kernel driver for NVIDIA GPUs, written in Rust. Earlier articles in this series ran it on an RTX 3050 desktop card. Here it runs in the cloud, on a Tesla T4 attached to a Google Cloud virtual machine.

This article provides a step by step guide to attaching a T4 to a Compute Engine VM, loading nvdriver on it, serving Gemma 4 E2B with llama.cpp, and comparing the result with NVIDIA's own driver on the same card.

https://github.com/xbill9/nvdriver-t4-gemma4

---

#### The Findings

**nvdriver runs on a Google Cloud T4.** Release v0.5.0 starts the card's firmware, runs NVIDIA's own `nvidia-smi`, and passes a CUDA check with 0 wrong results out of 16,777,216. nvdriver's Turing guide lists the Tesla T4 as "bring-up only".

**It serves Gemma 4 at the same speed as NVIDIA's driver.** The server ran within 0.2% without the drafter and within 0.4% with it.

**The replies are identical.** All 48 compared replies match between the two drivers, 12 in each of four parts.

---

#### What Runs Where?

| | |
| --- | --- |
| VM | Compute Engine `n1-standard-2`, 2 vCPUs, Debian 13, kernel 7.1.13 |
| GPU | Tesla T4 (TU104), 16 GB, 70 W |
| NVIDIA's driver | 615.71.09, open kernel module |
| Rust driver | nvdriver v0.5.0, with NVIDIA's 580.178.04 libraries and firmware |
| Server | llama.cpp `7182ef71e`, built with CUDA 13.4 |
| Model | Gemma 4 E2B, exact Q4_0, with its drafter guessing 2 tokens ahead |

---

#### At This Point You Should Have…

- A Google Cloud project with T4 quota, and `gcloud` signed in
- A Debian 13 VM with NVIDIA's driver and NVIDIA's CUDA package repository set up, and Secure Boot off
- About 12 GB of free disk on the VM for the builds and the model
- A snapshot of the VM's disk, since a kernel driver under test can hang the machine

---

#### Step 1 — Attach a T4 to the VM

Clone the repository, and set the VM name, zone and machine type in `rig.env`:

```bash
git clone https://github.com/xbill9/nvdriver-t4-gemma4
cd nvdriver-t4-gemma4
make stop
make attach
```

`make attach` changes the machine type, sets the maintenance policy, and adds the GPU, in that order. It ends with the VM's state:

```plaintext
debian13b	TERMINATED	n1-standard-2	TERMINATE	nvidia-tesla-t4
```

The first `TERMINATED` means the VM is stopped. The second `TERMINATE` is the maintenance policy a GPU needs.

---

#### 🔎 Tip: E2 Machines Cannot Take a GPU

Setting the maintenance policy on an E2 machine gives this error:

```plaintext
e2 instances do not support onHostMaintenance=TERMINATE unless they are preemptible.
```

The T4 attaches to N1 machines. Change the machine type first, and the other two settings are accepted.

---

#### Step 2 — Log In Once

```bash
make start
make login
make guard
```

`make login` opens one SSH connection that the other commands share for 4 hours. On a VM with OS Login two-factor turned on, that means one prompt for the whole session. `make guard` schedules the VM to power off after 4 hours.

---

#### Step 3 — Build Everything

```bash
make remote-setup
```

This runs `setup.sh` on the VM, which:

- builds `nvidia_rs.ko` with a Rust toolchain in a folder of its own
- unpacks NVIDIA's 580.178.04 libraries beside the installed driver
- copies one firmware file, `gsp_tu10x.bin`, to `/lib/firmware/nvidia/580.178.04`
- installs the CUDA 13.4 compiler and builds llama.cpp for the T4 (`sm_75`)
- downloads the two Gemma 4 files and checks their SHA-256

The installed NVIDIA driver stays as it is.

---

#### 🔎 Tip: Two vCPUs Make a Slow Compiler

llama.cpp took 58 minutes to build on the `n1-standard-2`. A larger N1 machine type for the build, changed back afterwards, is one way to shorten it.

---

#### Step 4 — Load the Rust Driver

On the VM, in `~/rig`:

```bash
scripts/switch.sh rs
scripts/check.sh
```

`switch.sh` pauses the two services that keep the card open (`nvidia-persistenced` and the Ops Agent collector), unloads NVIDIA's modules, and loads nvdriver. `check.sh` runs `nvidia-smi` and a CUDA program that verifies every result:

```plaintext
0000:00:04.0 driver: nvidia_rs
driver module: nvidia_rs
name, driver_version, pstate, clocks.max.sm [MHz], clocks.max.memory [MHz], power.limit [W], memory.total [MiB]
Tesla T4, 580.178.04, P0, 1590 MHz, 5001 MHz, 70.00 W, 15360 MiB
driver API 13000, Tesla T4, 14911 MiB, sm_75
vadd 16777216 floats: 0.768 ms/launch, 262.3 GB/s effective
checked 16777216 results, mismatches: 0
kernel log: no GPU errors
```

The version shown is 580.178.04 because those are the libraries nvdriver speaks to on this generation of card.

---

#### Step 5 — Serve Gemma 4

```bash
scripts/serve.sh --draft
```

The server listens on the VM only:

```plaintext
llama_server: model loaded
llama_server: listening on http://127.0.0.1:8099
```

From a second shell on the VM:

```bash
curl -s http://127.0.0.1:8099/v1/chat/completions -H 'Content-Type: application/json' -d '{
  "messages": [{"role": "user", "content": "List the planets of the solar system with one fact about each."}],
  "max_tokens": 256, "temperature": 0}' \
  | python3 -c "import json,sys; print(json.load(sys.stdin)['choices'][0]['message']['content'])"
```

The reply begins:

```plaintext
Here are the planets of our solar system, in order from the Sun, along with one interesting fact about each:

**1. Mercury**
* **Fact:** Mercury has the most extreme temperature variations in the solar system, with scorching hot days and freezing cold nights because it has almost no atmosphere to trap heat.
```

Gemma 4 uses 2,798 MiB of the card's memory, or 2,878 MiB with the drafter.

---

#### Step 6 — Compare the Two Drivers

```bash
scripts/ab.sh
```

The order is NVIDIA, nvdriver, NVIDIA, nvdriver, in one boot, with the same kernel, card, model and llama.cpp programs. The server test sends six prompts, one at a time, three times each, for 256-token replies at temperature 0. Its speed is the median per prompt, averaged over the six with a geometric mean.

Average of the two runs per driver, in tokens per second:

| | NVIDIA 615.71.09 | nvdriver v0.5.0 | difference |
| --- | ---: | ---: | ---: |
| server, no drafter | 106.5 | 106.3 | -0.2% |
| server, with drafter | 126.0 | 125.6 | -0.4% |
| `llama-bench`, generating 128 tokens | 115.7 | 115.0 | -0.6% |
| `llama-bench`, reading a 512-token prompt | 3,604.9 | 3,527.0 | -2.2% |

Two runs on the same driver differ by up to about 1%, so the first three rows are level. The prompt row varies more: its five repeats spread by 129 to 303 tokens per second in each run, and the gap between the drivers is 78.

At temperature 0 the same setup should give the same text every time. Each part's 12 compared replies match the other three parts exactly, and the kernel log shows no GPU errors on either driver.

---

#### Step 7 — Find the Limit

`nvidia-smi` logged clocks and power once a second through each run. These are medians while the card was working:

| run | core clock | power | hottest |
| --- | ---: | ---: | ---: |
| 1, NVIDIA | 1,380 MHz | 69.2 W | 70 °C |
| 2, nvdriver | 1,365 MHz | 69.3 W | 73 °C |
| 3, NVIDIA | 1,350 MHz | 68.6 W | 73 °C |
| 4, nvdriver | 1,350 MHz | 69.1 W | 72 °C |

The T4 is a 70 W card, and both drivers hold it just under that. The core stays well below its 1,590 MHz maximum, which points to power as the limit on both.

---

#### 🔎 Tip: The Drafter Changes the Text on the T4

The drafter guesses tokens ahead and the model checks them. On this card, 5 of the 6 prompts get a different reply with the drafter on than with it off. The change is the same on both drivers, so it belongs to the llama.cpp and T4 combination. Compare replies only between runs with the same setting.

---

#### Step 8 — Go Back to NVIDIA's Driver

```bash
scripts/switch.sh stock
```

```plaintext
0000:00:04.0 driver: nvidia
```

No reboot is needed, and the paused services start again. nvdriver is never installed, so a reboot also returns to NVIDIA's driver. Then copy the results back and stop the VM, from your own machine:

```bash
make pull
make stop
```

---

#### Compare and Contrast

The RTX 3050 from the earlier articles ran the same llama.cpp commit, model files and prompts. Server speed on nvdriver, in tokens per second:

| | RTX 3050, 120 W | Tesla T4, 70 W | T4 / RTX 3050 |
| --- | ---: | ---: | ---: |
| no drafter | 110.6 | 106.3 | 0.96 |
| with drafter | 151.6 | 125.6 | 0.83 |
| gain from the drafter | 1.37x | 1.18x | |

Without the drafter, the T4 is 4% behind the desktop card at a lower power limit. The drafter helps less on the T4. The two machines also differ in CPU, kernel and nvdriver release.

---

#### So, Which One?

For speed, either one. The two drivers are level on this T4.

NVIDIA's driver is the choice for a VM that has to serve every day. It is the supported one, and it was already on the machine.

nvdriver suits anyone who wants a GPU driver they can read, build and change. A cloud VM is a good place to try it: the disk can be restored from a snapshot, and the GPU can be detached when the test is done.

---

#### Summary

The goal of this article was to run a Rust GPU driver on a Google Cloud T4 and serve Gemma 4 with it. The key to the solution was keeping NVIDIA's 580.178.04 libraries and firmware beside the installed driver, so that one card could move between both drivers in the same boot. The results were:

- 🟢 nvdriver v0.5.0 loaded on the T4 and passed the CUDA check with 0 mismatches.
- 🟢 Gemma 4 E2B served at 125.6 tokens per second with the drafter, against 126.0 on NVIDIA's driver.
- 🟢 All 48 compared replies were identical between the drivers.
- 🟢 Switching between the drivers worked both ways without a reboot.
- ⚠️ The drafter changes the text of most replies on the T4, on both drivers.
- ⚠️ llama.cpp took 58 minutes to build on 2 vCPUs.
- ❌ E2 machines cannot take a GPU. Use N1 for the T4.

Scope: one Tesla T4 in one `n1-standard-2` VM in `us-west2`, one request at a time, two runs per driver on 2027-01-01. The card started some tests between 51 and 56 °C, above the 50 °C target. Long prompts, several requests at once, and hours of continuous serving were not tested. The repository's `make create`, which makes a new VM, was not run.

The strategy for running an independent GPU driver on a cloud T4 was validated with an incremental step by step approach.

---

#### References

- [nvdriver-t4-gemma4 on GitHub](https://github.com/xbill9/nvdriver-t4-gemma4)
- [Build a Rust GPU Driver and Serve Gemma 4 on an RTX 3050](https://dev.to/gde/build-a-rust-gpu-driver-and-serve-gemma-4-on-an-rtx-3050-step-by-step-3nbh)
- [A Rust GPU Driver Against NVIDIA's Own on an RTX 3050](https://dev.to/gde/a-rust-gpu-driver-against-nvidias-own-gemma-4-on-an-rtx-3050-side-by-side-57lj)
- [nvdriver on GitHub](https://github.com/nvdriver/nvdriver)
- [nvdriver Turing guide](https://github.com/nvdriver/nvdriver/blob/v0.5.0/docs/TURING_GUIDE.md)
- [llama.cpp](https://github.com/ggml-org/llama.cpp)
- [Exact Q4_0 GGUF of Gemma 4 E2B](https://huggingface.co/xbill9/gemma-4-E2B-it-qat-q4_0-exact-gguf)
- [Exact Q4_0 drafter for Gemma 4 E2B](https://huggingface.co/xbill9/gemma-4-E2B-it-qat-assistant-q4_0-exact-gguf)
