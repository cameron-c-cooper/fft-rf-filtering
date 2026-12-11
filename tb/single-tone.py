#!/bin/python3

import numpy as np
import matplotlib.pyplot as plt

N = 256
k = 37 # bin
n = np.arange(N)
x = np.exp(1j * 2 * np.pi * k * n/N)
X = np.fft.fft(x)

plt.stem(np.abs(X))
plt.title("Single Tone FFT")
plt.xlabel("FFT Bin")
plt.ylabel("Magnitude")
plt.grid()
plt.show()
