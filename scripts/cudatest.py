import ctypes, sys, time, array

cu = ctypes.CDLL(sys.argv[1])

def ck(r, what):
    if r != 0:
        s = ctypes.c_char_p()
        cu.cuGetErrorString(r, ctypes.byref(s))
        raise SystemExit(f"{what} failed: {r} {s.value}")

ck(cu.cuInit(0), "cuInit")
ver = ctypes.c_int(); ck(cu.cuDriverGetVersion(ctypes.byref(ver)), "version")
dev = ctypes.c_int(); ck(cu.cuDeviceGet(ctypes.byref(dev), 0), "device")
name = ctypes.create_string_buffer(128); ck(cu.cuDeviceGetName(name, 128, dev), "name")
mem = ctypes.c_size_t(); ck(cu.cuDeviceTotalMem_v2(ctypes.byref(mem), dev), "mem")
maj = ctypes.c_int(); mnr = ctypes.c_int()
cu.cuDeviceGetAttribute(ctypes.byref(maj), 75, dev); cu.cuDeviceGetAttribute(ctypes.byref(mnr), 76, dev)
print(f"driver API {ver.value}, {name.value.decode()}, {mem.value >> 20} MiB, sm_{maj.value}{mnr.value}")

ctx = ctypes.c_void_p(); ck(cu.cuCtxCreate_v2(ctypes.byref(ctx), 0, dev), "ctx")

ptx = b"""
.version 8.0
.target sm_75
.address_size 64
.visible .entry vadd(.param .u64 a, .param .u64 b, .param .u64 c, .param .u32 n)
{
  .reg .pred p; .reg .b32 r<5>; .reg .f32 f<4>; .reg .b64 d<11>;
  ld.param.u64 d1, [a]; ld.param.u64 d2, [b]; ld.param.u64 d3, [c]; ld.param.u32 r1, [n];
  mov.u32 r2, %ctaid.x; mov.u32 r3, %ntid.x; mov.u32 r4, %tid.x;
  mad.lo.s32 r2, r2, r3, r4;
  setp.ge.u32 p, r2, r1; @p bra DONE;
  cvta.to.global.u64 d4, d1; cvta.to.global.u64 d5, d2; cvta.to.global.u64 d6, d3;
  mul.wide.u32 d7, r2, 4;
  add.s64 d8, d4, d7; add.s64 d9, d5, d7; add.s64 d10, d6, d7;
  ld.global.f32 f1, [d8]; ld.global.f32 f2, [d9]; add.f32 f3, f1, f2; st.global.f32 [d10], f3;
DONE:
  ret;
}
"""
mod = ctypes.c_void_p(); ck(cu.cuModuleLoadData(ctypes.byref(mod), ptx), "module load (PTX JIT)")
fn = ctypes.c_void_p(); ck(cu.cuModuleGetFunction(ctypes.byref(fn), mod, b"vadd"), "get function")

n = 1 << 24  # 16M floats, 64 MiB per buffer
a = array.array("f", (float(i % 1000) for i in range(n)))
b = array.array("f", (float((i * 7) % 1000) for i in range(n)))
nb = n * 4
da, db, dc = ctypes.c_uint64(), ctypes.c_uint64(), ctypes.c_uint64()
for d in (da, db, dc): ck(cu.cuMemAlloc_v2(ctypes.byref(d), ctypes.c_size_t(nb)), "alloc")
ab = a.buffer_info()[0]; bb = b.buffer_info()[0]
ck(cu.cuMemcpyHtoD_v2(da, ctypes.c_void_p(ab), ctypes.c_size_t(nb)), "HtoD a")
ck(cu.cuMemcpyHtoD_v2(db, ctypes.c_void_p(bb), ctypes.c_size_t(nb)), "HtoD b")

nn = ctypes.c_uint32(n)
args = (ctypes.c_void_p * 4)(*[ctypes.cast(ctypes.byref(x), ctypes.c_void_p) for x in (da, db, dc, nn)])
threads = 256; blocks = (n + threads - 1) // threads
ck(cu.cuLaunchKernel(fn, blocks, 1, 1, threads, 1, 1, 0, None, args, None), "launch")
ck(cu.cuCtxSynchronize(), "sync")

reps = 50
t = time.perf_counter()
for _ in range(reps):
    cu.cuLaunchKernel(fn, blocks, 1, 1, threads, 1, 1, 0, None, args, None)
ck(cu.cuCtxSynchronize(), "sync")
dt = (time.perf_counter() - t) / reps
print(f"vadd {n} floats: {dt*1e3:.3f} ms/launch, {3*nb/dt/1e9:.1f} GB/s effective")

c = array.array("f", bytes(nb))
ck(cu.cuMemcpyDtoH_v2(ctypes.c_void_p(c.buffer_info()[0]), dc, ctypes.c_size_t(nb)), "DtoH")
bad = sum(1 for i in range(n) if c[i] != a[i] + b[i])
print(f"checked {n} results, mismatches: {bad}")
