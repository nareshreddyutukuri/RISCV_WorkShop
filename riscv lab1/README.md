# RISC-V ISA, Toolchain & Simulation Labs

Hands-on notes and lab evidence for a RISC-V workshop: from **C program → assembly → machine code → hardware**, using the RISC-V GNU toolchain, the **Spike** ISA simulator, and the **PicoRV32** core simulated with Icarus Verilog.

**Author:** U Naresh Reddy

---

## Table of Contents
1. [Environment & Tools](#1-environment--tools)
2. [Theory](#2-theory)
   - [2.1 From application to hardware](#21-from-application-to-hardware)
   - [2.2 ISA, RTL and layout](#22-isa-rtl-and-layout)
   - [2.3 Instruction types: RV64I, RV64M, RV64F/D](#23-instruction-types-rv64i-rv64m-rv64fd)
   - [2.4 ABI and registers](#24-abi-and-registers)
   - [2.5 Words, doublewords and number ranges](#25-words-doublewords-and-number-ranges)
3. [Labs](#3-labs)
   - [Lab 1: Native GCC vs RISC-V GCC](#lab-1-native-gcc-vs-risc-v-gcc)
   - [Lab 2: Compiler optimisation levels and disassembly](#lab-2-compiler-optimisation-levels-and-disassembly)
   - [Lab 3: Debugging with Spike](#lab-3-debugging-with-spike)
   - [Lab 4: Signed and unsigned ranges](#lab-4-signed-and-unsigned-ranges)
   - [Lab 5: C + custom assembly (ABI in action)](#lab-5-c--custom-assembly-abi-in-action)
   - [Lab 6: Running on PicoRV32 (RV32IM)](#lab-6-running-on-picorv32-rv32im)
4. [Command Cheat Sheet](#4-command-cheat-sheet)
5. [Repository Structure](#5-repository-structure)
6. [Key Takeaways](#6-key-takeaways)

---

## 1. Environment & Tools

| Item | Details |
|------|---------|
| Host / VM | Oracle VirtualBox, Ubuntu (user `vsduser`) |
| Native compiler | `gcc` |
| Cross compiler | `riscv64-unknown-elf-gcc` |
| Disassembler | `riscv64-unknown-elf-objdump` |
| ISA simulator | `spike` with proxy kernel `pk` |
| RTL simulation | Icarus Verilog, PicoRV32 core (`picorv32.v`, `testbench.v`) |
| Editors | `vim`, `leafpad` |

---

## 2. Theory

### 2.1 From application to hardware

An application written in C, C++, Java or VB is not understood directly by hardware. It passes through **system software** (compiler, assembler, operating system) before it becomes binary that the hardware executes.

- **Application software**: apps like Firefox, Word, Acrobat.
- **System software**: the OS handles I/O operations, allocates memory and provides low-level system functions.
- **Compiler** turns high-level code into assembly instructions (`Instr1`, `Instr2`, ...).
- **Assembler** turns assembly instructions into binary machine code (`1010001101...`).
- **Hardware** is a physical chip implementation that understands those binary patterns.

![Software stack from application to hardware](images/02_sw_stack_app_to_hardware.png)

*Figure 1: the complete flow from application software through compiler and assembler to hardware.*

### 2.2 ISA, RTL and layout

The binary produced by the assembler follows an **Instruction Set Architecture (ISA)**, the abstract interface (the "architecture" of the computer) between software and hardware. For example `add x6, x10, x6` is encoded as a 32-bit pattern.

To make hardware understand that pattern:
1. **RTL** (e.g. `picorv32.v`) describes hardware that decodes instructions like `add`.
2. **Synthesis** converts the RTL into a gate-level **netlist** (NAND, OAI, DFF cells ...).
3. **Physical design** (place and route) turns the netlist into a **layout**, the actual hardware.

![ISA to RTL to netlist to layout](images/03_isa_rtl_netlist_layout.png)

*Figure 2: instruction → ISA → RTL snippet → synthesized netlist → physical layout.*

### 2.3 Instruction types: RV64I, RV64M, RV64F/D

Compiled RISC-V assembly of a simple C program contains several instruction groups.

**Pseudo-instructions** are assembler conveniences that expand into real base instructions:

| Pseudo | Meaning |
|--------|---------|
| `mv rd, rs` | `addi rd, rs, 0` |
| `li rd, imm` | load immediate (`addi` / `lui + addi`) |
| `ret` | `jalr zero, ra, 0` |

**Base integer instructions (RV64I)**: `lui`, `addi`, `sd`, `ld`, `lw`, `auipc`, `jalr`, `addw`, ...

![RV64I base integer and pseudo instructions](images/04_rv64i_pseudo_instructions.png)

*Figure 3: base integer (RV64I) instructions and highlighted pseudo-instructions (`mv`, `li`, `ret`).*

**Multiply extension (RV64M)**: appears when the C code uses `*` and `/` on integers (`mulw`, `divw`).

![RV64M multiply extension](images/05_rv64m_extension.png)

*Figure 4: `mulw` and `divw` come from the M extension.*

**Single and double precision floating point (RV64F and RV64D)**: appears when `float` or `double` are used (`flw`, `fsd`, `fadd.s`, `fmul.s`, `fdiv.s`, `fcvt.d.s`, `fmv.x.d`).

![RV64F and RV64D floating-point extension](images/06_rv64f_rv64d_extension.png)

*Figure 5: floating-point instructions appear only when the C code uses floating-point types.*

### 2.4 ABI and registers

The **Application Binary Interface (ABI)** defines how software uses the ISA: which registers carry arguments, return values, and how the stack is used. Using ABI names instead of raw register numbers makes assembly readable.

![ABI register names used in assembly](images/07_abi_registers_in_asm.png)

*Figure 6: the same programs with ABI register names (`a0`, `sp`, `ra`, `s0`, `fa5`...) highlighted.*

**Memory allocation and the stack pointer**: functions reserve stack space by moving `sp` (`addi sp, sp, -32`), save `ra` and `s0` with `sd`, and restore them with `ld` before `addi sp, sp, 32` and `ret`.

![Stack pointer and memory allocation](images/08_stack_pointer_memory_allocation.png)

*Figure 7: stack allocation at function entry and release at exit.*

**Where the ABI sits.** The application uses the **API** (`stdio.h`, standard libraries). The OS is reached via **system calls**, which is the **ABI (System Call Interface)**. Below that is the **ISA** (RISC-V, ARM, x86), then **RTL** and hardware.

![API, ABI, ISA, RTL layers](images/15_abi_api_isa_rtl_layers.png)

*Figure 8: layered view: Application → API/Libraries → OS → ABI → ISA → RTL → Hardware.*

**Instruction formats.** RISC-V instructions are 32 bits. Example: `add x8, x24, x8` where `rd = x8`, `rs1 = x24`, `rs2 = x8`.

| Format | Fields (MSB → LSB) |
|--------|--------------------|
| I-type (e.g. `ld x8, 16(x23)`) | `immediate[31:20]`, `rs1`, `funct3`, `rd`, `opcode` |
| R-type (e.g. `add`) | `funct7`, `rs2`, `rs1`, `funct3`, `rd`, `opcode` |

![RISC-V instruction formats](images/16_instruction_formats_rd_rs1_rs2.png)

*Figure 9: `ld` (I-type) and `add` (R-type) with field breakdown. XLEN = 64 for RV64.*

**Register table.** 32 integer registers, `x0` to `x31`:

| Register | ABI name | Usage | Saver |
|----------|----------|-------|-------|
| x0 | zero | Hard-wired zero | none |
| x1 | ra | Return address | Caller |
| x2 | sp | Stack pointer | Callee |
| x3 | gp | Global pointer | none |
| x4 | tp | Thread pointer | none |
| x5-x7 | t0-t2 | Temporaries | Caller |
| x8 | s0/fp | Saved register / frame pointer | Callee |
| x9 | s1 | Saved register | Callee |
| x10-x11 | a0-a1 | Function arguments / return values | Caller |
| x12-x17 | a2-a7 | Function arguments | Caller |
| x18-x27 | s2-s11 | Saved registers | Callee |
| x28-x31 | t3-t6 | Temporaries | Caller |

![ABI register table](images/17_abi_register_table.png)

*Figure 10: RISC-V integer register names and calling-convention roles.*

### 2.5 Words, doublewords and number ranges

- 8 bits = **byte**, 4 bytes = **word** (32 bit), 2 words / 8 bytes = **doubleword** (64 bit).
- Maximum unsigned 64-bit value: `2^64 - 1 = 18,446,744,073,709,551,615`.

![Byte, word, doubleword layout](images/12_word_doubleword_64bit.png)

*Figure 11: a 64-bit doubleword, with MSB at bit 63 and LSB at bit 0.*

- Unsigned doubleword range: `0` to `2^64 - 1`.
- Signed (two's complement): MSB `0` = positive, MSB `1` = negative.
- Signed doubleword range: `-2^63` to `2^63 - 1` (`-9223372036854775808` to `9223372036854775807`).
- `-1` is all ones (`111...1`).

![Signed and unsigned ranges](images/13_signed_unsigned_range.png)

*Figure 12: positive range, `-1` as all ones, and the lowest value `-2^63`.*

---

## 3. Labs

### Lab 1: Native GCC vs RISC-V GCC

**Aim:** write a simple C program (sum of 1 to N) and run it natively first.

`sum1ton.c`: see [`src/sum1ton.c`](src/sum1ton.c)

```bash
gcc sum1ton.c
./a.out
```

Result: `Sum of numbers from 1 to 100 is 5050`. This runs on the host (x86) CPU, so the next step is building the same program for RISC-V.

![Native gcc run of sum1ton.c](images/01_native_gcc_sum1ton.png)

*Evidence 1: `sum1ton.c` edited (n = 100), compiled with `gcc`, and executed. Output is 5050.*

---

### Lab 2: Compiler optimisation levels and disassembly

**Aim:** cross-compile for RISC-V at different optimisation levels and inspect the generated assembly.

```bash
# -O1 optimisation
riscv64-unknown-elf-gcc -O1 -mabi=lp64 -march=rv64i -o sum1ton.o sum1ton.c

# Check the file was created
ls -ltr sum1ton.o

# -Ofast optimisation
riscv64-unknown-elf-gcc -Ofast -mabi=lp64 -march=rv64i -o sum1ton.o sum1ton.c

# Run on the Spike simulator with the proxy kernel
spike pk sum1ton.o
```

| Flag | Meaning |
|------|---------|
| `-O1` / `-Ofast` | optimisation level |
| `-mabi=lp64` | 64-bit ABI (long and pointers are 64 bits, `int` is 32 bits) |
| `-march=rv64i` | target ISA: 64-bit base integer |
| `-o` | output file |

Note: the first attempt in the evidence failed with `ssum1ton.c: No such file or directory`, a typo in the filename. The retry succeeded.

![Compiling with -O1 and -Ofast and running on spike](images/10_riscv_gcc_O1_Ofast_spike.png)

*Evidence 2: typo error, successful `-O1` compile, `-Ofast` compile, native check, and `spike pk` printing `Sum of numbers from 1 to 100 is 5050` after `bbl loader`.*

**Disassembly**

```bash
riscv64-unknown-elf-objdump -d sum1ton.o | less
# inside less, search for main
/main
```

In the `-O1` build, `main` starts at `0x10184`. The compiler turned the loop into a tiny countdown: `li a5,100`, `addiw a5,a5,-1`, `bnez a5,...`. The `sp` is reduced by 16 (`addi sp,sp,-16`), `ra` is saved on the stack, and `printf` is called through `jal`.

![objdump of main at -O1](images/09_objdump_main_O1.png)

*Evidence 3: `main` at address `10184` in the disassembly, followed by `atexit` and `exit` routines from the C library.*

---

### Lab 3: Debugging with Spike

**Aim:** step through instructions and watch registers change.

```bash
spike -d pk sum1ton.o
```

Commands used at the `(spike)` prompt:

| Command | Purpose |
|---------|---------|
| `until pc 0 100b0` | run until core 0 PC reaches `0x100b0` |
| `reg 0 a2` | print register `a2` of core 0 |
| `reg 0 sp` | print stack pointer |
| (Enter) | execute the next instruction |
| `q` | quit Spike |

Observed behaviour:
- At `0x100b0`, `lui a2, 0x1` sets `a2 = 0x1000` (was `0x0`).
- At `0x100b4`, `lui a0, 0x21` sets `a0 = 0x21000`.
- At `0x100b8`, `addi sp, sp, -16` changes `sp` from `0x3ffffffb50` to `0x3ffffffb40`, which is the stack growing downward by 16 bytes.
- `:q` is not a Spike command (vim habit); the correct one is `q`.

![Spike debug session](images/11_spike_debug_session.png)

*Evidence 4: stepping with `spike -d`, inspecting `a2`, `a0`, and `sp` before and after `addi sp, sp, -16`.*

---

### Lab 4: Signed and unsigned ranges

**Aim:** verify the theory of Section 2.5 by printing the largest and smallest values of different types on RISC-V.

```bash
vim unsignedHighest.c
riscv64-unknown-elf-gcc -Ofast -mabi=lp64 -march=rv64i -o unsignedHighest.o unsignedHighest.c
spike pk unsignedHighest.o

vim signedHighest.c
riscv64-unknown-elf-gcc -Ofast -mabi=lp64 -march=rv64i -o signedHighest.o signedHighest.c
spike pk signedHighest.o
```

Observations from the runs:

| Program variant | Output |
|-----------------|--------|
| `unsigned long long int` max | `18446744073709551615` (= 2^64 - 1) |
| a variant that printed `0` | wrong expression or format for the max, an experiment iteration |
| `long long int` min | `-9223372036854775808` (= -2^63) |
| a variant that printed `-1024` | wrong expression, an experiment iteration |
| `signedHighest.c` | `2147483647` and `-2147483648` (the 32-bit `int` range, not 64-bit) |

The last result is worth noting: printing the 32-bit `int` limits gives `±2^31`, while `long long int` gives the 64-bit limits. The data type determines the range, not the machine.

![Highest and lowest values on RISC-V](images/14_lab_unsigned_signed_highest.png)

*Evidence 5: iterations of `unsignedHighest.c` and `signedHighest.c` showing 64-bit unsigned max, 64-bit signed min and 32-bit int limits.*

---

### Lab 5: C + custom assembly (ABI in action)

**Aim:** call a hand-written assembly function from C following the RISC-V ABI. The C code passes arguments in `a0` and `a1`; the assembly returns the result in `a0`.

![Flowchart of the assembly loop](images/18_asm_lab_flowchart.png)

*Figure 13: the algorithm. `a4` accumulates the sum, `a3` is the counter, `a2` is the limit. Loop while `a3 < a2`, then `a0 = a4 + zero` and return.*

Files:
- [`src/1to9_custom.c`](src/1to9_custom.c): C caller. Calls `load(0x0, count+1)`.
- [`src/load.s`](src/load.s): assembly function.

```asm
load:
	add	a4, a0, zero	# a4 = 0
	add	a2, a0, a1	# a2 = limit (0 + 10)
	add	a3, a0, zero	# a3 = 0
loop:	add	a4, a3, a4	# sum += counter
	addi	a3, a3, 1	# counter++
	blt	a3, a2, loop	# repeat while counter < limit
	add	a0, a4, zero	# return value
	ret
```

Commands:

```bash
leafpad load.s &
cat 1to9_custom.c
cat load.s

riscv64-unknown-elf-gcc -Ofast -mabi=lp64 -march=rv64i -o 1to9_custom.o 1to9_custom.c load.s
spike pk 1to9_custom.o

riscv64-unknown-elf-objdump -d 1to9_custom.o | less
```

**Bug found and fixed:** the first build failed with
`load.s:11: Error: unrecognized opcode 'bit a3,a2,loop'`.
`bit` is not a RISC-V instruction. The correct branch-if-less-than is **`blt`**. After the fix the program printed `sum of number from 1 to 9 is 45`.

Also seen: `Warning: end of file not at end of a line; newline inserted` is harmless; add a trailing newline to silence it.

![Custom assembly lab](images/19_lab_load_s_custom_asm.png)

*Evidence 6: editing `load.s`, the `bit` error, the fix, and `spike` output `45`. The final command opens the disassembly to verify the instructions.*

---

### Lab 6: Running on PicoRV32 (RV32IM)

**Aim:** run the same C + assembly program on an actual RISC-V **core in RTL simulation** (PicoRV32) instead of the Spike software model.

Working directory: `~/riscv_workshop_collaterals/labs`

Files in this lab folder: `picorv32.v` (CPU RTL), `testbench.v`, `start.S`, `start.ld`, `riscv.ld`, `syscalls.c`, `load.S`, `hex8tohex32.py`, `rv32im.sh`, `1to9_custom.c`.

```bash
less picorv32.v           # inspect the CPU RTL
vim testbench.v           # inspect/edit the testbench
chmod 777 rv32im.sh       # make the script executable
./rv32im.sh               # build firmware + run RTL simulation

vim 1to9_custom.c         # change the program (e.g. count value)
./rv32im.sh               # re-run

ls -ltr                   # list generated artifacts
```

What `rv32im.sh` does at a high level: cross-compile the C file, assembly and startup code for `rv32im` with the 32-bit ABI → link into `firmware.elf` → convert to `firmware.hex` / `firmware32.hex` (via `hex8tohex32.py`) → compile `testbench.v` + `picorv32.v` into `testbench.vvp` → run the simulation. The generated files `1to9_custom.o`, `load.o`, `syscalls.o`, `start.elf`, `firmware.elf`, `firmware.hex`, `firmware32.hex` and `testbench.vvp` are visible in the listing.

Results:
- First run printed `Sum of number from 1 to 2 is 3` then `TRAP`.
- After editing `1to9_custom.c`, the next run printed `Sum of number from 1 to 3 is 6` then `TRAP`.

`TRAP` is the testbench message when the core executes the program-ending trap instruction, meaning the program completed normally.

![PicoRV32 RV32IM simulation](images/20_lab_picorv32_rv32im_sim.png)

*Evidence 7: running `rv32im.sh` twice and the resulting build artifacts, proving the program runs on the PicoRV32 RTL.*

---

## 4. Command Cheat Sheet

```bash
# --- Native build ---
gcc sum1ton.c && ./a.out

# --- RISC-V cross compile ---
riscv64-unknown-elf-gcc -O1    -mabi=lp64 -march=rv64i -o sum1ton.o sum1ton.c
riscv64-unknown-elf-gcc -Ofast -mabi=lp64 -march=rv64i -o sum1ton.o sum1ton.c

# --- Run on Spike ---
spike pk sum1ton.o

# --- Debug on Spike ---
spike -d pk sum1ton.o
#   until pc 0 <addr>   run until PC = addr
#   reg 0 <reg>         read a register
#   <Enter>             single step
#   q                   quit

# --- Disassemble ---
riscv64-unknown-elf-objdump -d sum1ton.o | less      # then /main

# --- C + assembly together ---
riscv64-unknown-elf-gcc -Ofast -mabi=lp64 -march=rv64i -o 1to9_custom.o 1to9_custom.c load.s
spike pk 1to9_custom.o

# --- PicoRV32 RTL simulation ---
cd ~/riscv_workshop_collaterals/labs
chmod 777 rv32im.sh
./rv32im.sh
```

---

## 5. Repository Structure

```
riscv-isa-toolchain-labs/
├── README.md
├── push_to_github.sh
├── .gitignore
├── src/
│   ├── sum1ton.c
│   ├── 1to9_custom.c
│   └── load.s
└── images/
    ├── 01_native_gcc_sum1ton.png
    ├── 02_sw_stack_app_to_hardware.png
    ├── ...
    └── 20_lab_picorv32_rv32im_sim.png
```

---

## 6. Key Takeaways

- A C program becomes binary via **compiler → assembler**, and that binary only means something because of the **ISA**.
- **RTL → netlist → layout** is how an ISA becomes real hardware.
- Instruction groups match the C features used: integer (I), multiply/divide (M), floating point (F/D).
- The **ABI** fixes register roles (`a0-a7` arguments, `ra` return address, `sp` stack pointer) so separately compiled C and assembly can work together.
- Data type, not CPU, defines number range: `int` gives 32-bit limits, `long long` gives 64-bit limits.
- Spike lets you inspect registers and the stack pointer step by step; PicoRV32 lets you run the same program on real RTL.
