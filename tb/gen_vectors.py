#!/bin/python3

import numpy as np
import matplotlib as plt

def generate_qam(num_symbols, M=16, seed=1234):
    rng = np.random.default_rng(seed)
    bits_per_axis = int(np.sqrt(M)) # M = 2^(2 + 2n))
    levels = np.arange(-(bits_per_axis - 1),
                       bits_per_axis, 2)
    I = rng.choice(levels,num_symbols)
    Q = rng.choice(levels,num_symbols)
    norm = np.sqrt( 2 * np.mean(levels**2))
    syms = (I + 1j * Q) / norm
    return syms

qam = generate_qam(1024)
print(qam[:10])
print("average power:", np.mean(np.abs(qam)**2))

