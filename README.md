<!--no-pdf-->
# CMSC 131 Lab 2 Starter

[![lab2-checks](https://github.com/WhiteLicorice/cmsc-131-lab2-starter/actions/workflows/test.yml/badge.svg)](https://github.com/WhiteLicorice/cmsc-131-lab2-starter/actions/workflows/test.yml)

A C-callable library of sort, search, and utility routines in assembly. The manual is the assignment. This file is the repository's own notes.

## Layout

```text
Makefile       platform preamble and build rules
bench.c        provided: file I/O, timing, the C-side comparison, the hostile caller
cdecl.h        provided: the calling-convention macros
LICENSE        provided
sort.asm       yours
search.asm     yours
util.asm       yours
run_tests.sh   provided: the correctness gate
tests/         provided: the test corpus
```

## What to Run

On Windows, run these commands in Git Bash, the shell from Block 1. In that
shell, `make` is your alias for `mingw32-make`. On Linux, use your terminal.

```bash
make
make check
```

`make` builds `bench`. `make check` builds, then runs `./run_tests.sh`,
which reports each check and exits nonzero when any of them fail. Each run
is captured first. Its exit status is read before its text is examined,
so a program that prints the right line and then crashes still fails.

## Reading a First Run

The assembly files ship as stubs that assemble and link as-is, so the build
works before you write any code. Right now they do nothing useful, and 19
of the 36 checks fail. The seventeen that pass prove little. Four are files
that arrive empty, single-element, or already sorted. `gcd(0, 0)` expects 0.
The hostile caller cannot be upset by a stub that touches no register. The
rest are argument and file refusals that the harness performs before any
assembly runs. That red run is the correct starting state for a starter. The
badge stays red until you implement the routines.

The provided files are fixtures. The grader compares your fork against the
starter. An edit to `bench.c`, `Makefile`, `run_tests.sh`, or a `tests/`
file appears as a diff in the open.

## Documentation

The three sections at the end of this file are yours. Complete Design Notes
and Subsystem Ownership before the Week 1 progress report. Complete Quirks
and Issues before the Week 3 progress report. Each section says what it
needs. Leave the rest of this file as it is.

---

## Design Notes

Complete this section before the Week 1 progress report and finish it by
Week 3. The syllabus asks for problem analysis, a solution architecture,
and an estimated timeline. The manual's Deliverables section lists what
this activity adds. Keep each part short. Update it when the plan changes.

### Problem analysis

The four routines `bench.c` expects and what each one returns. Which
registers you preserve and why.

**Registers.** Every routine obeys cdecl, because C calls it. C code keeps
values in `ebx`, `esi`, `edi`, and `ebp` across a call and expects them
back unchanged. A routine can change `eax`, `ecx`, and `edx` freely. The
result goes in `eax`. The caller removes the arguments after the call.

- `enter` and `leave` save and restore `ebp` in every routine.
- A routine that changes `ebx`, `esi`, or `edi` pushes it at entry and
  pops it before `leave`.
- `pusha` and `popa` are safe only in a routine that returns nothing,
  such as `qsort_asm`. `popa` also restores `eax`, and that erases a
  result.
- `sum_range_asm` uses only `eax`, so it saves no other register. It
  calls `bench_callback`. That function is C, so it can change `eax`,
  `ecx`, and `edx`. `sum_range_asm` keeps no value in those registers
  across the call.

`bench --hostile` checks these rules. It puts a marker value in `ebx`,
`esi`, and `edi`, calls each routine, and fails if a marker changed or if
`esp` moved.

### Solution architecture

A stack frame diagram for one recursive call of `qsort_asm`, showing where
the arguments, the return address, saved `ebp`, and the saved registers
sit. Why `sum_range_asm` is reentrant.

**Why `sum_range_asm` is reentrant.** A reentrant routine stays correct
when a second call starts before the first call ends.
`bench --reentrancy` causes this. `sum_range_asm(1, 1000)` calls
`bench_callback`, and the callback calls `sum_range_asm(1, 100)` before
the first call continues.

`sum_range_asm` keeps all of its state on the stack and in `eax`. It uses
no `.data` or `.bss` storage. Each recursive call of `sum_range_rec` gets
its own frame, and that frame holds its own copy of `lo` at `[ebp+8]`.
After the recursive call returns, the routine adds the `lo` from its own
frame. The nested call puts its frames below the frames of the first call
and removes them before it returns. Thus the nested call cannot change a
value that the first call reads later.

A global accumulator or counter breaks this. The nested call overwrites
the value, and the first call then reads the wrong value.

### Measurements

The ratio `bench` reports on `random1000.txt`, `sorted1000.txt`,
`reverse1000.txt`, `duplicates.txt`, and `identical.txt`. Your worst case
and its cause. One improvement and its estimated effect.

| File | Ratio |
|---|---|
| `random1000.txt` | 0.46x |
| `sorted1000.txt` | 14.3x |
| `reverse1000.txt` | 12.7x |
| `duplicates.txt` | 7.6x |
| `identical.txt` | 13.0x |

The ratio is the time of `qsort_asm` divided by the time of C `qsort`, so
a value below 1 means `qsort_asm` is faster. Each value is the median of
five runs of `bench --sort`. The ratio varies by 10 to 20 percent between
runs, so read it to the nearest whole number for the large values.

**Worst case.** `sorted1000.txt` is the slowest, at about 14 times the
time of C `qsort`. `identical.txt` is almost as slow, and the two cannot be
told apart within the run-to-run variation. `reverse1000.txt` and
`duplicates.txt` are also slow. Only `random1000.txt` is faster than C.

The cause is the pivot. `partition` always takes `arr[hi]` as the pivot.
On sorted input that value is the largest in the range, so every value
falls on one side. Each call then splits n values into n - 1 and 0, and
the sort makes about n squared over 2 comparisons instead of n log n.
Reverse input does the same with the smallest value as the pivot. In
`identical.txt` every value equals the pivot, and `jg .next` keeps equal
values on the left side, so the split is again n - 1 and 0. A split that
bad also makes the recursion 1,000 calls deep instead of about 10.

**Improvement.** Choose the pivot as the median of `arr[lo]`, `arr[mid]`,
and `arr[hi]`, and swap it into `arr[hi]` before the partition runs. On
sorted and reverse input the middle element is the true median, so each
split is half and half. We estimate that `sorted1000.txt` and
`reverse1000.txt` would then cost about as much as `random1000.txt`, a
ratio near 0.5x instead of 14x and 13x. We have not built or measured
this. It would not help `identical.txt` or much help `duplicates.txt`,
because the three values are equal there too. Those need a partition that
treats values equal to the pivot as a separate middle group.

### Timeline

One line per week. Name the subsystem each week finishes and the member
who owns it.

| Week | Goal | Owner |
|---|---|---|
| 1 | Sorting | John Benedict Aparicio |
| 2 | Binary Search | Julian Hanns T. Medalla |
| 3 | Convention and measurement | EJ Tolentino |
| 4 | Defense | |

## Subsystem Ownership

Complete this section before the Week 1 progress report. The manual lists
the three subsystems. Each member owns one. In a group of four, two members
share one. The commit history must agree with this table.

| Subsystem | Owner |
|---|---|
| Sorting (`qsort_asm` and its partition) | John Benedict Aparicio |
| Searching (`bsearch_asm`, `gcd_asm`) | Julian Hanns T. Medalla |
| Convention and measurement (`sum_range_asm`, the benchmarks) | EJ Tolentino |

## Quirks and Issues

Complete this section before the Week 3 progress report. The syllabus asks
for documentation of quirks and issues with the complete implementation.
One entry per item. State what happens, what causes it, and what the group
did about it.

### Known issues

- **`sum_range_asm` crashes on a range of more than about 130,000
  numbers.** `sum_range_asm(1, 130000)` returns, but
  `sum_range_asm(1, 131000)` stops the program with a stack overflow.
  Each recursive call of `sum_range_rec` puts a 16-byte frame on the
  stack: two arguments, the return address, and the saved `ebp`. The
  Windows build reserves 2 MiB of stack, which holds about 131,000 of
  these frames. We kept the recursion because the manual requires it.
  `bench` uses ranges of only 1,000 and 100 numbers.

### Quirks

- 
