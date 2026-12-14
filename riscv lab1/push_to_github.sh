#!/bin/bash
# Usage: ./push_to_github.sh https://github.com/<your-username>/riscv-isa-toolchain-labs.git
set -e
git init
git add .
git commit -m "RISC-V ISA, toolchain, Spike and PicoRV32 labs with theory and evidence"
git branch -M main
git remote add origin "$1"
git push -u origin main
