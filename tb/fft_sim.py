#!/bin/python3

#TODO: Implement fixed point instead of floating point ref for the fft
#TODO: Add in other waves, pulse shapig and upconvert.
#       Will be QAM energy into narrowband around dc, the multiplying by 
#       exp(j*2pi*k * n/N) where k is the bin. Then, after adding in a sine
#       interferer at a different bin there should be a distint increase

import numpy as np
import matplotlib.pyplot as plt
from pathlib import Path

# W_I, W_Q
def calc_twiddle(n: int, q="q111"):
    k = np.arange(n // 2)
    w = np.exp(-2j * np.pi * k / n)
    if q == "q111":
        return quantize_q111(w)
    else:
        return quantize_q115(w)


def generate_qam(num_symbols: int, M:int=16, seed:int=1234):
    rng = np.random.default_rng(seed)
    bits_per_axis = int(np.sqrt(M)) # M = 2^(2 + 2n)), thus bpa = 2^(1+n)
    levels = np.arange(-(bits_per_axis - 1),
                       bits_per_axis, 2)
    I = rng.choice(levels,num_symbols)
    Q = rng.choice(levels,num_symbols)
    norm = np.sqrt( 2 * np.mean(levels**2))
    syms = (I + 1j * Q) / norm
    return syms

def quantize_q115(x):
    scale = 2**15
    I = np.round(np.real(x) * scale)
    Q = np.round(np.imag(x) * scale)

    I = np.clip(I, -32768, 32767).astype(np.int16)
    Q = np.clip(Q, -32768, 32767).astype(np.int16)
    return I, Q

def quantize_q111(x):
    scale = 2**11
    I = np.round(np.real(x) * scale)
    Q = np.round(np.imag(x) * scale)

    I = np.clip(I, -2048, 2047).astype(np.int16)
    Q = np.clip(Q, -2048, 2047).astype(np.int16)
    return I, Q

def radix2(x: np.ndarray):
    np_ = len(x)
    if np_ == 1:
        X = x
        return X
    else:
        xe = x[::2]
        xo = x[1::2]
        xe = radix2(xe)
        xo = radix2(xo)
        omega = np.exp(-2 * np.pi * 1j/np_);
        k = np.arange(0, np_ // 2).reshape(-1, 1)
        w = omega ** k
        xo = w * xo
        X = np.vstack((xe + xo, xe - xo))
        return X

def write_iq_file(filename, I, Q, hex=True):
    with open(filename, "w") as f:
        for i, q in zip(I, Q):
            if hex:
                i_hex = int(i) & 0xffff
                q_hex = int(q) & 0xffff
                f.write(f"{i_hex:04X} {q_hex:04X}\n")
            else:
                f.write(f"{int(i)} {int(q)}\n")

# qam = generate_qam(4096)
# print(qam[:20])
# print(f"len of qam: {len(qam)}")
# print("average power:", np.mean(np.abs(qam)**2))

N = 256

a, b = calc_twiddle(N)
if not Path("twiddle_rom.txt").is_file():
    write_iq_file("twiddle_rom.txt", a, b)

x = generate_qam(32, M=16)/2

sps = 8
x_up = np.repeat(x,sps)

I_fixed: np.ndarray = np.array([])
Q_fixed: np.ndarray = np.array([])

res_bits = 11
if res_bits == 11:
    I_fixed, Q_fixed = quantize_q111(x_up)
    # I_fixed, Q_fixed = quantize_q111(x)
elif res_bits == 15:
    I_fixed, Q_fixed = quantize_q115(x_up)
    # I_fixed, Q_fixed = quantize_q115(x)

x_fixed = (I_fixed.astype(np.float64) + 1j * Q_fixed.astype(np.float64))/2**res_bits

X_golden = np.fft.fft(x_fixed)
X = radix2(x_fixed)


write_iq_file("qam_input.txt", I_fixed, Q_fixed)

fig, (ax1, ax2) = plt.subplots(2,1,figsize=(12,5))
ax1.plot(20*np.log10(np.abs(X_golden) + 1e-12))
ax1.set_title("Golden FFT")
ax1.set_xlabel("FFT Bin")
ax1.set_ylabel("Magnitude (dB)")

ax2.plot(20*np.log10(np.abs(X) + 1e-12))
ax2.set_title("Radix2 FFT")
ax2.set_xlabel("FFT Bin")
ax2.set_ylabel("Magnitude (dB)")

plt.tight_layout()
plt.show()
